-- 1. Events Table
CREATE TABLE public.events (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name TEXT NOT NULL,
  capacity INTEGER NOT NULL CHECK (capacity > 0),
  created_by UUID NOT NULL REFERENCES auth.users(id),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- 2. Bookings / Holds Table (Single source of truth)
CREATE TABLE public.bookings (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  event_id UUID NOT NULL REFERENCES public.events(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES auth.users(id),
  seats INTEGER NOT NULL CHECK (seats > 0),
  status TEXT NOT NULL CHECK (status IN ('HELD', 'CONFIRMED', 'CANCELLED', 'EXPIRED')),
  expires_at TIMESTAMPTZ,
  idempotency_key TEXT UNIQUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  confirmed_at TIMESTAMPTZ
);

-- Indexes for fast concurrency checks and user lookups
CREATE INDEX idx_bookings_event_status ON public.bookings(event_id, status, expires_at);
CREATE INDEX idx_bookings_user ON public.bookings(user_id);

-- Enable Row Level Security (G4: Owners Only)
ALTER TABLE public.events ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.bookings ENABLE ROW LEVEL SECURITY;

-- Events: Any signed-in user can view and create events
CREATE POLICY "Authenticated users can view events"
  ON public.events FOR SELECT TO authenticated USING (true);

CREATE POLICY "Authenticated users can create events"
  ON public.events FOR INSERT TO authenticated WITH CHECK (auth.uid() = created_by);

-- Bookings: Users can ONLY read their own bookings.
-- Direct INSERT/UPDATE/DELETE is blocked so all changes must go through our locked RPCs.
CREATE POLICY "Users can view own bookings"
  ON public.bookings FOR SELECT TO authenticated USING (auth.uid() = user_id);

-- Browse Events with Live Availability (G2 & G5)
-- 1. Update browse function so the UI knows who created each event
DROP FUNCTION IF EXISTS public.get_events_with_availability();

CREATE OR REPLACE FUNCTION public.get_events_with_availability()
RETURNS TABLE (
  id UUID,
  name TEXT,
  capacity INTEGER,
  created_by UUID,
  active_holds BIGINT,
  confirmed_bookings BIGINT,
  available_seats BIGINT,
  created_at TIMESTAMPTZ
)
LANGUAGE sql
SECURITY DEFINER
AS $$
  SELECT
    e.id,
    e.name,
    e.capacity,
    e.created_by,
    COALESCE(SUM(b.seats) FILTER (WHERE b.status = 'HELD' AND b.expires_at > now()), 0) AS active_holds,
    COALESCE(SUM(b.seats) FILTER (WHERE b.status = 'CONFIRMED'), 0) AS confirmed_bookings,
    e.capacity
- COALESCE(SUM(b.seats) FILTER (WHERE b.status = 'HELD' AND b.expires_at > now()), 0)
- COALESCE(SUM(b.seats) FILTER (WHERE b.status = 'CONFIRMED'), 0) AS available_seats,
    e.created_at
  FROM public.events e
  LEFT JOIN public.bookings b ON b.event_id = e.id
  GROUP BY e.id
  ORDER BY e.created_at DESC;
$$;

-- 2. Read-only Organiser Ledger (strictly restricted to the event creator)
CREATE OR REPLACE FUNCTION public.get_event_ledger(p_event_id UUID)
RETURNS TABLE (
  booking_id UUID,
  user_email TEXT,
  seats INTEGER,
  effective_status TEXT,
  created_at TIMESTAMPTZ,
  confirmed_at TIMESTAMPTZ,
  expires_at TIMESTAMPTZ
)
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  v_creator UUID;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required';
  END IF;

  SELECT created_by INTO v_creator FROM public.events WHERE id = p_event_id;

  -- Server-side check: only the event creator can view this ledger
  IF NOT FOUND OR v_creator <> auth.uid() THEN
    RAISE EXCEPTION 'Forbidden: only the event creator can view this ledger';
  END IF;

  RETURN QUERY
  SELECT
    b.id AS booking_id,
    u.email::TEXT AS user_email,
    b.seats,
    CASE
      WHEN b.status = 'HELD' AND b.expires_at <= now() THEN 'EXPIRED'
      ELSE b.status
    END AS effective_status,
    b.created_at,
    b.confirmed_at,
    b.expires_at
  FROM public.bookings b
  JOIN auth.users u ON u.id = b.user_id
  WHERE b.event_id = p_event_id
  ORDER BY b.created_at DESC;
END;
$$;

--Place a Hold (G1: Row Lock, G2: Lazy Expiry, G5: Exact Math)
CREATE OR REPLACE FUNCTION public.create_hold(
  p_event_id UUID,
  p_seats INTEGER,
  p_ttl_seconds INTEGER DEFAULT 120
)
RETURNS public.bookings
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_capacity INTEGER;
  v_used INTEGER;
  v_hold public.bookings;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Authentication required';
  END IF;

  IF p_seats <= 0 THEN
    RAISE EXCEPTION 'Seats must be greater than 0';
  END IF;

  -- G1: Lock the event row so no two requests can read/write simultaneously
  SELECT capacity INTO v_capacity
  FROM public.events
  WHERE id = p_event_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Event not found';
  END IF;

  -- G2: Lazy expiry — immediately mark any lapsed holds as EXPIRED
  UPDATE public.bookings
  SET status = 'EXPIRED'
  WHERE event_id = p_event_id
    AND status = 'HELD'
    AND expires_at <= now();

  -- G5: Count exact active holds + confirmed bookings
  SELECT COALESCE(SUM(seats), 0) INTO v_used
  FROM public.bookings
  WHERE event_id = p_event_id
    AND status IN ('HELD', 'CONFIRMED');

  -- G1: Strict capacity check inside the lock
  IF (v_used + p_seats) > v_capacity THEN
    RAISE EXCEPTION 'Not enough seats available (% remaining)', (v_capacity - v_used);
  END IF;

  -- Create the hold
  INSERT INTO public.bookings (event_id, user_id, seats, status, expires_at)
  VALUES (p_event_id, v_user_id, p_seats, 'HELD', now() + make_interval(secs => p_ttl_seconds))
  RETURNING * INTO v_hold;

  RETURN v_hold;
END;
$$;

--Confirm a Hold (G2: Expiry Check, G3: Idempotency, G4: Owner Check)
CREATE OR REPLACE FUNCTION public.confirm_hold(
  p_hold_id UUID,
  p_idempotency_key TEXT
)
RETURNS public.bookings
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_booking public.bookings;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Authentication required';
  END IF;

  IF p_idempotency_key IS NULL OR trim(p_idempotency_key) = '' THEN
    RAISE EXCEPTION 'Idempotency key is required';
  END IF;

  -- Lock the specific hold row to prevent concurrent duplicate confirmations
  SELECT * INTO v_booking
  FROM public.bookings
  WHERE id = p_hold_id
  FOR UPDATE;

  -- G4: Server-side owner check
  IF NOT FOUND OR v_booking.user_id <> v_user_id THEN
    RAISE EXCEPTION 'Forbidden: hold not found or does not belong to you';
  END IF;

  -- G3: Idempotency — if already confirmed with this exact key, return stored result
  IF v_booking.status = 'CONFIRMED' AND v_booking.idempotency_key = p_idempotency_key THEN
    RETURN v_booking;
  END IF;

  IF v_booking.status <> 'HELD' THEN
    RAISE EXCEPTION 'Hold cannot be confirmed (current status: %)', v_booking.status;
  END IF;

  -- G2: Reject if TTL has already passed
  IF v_booking.expires_at <= now() THEN
    UPDATE public.bookings SET status = 'EXPIRED' WHERE id = p_hold_id;
    RAISE EXCEPTION 'Hold has expired';
  END IF;

  -- Confirm the booking
  UPDATE public.bookings
  SET status = 'CONFIRMED',
      idempotency_key = p_idempotency_key,
      confirmed_at = now()
  WHERE id = p_hold_id
  RETURNING * INTO v_booking;

  RETURN v_booking;
END;
$$;

--Cancel a Hold or Booking (G4: Owner Check, G5: Safe State Transition)
CREATE OR REPLACE FUNCTION public.cancel_booking(p_booking_id UUID)
RETURNS public.bookings
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_booking public.bookings;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Authentication required';
  END IF;

  SELECT * INTO v_booking
  FROM public.bookings
  WHERE id = p_booking_id
  FOR UPDATE;

  -- G4: Server-side owner check
  IF NOT FOUND OR v_booking.user_id <> v_user_id THEN
    RAISE EXCEPTION 'Forbidden: booking not found or does not belong to you';
  END IF;

  -- G5: Only active holds or confirmed bookings can be cancelled
  IF v_booking.status NOT IN ('HELD', 'CONFIRMED') THEN
    RAISE EXCEPTION 'Cannot cancel booking with status: %', v_booking.status;
  END IF;

  UPDATE public.bookings
  SET status = 'CANCELLED'
  WHERE id = p_booking_id
  RETURNING * INTO v_booking;

  RETURN v_booking;
END;
$$;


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

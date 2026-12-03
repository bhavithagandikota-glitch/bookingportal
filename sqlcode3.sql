GRANT USAGE ON SCHEMA public TO authenticated;

GRANT SELECT, INSERT ON TABLE public.events TO authenticated;
GRANT SELECT ON TABLE public.bookings TO authenticated;

ALTER TABLE public.events ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.bookings ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Authenticated users can view events" ON public.events;
CREATE POLICY "Authenticated users can view events"
  ON public.events FOR SELECT TO authenticated USING (true);

DROP POLICY IF EXISTS "Authenticated users can create events" ON public.events;
CREATE POLICY "Authenticated users can create events"
  ON public.events FOR INSERT TO authenticated WITH CHECK (auth.uid() = created_by);

DROP POLICY IF EXISTS "Users can view own bookings" ON public.bookings;
CREATE POLICY "Users can view own bookings"
  ON public.bookings FOR SELECT TO authenticated USING (auth.uid() = user_id);

DO $$
BEGIN
  IF to_regprocedure('public.get_events_with_availability()') IS NOT NULL THEN
    ALTER FUNCTION public.get_events_with_availability() SET search_path = public;
    GRANT EXECUTE ON FUNCTION public.get_events_with_availability() TO authenticated;
  END IF;

  IF to_regprocedure('public.get_event_ledger(uuid)') IS NOT NULL THEN
    ALTER FUNCTION public.get_event_ledger(UUID) SET search_path = public, auth;
    GRANT EXECUTE ON FUNCTION public.get_event_ledger(UUID) TO authenticated;
  END IF;

  IF to_regprocedure('public.create_hold(uuid,integer,integer)') IS NOT NULL THEN
    ALTER FUNCTION public.create_hold(UUID, INTEGER, INTEGER) SET search_path = public;
    GRANT EXECUTE ON FUNCTION public.create_hold(UUID, INTEGER, INTEGER) TO authenticated;
  END IF;

  IF to_regprocedure('public.confirm_hold(uuid,text)') IS NOT NULL THEN
    ALTER FUNCTION public.confirm_hold(UUID, TEXT) SET search_path = public;
    GRANT EXECUTE ON FUNCTION public.confirm_hold(UUID, TEXT) TO authenticated;
  END IF;

  IF to_regprocedure('public.cancel_booking(uuid)') IS NOT NULL THEN
    ALTER FUNCTION public.cancel_booking(UUID) SET search_path = public;
    GRANT EXECUTE ON FUNCTION public.cancel_booking(UUID) TO authenticated;
  END IF;
END $$;

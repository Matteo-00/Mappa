-- ============================================================
-- ACCESSO OSPITE (senza account)
--
-- Chi entra con "Continua come ospite" non ha fatto il login: per Supabase
-- è il ruolo "anon". Finora i contenuti si leggevano solo da collegati
-- ("TO authenticated"): questo script aggiunge la SOLA LETTURA dei contenuti
-- pubblici anche per gli ospiti. Non cambia nient'altro:
--   - scrivere, modificare, cancellare: come prima (admin / utenti collegati)
--   - bozze degli eventi e contenuti storici non pubblicati: restano nascosti
--   - dati degli utenti, segnalazioni, impostazioni: restano privati
--
-- Da eseguire una volta in Supabase → SQL Editor. Si può rieseguire.
-- ============================================================

DO $$
DECLARE
  t TEXT;
BEGIN
  -- Contenuti sempre pubblici
  FOREACH t IN ARRAY ARRAY[
    'ristoranti', 'bar', 'hotel', 'itinerari', 'luoghi',
    'storia_epoche', 'storia_pagina',
    'recensioni', 'recensioni_traduzioni', 'content_translations'
  ] LOOP
    IF to_regclass('public.' || t) IS NOT NULL THEN
      EXECUTE format('GRANT SELECT ON public.%I TO anon;', t);
      EXECUTE format('DROP POLICY IF EXISTS "guest_read_%1$s" ON public.%1$I;', t);
      EXECUTE format(
        'CREATE POLICY "guest_read_%1$s" ON public.%1$I FOR SELECT TO anon USING (true);',
        t
      );
    END IF;
  END LOOP;

  -- Eventi: solo quelli pubblicati (le bozze le vede solo l'admin)
  IF to_regclass('public.eventi') IS NOT NULL THEN
    GRANT SELECT ON public.eventi TO anon;
    DROP POLICY IF EXISTS "guest_read_eventi" ON public.eventi;
    CREATE POLICY "guest_read_eventi" ON public.eventi
      FOR SELECT TO anon USING (stato = 'pubblicato');
  END IF;

  -- Storia: solo i contenuti pubblicati
  IF to_regclass('public.storia_contenuti') IS NOT NULL THEN
    GRANT SELECT ON public.storia_contenuti TO anon;
    DROP POLICY IF EXISTS "guest_read_storia_contenuti" ON public.storia_contenuti;
    CREATE POLICY "guest_read_storia_contenuti" ON public.storia_contenuti
      FOR SELECT TO anon USING (is_published = true);
  END IF;
END $$;

-- ============================================================
-- VISIT GUBBIO - ISCRIZIONI E RINNOVI (pagina visitgubbio.eu/reports)
-- ============================================================
-- Esegui TUTTO nel "SQL Editor" di Supabase. Si può rilanciare.
--
-- Le attività che pagano la quota annuale: anagrafica e dati di
-- fatturazione (iscritti) e lo storico dei pagamenti (pagamenti_iscritti).
-- Ogni pagamento vale un anno dal giorno in cui viene fatto: la scadenza
-- è salvata nel pagamento. Tutto visibile e modificabile SOLO dagli admin.
-- ============================================================

CREATE TABLE IF NOT EXISTS public.iscritti (
  id               UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  denominazione    TEXT NOT NULL,
  nome             TEXT,
  cognome          TEXT,
  piva_cf          TEXT,
  categoria        TEXT NOT NULL DEFAULT 'ristorante'
                   CHECK (categoria IN ('ristorante', 'bar', 'streetfood', 'hotel', 'bnb',
                                        'agriturismo', 'negozio', 'sport', 'altro')),
  email            TEXT,
  telefono         TEXT,
  sede             TEXT,
  pec              TEXT,
  sdi              TEXT,
  codice_sanitario TEXT,
  sito_social      TEXT,
  note             TEXT,
  created_at       TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at       TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.pagamenti_iscritti (
  id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  iscritto_id     UUID NOT NULL REFERENCES public.iscritti(id) ON DELETE CASCADE,
  -- iscrizione = primo pagamento, rinnovo = i successivi
  tipo            TEXT NOT NULL DEFAULT 'iscrizione' CHECK (tipo IN ('iscrizione', 'rinnovo')),
  data_pagamento  DATE NOT NULL DEFAULT CURRENT_DATE,
  importo         NUMERIC(10, 2) NOT NULL CHECK (importo >= 0),
  scadenza        DATE NOT NULL,
  note            TEXT,
  created_at      TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_pagamenti_iscritti_iscritto
  ON public.pagamenti_iscritti (iscritto_id, scadenza DESC);

-- updated_at aggiornato da solo
CREATE OR REPLACE FUNCTION public.iscritti_touch() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  NEW.updated_at := now();
  RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS iscritti_touch ON public.iscritti;
CREATE TRIGGER iscritti_touch BEFORE UPDATE ON public.iscritti
  FOR EACH ROW EXECUTE FUNCTION public.iscritti_touch();

-- Solo admin
ALTER TABLE public.iscritti ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.pagamenti_iscritti ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "iscritti_admin_all" ON public.iscritti;
CREATE POLICY "iscritti_admin_all" ON public.iscritti
  FOR ALL TO authenticated
  USING (public.is_admin()) WITH CHECK (public.is_admin());

DROP POLICY IF EXISTS "pagamenti_iscritti_admin_all" ON public.pagamenti_iscritti;
CREATE POLICY "pagamenti_iscritti_admin_all" ON public.pagamenti_iscritti
  FOR ALL TO authenticated
  USING (public.is_admin()) WITH CHECK (public.is_admin());

REVOKE ALL ON public.iscritti, public.pagamenti_iscritti FROM anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.iscritti, public.pagamenti_iscritti TO authenticated;

NOTIFY pgrst, 'reload schema';

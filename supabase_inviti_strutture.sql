-- ============================================================
-- VISIT GUBBIO - INVITI ALLE STRUTTURE (pagina visitgubbio.eu/reports)
-- ============================================================
-- Esegui TUTTO nel "SQL Editor" di Supabase. Si può rilanciare.
--
-- Elenco di hotel, agriturismi, B&B... di Gubbio a cui mandare l'invito
-- a entrare in Visit Gubbio, con lo stato di ogni invio. Lo vedono e lo
-- modificano SOLO gli admin; le email partono dalla funzione
-- "gestione-attivita" (azione "invita").
-- ============================================================

CREATE TABLE IF NOT EXISTS public.inviti_strutture (
  id                UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  nome              TEXT NOT NULL,
  tipo              TEXT NOT NULL DEFAULT 'altro',
  indirizzo         TEXT,
  telefono          TEXT,
  email             TEXT NOT NULL,
  sito              TEXT,
  fonte             TEXT,
  -- da_inviare / inviata / risposto / non_contattare
  stato             TEXT NOT NULL DEFAULT 'da_inviare'
                    CHECK (stato IN ('da_inviare', 'inviata', 'risposto', 'non_contattare')),
  invii             INT  NOT NULL DEFAULT 0,
  prima_inviata_at  TIMESTAMPTZ,
  ultima_inviata_at TIMESTAMPTZ,
  risposto_at       TIMESTAMPTZ,
  note              TEXT,
  created_at        TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- La stessa email può servire più strutture (stesso titolare): è unica
-- la coppia email + nome.
DROP INDEX IF EXISTS public.inviti_email_unica;
CREATE UNIQUE INDEX IF NOT EXISTS inviti_email_nome_unici
  ON public.inviti_strutture (lower(email), lower(nome));

ALTER TABLE public.inviti_strutture ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "inviti_admin_select" ON public.inviti_strutture;
CREATE POLICY "inviti_admin_select" ON public.inviti_strutture
  FOR SELECT TO authenticated USING (public.is_admin());

DROP POLICY IF EXISTS "inviti_admin_insert" ON public.inviti_strutture;
CREATE POLICY "inviti_admin_insert" ON public.inviti_strutture
  FOR INSERT TO authenticated WITH CHECK (public.is_admin());

DROP POLICY IF EXISTS "inviti_admin_update" ON public.inviti_strutture;
CREATE POLICY "inviti_admin_update" ON public.inviti_strutture
  FOR UPDATE TO authenticated
  USING (public.is_admin()) WITH CHECK (public.is_admin());

DROP POLICY IF EXISTS "inviti_admin_delete" ON public.inviti_strutture;
CREATE POLICY "inviti_admin_delete" ON public.inviti_strutture
  FOR DELETE TO authenticated USING (public.is_admin());

GRANT SELECT, INSERT, UPDATE, DELETE ON public.inviti_strutture TO authenticated;

NOTIFY pgrst, 'reload schema';

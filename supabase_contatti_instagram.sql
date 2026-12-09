-- ============================================================
-- VISIT GUBBIO - CONTATTI INSTAGRAM (pagina visitgubbio.eu/reports)
-- ============================================================
-- Esegui TUTTO nel "SQL Editor" di Supabase. Si può rilanciare.
--
-- Elenco dei locali (ristoranti, bar, street food...) contattati a mano
-- su Instagram: quando è partito il messaggio, l'appuntamento preso e la
-- firma del modulo privacy. Lo vedono e lo modificano SOLO gli admin.
-- ============================================================

CREATE TABLE IF NOT EXISTS public.contatti_instagram (
  id                UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  nome              TEXT NOT NULL,
  categoria         TEXT NOT NULL DEFAULT 'ristorante'
                    CHECK (categoria IN ('ristorante', 'bar', 'streetfood', 'altro')),
  instagram         TEXT,
  messaggio_at      TIMESTAMPTZ,
  appuntamento_at   TIMESTAMPTZ,
  -- presenza / video
  appuntamento_tipo TEXT CHECK (appuntamento_tipo IN ('presenza', 'video')),
  contratto_at      TIMESTAMPTZ,
  note              TEXT,
  created_at        TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE UNIQUE INDEX IF NOT EXISTS contatti_instagram_nome_unico
  ON public.contatti_instagram (lower(nome), categoria);

ALTER TABLE public.contatti_instagram ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "contatti_ig_admin_select" ON public.contatti_instagram;
CREATE POLICY "contatti_ig_admin_select" ON public.contatti_instagram
  FOR SELECT TO authenticated USING (public.is_admin());

DROP POLICY IF EXISTS "contatti_ig_admin_insert" ON public.contatti_instagram;
CREATE POLICY "contatti_ig_admin_insert" ON public.contatti_instagram
  FOR INSERT TO authenticated WITH CHECK (public.is_admin());

DROP POLICY IF EXISTS "contatti_ig_admin_update" ON public.contatti_instagram;
CREATE POLICY "contatti_ig_admin_update" ON public.contatti_instagram
  FOR UPDATE TO authenticated
  USING (public.is_admin()) WITH CHECK (public.is_admin());

DROP POLICY IF EXISTS "contatti_ig_admin_delete" ON public.contatti_instagram;
CREATE POLICY "contatti_ig_admin_delete" ON public.contatti_instagram
  FOR DELETE TO authenticated USING (public.is_admin());

REVOKE ALL ON public.contatti_instagram FROM anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.contatti_instagram TO authenticated;

NOTIFY pgrst, 'reload schema';

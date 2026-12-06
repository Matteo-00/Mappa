-- ============================================================
-- VISIT GUBBIO - NUOVE CATEGORIE: STREET FOOD E B&B (dicembre 2026)
-- ============================================================
-- Esegui TUTTO nel "SQL Editor" di Supabase. Si può rilanciare senza errori.
--
-- Street food (sotto "Dove mangiare") e B&B (sotto "Dove dormire") stanno
-- nella tabella "luoghi" come gli agriturismi: qui si ammettono i due
-- nuovi tipi.
-- ============================================================

ALTER TABLE public.luoghi
  DROP CONSTRAINT IF EXISTS luoghi_tipo_check;

ALTER TABLE public.luoghi
  ADD CONSTRAINT luoghi_tipo_check
  CHECK (tipo IN ('chiesa', 'museo', 'negozio', 'sport', 'parcheggio', 'agriturismo',
                  'ascensore', 'bagno', 'streetfood', 'bnb'));

NOTIFY pgrst, 'reload schema';

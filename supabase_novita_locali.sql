-- ============================================================
-- Visit Gubbio — Novità locali
--   1. Nuove categorie Pub, Gelaterie, Drink room e Discoteche (tabella luoghi)
--   2. Sezione Menu / Listino prezzi separata dalle foto
--   3. Posti auto dei parcheggi
--   4. Eventi proposti dai titolari (approvazione entro 3 giorni)
--
-- Si può eseguire più volte senza problemi.
-- Dopo: ridistribuire la funzione  gestione-attivita
-- ============================================================


-- 1. PUB, GELATERIE, DRINK ROOM E DISCOTECHE --------------------------------------------------
ALTER TABLE public.luoghi DROP CONSTRAINT IF EXISTS luoghi_tipo_check;
ALTER TABLE public.luoghi
  ADD CONSTRAINT luoghi_tipo_check
  CHECK (tipo IN ('chiesa', 'museo', 'negozio', 'sport', 'parcheggio', 'agriturismo',
                  'ascensore', 'bagno', 'streetfood', 'bnb', 'pub', 'gelateria', 'drinkroom', 'discoteca'));


-- 2. MENU (fino a 6 foto, separate dalle 6 foto del locale) -----------
ALTER TABLE public.ristoranti ADD COLUMN IF NOT EXISTS menu JSONB NOT NULL DEFAULT '[]'::jsonb;
ALTER TABLE public.bar        ADD COLUMN IF NOT EXISTS menu JSONB NOT NULL DEFAULT '[]'::jsonb;
ALTER TABLE public.hotel      ADD COLUMN IF NOT EXISTS menu JSONB NOT NULL DEFAULT '[]'::jsonb;
ALTER TABLE public.luoghi     ADD COLUMN IF NOT EXISTS menu JSONB NOT NULL DEFAULT '[]'::jsonb;


-- 3. POSTI AUTO DEI PARCHEGGI (li inseriscono gli admin) --------------
ALTER TABLE public.luoghi ADD COLUMN IF NOT EXISTS posti INTEGER;
ALTER TABLE public.luoghi DROP CONSTRAINT IF EXISTS luoghi_posti_check;
ALTER TABLE public.luoghi
  ADD CONSTRAINT luoghi_posti_check CHECK (posti IS NULL OR (posti >= 0 AND posti <= 100000));


-- 4. EVENTI DEI TITOLARI ----------------------------------------------
-- Gli eventi pubblicati restano nella tabella "eventi" di sempre, con il
-- riferimento all'attività che li organizza ("Organizzato da ...").
ALTER TABLE public.eventi
  ADD COLUMN IF NOT EXISTS entity_type TEXT,
  ADD COLUMN IF NOT EXISTS entity_id UUID,
  ADD COLUMN IF NOT EXISTS entity_nome TEXT;

-- Le proposte: le scrive solo la funzione gestione-attivita (che controlla
-- che chi propone gestisca davvero l'attività). Il titolare vede le sue,
-- gli admin vedono tutto.
CREATE TABLE IF NOT EXISTS public.eventi_proposte (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  entity_type TEXT NOT NULL CHECK (entity_type IN ('ristoranti', 'bar', 'hotel', 'luoghi')),
  entity_id UUID NOT NULL,
  entity_nome TEXT NOT NULL DEFAULT '',
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  titolo TEXT NOT NULL,
  descrizione TEXT NOT NULL DEFAULT '',
  luogo TEXT NOT NULL DEFAULT '',
  latitudine DOUBLE PRECISION,
  longitudine DOUBLE PRECISION,
  data_inizio TIMESTAMPTZ NOT NULL,
  data_fine TIMESTAMPTZ NOT NULL,
  image_url TEXT,
  stato TEXT NOT NULL DEFAULT 'in_revisione'
        CHECK (stato IN ('in_revisione', 'approvata', 'rifiutata', 'pubblicata_auto')),
  motivo TEXT,
  evento_id UUID REFERENCES public.eventi(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  deciso_at TIMESTAMPTZ
);

CREATE INDEX IF NOT EXISTS idx_eventi_proposte_stato ON public.eventi_proposte(stato, created_at);
CREATE INDEX IF NOT EXISTS idx_eventi_proposte_entity ON public.eventi_proposte(entity_type, entity_id);

ALTER TABLE public.eventi_proposte ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "eventi_proposte_read" ON public.eventi_proposte;
CREATE POLICY "eventi_proposte_read" ON public.eventi_proposte
  FOR SELECT TO authenticated
  USING (user_id = auth.uid() OR public.is_admin());
-- Nessuna policy di INSERT/UPDATE/DELETE: solo la funzione (service role).

NOTIFY pgrst, 'reload schema';

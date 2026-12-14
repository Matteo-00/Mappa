-- ============================================================
-- VISIT GUBBIO - CONTATTI UNIFICATI (visitgubbio.eu/reports → Contatti)
-- ============================================================
-- Esegui TUTTO nel "SQL Editor" di Supabase. Si può rilanciare.
--
-- Un'unica lista di contatti: per ogni attività uno STATO chiaro
-- (da contattare, contattato, in trattativa, aderito, non interessato,
-- non contattare), i CANALI già usati (Instagram, email, telefono,
-- WhatsApp, di persona) e la data dell'ultimo contatto.
-- La vecchia lista "Inviti email" viene riversata qui: chi aveva già
-- ricevuto l'email risulta contattato via email, chi aveva detto NO
-- risulta "non contattare". Non si perde niente.
-- ============================================================

ALTER TABLE public.contatti_instagram ADD COLUMN IF NOT EXISTS stato TEXT NOT NULL DEFAULT 'da_contattare';
ALTER TABLE public.contatti_instagram ADD COLUMN IF NOT EXISTS canali TEXT[] NOT NULL DEFAULT '{}';
ALTER TABLE public.contatti_instagram ADD COLUMN IF NOT EXISTS ultimo_contatto_at TIMESTAMPTZ;

ALTER TABLE public.contatti_instagram DROP CONSTRAINT IF EXISTS contatti_instagram_stato_check;
ALTER TABLE public.contatti_instagram ADD CONSTRAINT contatti_instagram_stato_check
  CHECK (stato IN ('da_contattare', 'contattato', 'trattativa', 'aderito', 'non_interessato', 'non_contattare'));

ALTER TABLE public.contatti_instagram DROP CONSTRAINT IF EXISTS contatti_instagram_canali_check;
ALTER TABLE public.contatti_instagram ADD CONSTRAINT contatti_instagram_canali_check
  CHECK (canali <@ ARRAY['instagram', 'email', 'telefono', 'whatsapp', 'persona']::TEXT[]);

-- Le categorie nuove dell'app (pub, gelaterie, drink room, discoteche)
ALTER TABLE public.contatti_instagram DROP CONSTRAINT IF EXISTS contatti_instagram_categoria_check;
ALTER TABLE public.contatti_instagram ADD CONSTRAINT contatti_instagram_categoria_check
  CHECK (categoria IN ('ristorante', 'pub', 'bar', 'drinkroom', 'gelateria', 'streetfood',
                       'agriturismo', 'hotel', 'bnb', 'affittacamere', 'casa_vacanze', 'campeggio',
                       'negozio', 'sport', 'discoteca', 'altro'));

-- 1. Stato e canali dai dati che c'erano già
UPDATE public.contatti_instagram SET stato = CASE
    WHEN contratto_at    IS NOT NULL THEN 'aderito'
    WHEN appuntamento_at IS NOT NULL THEN 'trattativa'
    WHEN messaggio_at    IS NOT NULL THEN 'contattato'
    ELSE 'da_contattare' END
  WHERE stato = 'da_contattare';

UPDATE public.contatti_instagram SET canali = array_append(canali, canale)
  WHERE canale IS NOT NULL AND NOT (canale = ANY (canali));

UPDATE public.contatti_instagram SET ultimo_contatto_at = messaggio_at
  WHERE ultimo_contatto_at IS NULL AND messaggio_at IS NOT NULL;

-- 2. La vecchia lista "Inviti email"
DO $$
BEGIN
  IF to_regclass('public.inviti_strutture') IS NULL THEN RETURN; END IF;

  -- strutture che non erano ancora nei contatti
  INSERT INTO public.contatti_instagram (nome, categoria, email, telefono, indirizzo)
  SELECT DISTINCT ON (lower(s.nome), c.cat) s.nome, c.cat, s.email, s.telefono, s.indirizzo
  FROM public.inviti_strutture s
  CROSS JOIN LATERAL (SELECT CASE
      WHEN lower(s.tipo) ~ 'agri' THEN 'agriturismo'
      WHEN lower(s.tipo) ~ '(b\s*&\s*b|bed|breakfast|^bnb$)' THEN 'bnb'
      WHEN lower(s.tipo) ~ '(hotel|albergo|resid)' THEN 'hotel'
      WHEN lower(s.tipo) ~ 'affitta' THEN 'affittacamere'
      WHEN lower(s.tipo) ~ '(casa|vacanz|appart)' THEN 'casa_vacanze'
      WHEN lower(s.tipo) ~ 'camp' THEN 'campeggio'
      ELSE 'altro' END AS cat) c
  WHERE NOT EXISTS (SELECT 1 FROM public.contatti_instagram x WHERE lower(x.nome) = lower(s.nome))
  ORDER BY lower(s.nome), c.cat
  ON CONFLICT (lower(nome), categoria) DO NOTHING;

  -- invii, risposte e "non contattare" (stesso nome)
  UPDATE public.contatti_instagram c SET
    email = COALESCE(c.email, s.email),
    telefono = COALESCE(c.telefono, s.telefono),
    canali = CASE WHEN s.invii > 0 AND NOT ('email' = ANY (c.canali))
                  THEN array_append(c.canali, 'email') ELSE c.canali END,
    messaggio_at = COALESCE(c.messaggio_at, s.prima_inviata_at),
    ultimo_contatto_at = GREATEST(c.ultimo_contatto_at, s.ultima_inviata_at),
    stato = CASE
      WHEN c.stato IN ('da_contattare', 'contattato') AND s.stato = 'non_contattare' THEN 'non_contattare'
      WHEN c.stato IN ('da_contattare', 'contattato') AND s.stato = 'risposto' THEN 'trattativa'
      WHEN c.stato = 'da_contattare' AND s.invii > 0 THEN 'contattato'
      ELSE c.stato END
  FROM public.inviti_strutture s
  WHERE lower(c.nome) = lower(s.nome);
END $$;

CREATE INDEX IF NOT EXISTS contatti_instagram_stato_idx ON public.contatti_instagram (stato);

NOTIFY pgrst, 'reload schema';

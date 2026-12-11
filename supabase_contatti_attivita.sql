-- ============================================================
-- VISIT GUBBIO - CONTATTI CON LE ATTIVITÀ (visitgubbio.eu/reports → Contatti)
-- ============================================================
-- Esegui TUTTO nel "SQL Editor" di Supabase. Si può rilanciare: non crea
-- doppioni e non tocca i contatti già segnati.
--
-- Una sola lista, divisa per categoria (ristoranti, bar, agriturismi,
-- hotel...), con chi abbiamo contattato (e come), l'appuntamento e la
-- firma della privacy. Lo vedono e lo modificano SOLO gli admin.
--
-- Fa anche:
--  1. aggiunge i 64 ristoranti e i 51 bar di Gubbio;
--  2. copia le strutture dell'elenco "Inviti email" (agriturismi, hotel,
--     B&B...): chi ha già ricevuto l'invito risulta "contattato via email".
-- (La tabella si chiama ancora contatti_instagram per non perdere i dati.)
-- ============================================================

CREATE TABLE IF NOT EXISTS public.contatti_instagram (
  id                UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  nome              TEXT NOT NULL,
  categoria         TEXT NOT NULL DEFAULT 'ristorante',
  instagram         TEXT,
  messaggio_at      TIMESTAMPTZ,
  appuntamento_at   TIMESTAMPTZ,
  appuntamento_tipo TEXT CHECK (appuntamento_tipo IN ('presenza', 'video')),
  contratto_at      TIMESTAMPTZ,
  note              TEXT,
  created_at        TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Nuove colonne: come li abbiamo contattati e i recapiti
ALTER TABLE public.contatti_instagram ADD COLUMN IF NOT EXISTS canale    TEXT;
ALTER TABLE public.contatti_instagram ADD COLUMN IF NOT EXISTS email     TEXT;
ALTER TABLE public.contatti_instagram ADD COLUMN IF NOT EXISTS telefono  TEXT;
ALTER TABLE public.contatti_instagram ADD COLUMN IF NOT EXISTS indirizzo TEXT;

-- Tutte le categorie
ALTER TABLE public.contatti_instagram DROP CONSTRAINT IF EXISTS contatti_instagram_categoria_check;
ALTER TABLE public.contatti_instagram ADD CONSTRAINT contatti_instagram_categoria_check
  CHECK (categoria IN ('ristorante', 'bar', 'streetfood', 'agriturismo', 'hotel', 'bnb',
                       'affittacamere', 'casa_vacanze', 'campeggio', 'negozio', 'sport', 'altro'));
ALTER TABLE public.contatti_instagram DROP CONSTRAINT IF EXISTS contatti_instagram_canale_check;
ALTER TABLE public.contatti_instagram ADD CONSTRAINT contatti_instagram_canale_check
  CHECK (canale IS NULL OR canale IN ('instagram', 'email', 'telefono', 'whatsapp', 'persona'));

-- Chi era già segnato come contattato, lo era su Instagram
UPDATE public.contatti_instagram SET canale = 'instagram'
  WHERE messaggio_at IS NOT NULL AND canale IS NULL;

CREATE UNIQUE INDEX IF NOT EXISTS contatti_instagram_nome_unico
  ON public.contatti_instagram (lower(nome), categoria);

-- Solo admin
ALTER TABLE public.contatti_instagram ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "contatti_ig_admin_select" ON public.contatti_instagram;
CREATE POLICY "contatti_ig_admin_select" ON public.contatti_instagram
  FOR SELECT TO authenticated USING (public.is_admin());
DROP POLICY IF EXISTS "contatti_ig_admin_insert" ON public.contatti_instagram;
CREATE POLICY "contatti_ig_admin_insert" ON public.contatti_instagram
  FOR INSERT TO authenticated WITH CHECK (public.is_admin());
DROP POLICY IF EXISTS "contatti_ig_admin_update" ON public.contatti_instagram;
CREATE POLICY "contatti_ig_admin_update" ON public.contatti_instagram
  FOR UPDATE TO authenticated USING (public.is_admin()) WITH CHECK (public.is_admin());
DROP POLICY IF EXISTS "contatti_ig_admin_delete" ON public.contatti_instagram;
CREATE POLICY "contatti_ig_admin_delete" ON public.contatti_instagram
  FOR DELETE TO authenticated USING (public.is_admin());

REVOKE ALL ON public.contatti_instagram FROM anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.contatti_instagram TO authenticated;

-- 1. Ristoranti e bar di Gubbio (tra parentesi nelle note)
INSERT INTO public.contatti_instagram (nome, categoria, note) VALUES
  ('120 grammi', 'ristorante', 'take away'),
  ('Agriturismo La Scuderia', 'ristorante', NULL),
  ('Al Casellino', 'ristorante', 'pizza take away, Via Beniamino Ubaldi'),
  ('All''Antico Frantoio', 'ristorante', 'ristorante pizzeria'),
  ('Antica Osteria', 'ristorante', NULL),
  ('Bar Trattoria Il Coppo', 'ristorante', NULL),
  ('Bella Ischia', 'ristorante', 'pizzeria, Corso Garibaldi'),
  ('Bosone Garden', 'ristorante', 'Via Mastro Giorgio 1'),
  ('Carosati', 'ristorante', 'pizzeria'),
  ('Conte Fabiani', 'ristorante', NULL),
  ('Cucina 89', 'ristorante', NULL),
  ('Cuor di Pizza', 'ristorante', 'take away'),
  ('Dalcioppa', 'ristorante', 'pizzeria'),
  ('Dry', 'ristorante', 'pizzeria, Via Cavour 10'),
  ('Dulcis in Fundo', 'ristorante', NULL),
  ('Ex Deposito Locomotrici a Vapore della FAC', 'ristorante', NULL),
  ('Faro Rosso', 'ristorante', NULL),
  ('Federico da Montefeltro', 'ristorante', NULL),
  ('Gargotta Take Away', 'ristorante', 'Via Campo di Marte 28'),
  ('Il Borghetto', 'ristorante', 'ristorante pizzeria'),
  ('Il Lepre', 'ristorante', NULL),
  ('Il Panaro', 'ristorante', NULL),
  ('Il Picchio Verde', 'ristorante', 'Via Savelli della Porta 65'),
  ('Il Postino', 'ristorante', 'pizzeria'),
  ('Isidoro', 'ristorante', NULL),
  ('Istanbul Kebab', 'ristorante', 'Piazza 40 Martiri 43'),
  ('L''Arte Contadina', 'ristorante', 'ristorante pizzeria, Via Europa'),
  ('L''Oca Blu', 'ristorante', 'Monteluiano'),
  ('La Balestra', 'ristorante', NULL),
  ('La Cantina', 'ristorante', NULL),
  ('La Cia', 'ristorante', 'burger'),
  ('La Contessa', 'ristorante', 'ristorante pizzeria'),
  ('La Contrada', 'ristorante', 'ristorante pizzeria'),
  ('La Cresceria', 'ristorante', NULL),
  ('La Dolce Vita', 'ristorante', NULL),
  ('La Locanda del Tartufo', 'ristorante', 'Via dei Consoli 111'),
  ('Lo Spicchio', 'ristorante', 'pizza take away'),
  ('Locanda del Duca', 'ristorante', 'Via Ambrogio Piccardi 1'),
  ('Madonne et Messeri', 'ristorante', NULL),
  ('Mangia e Gusta', 'ristorante', 'pizzeria'),
  ('Oasi Verde Mengara', 'ristorante', NULL),
  ('Officina dei Sapori', 'ristorante', NULL),
  ('Osteria Cernicchi', 'ristorante', 'Piazza Giordano Bruno 2'),
  ('Osteria del Bottaccione', 'ristorante', NULL),
  ('Osteria del Re', 'ristorante', NULL),
  ('Pizza al Taglio', 'ristorante', 'take away'),
  ('Pizzeria al Taglio da Mauro', 'ristorante', NULL),
  ('Pizzeria Anima & Core', 'ristorante', NULL),
  ('Pizzeria da Monica', 'ristorante', 'take away'),
  ('Pizzeria dal Conte', 'ristorante', 'Padule'),
  ('Pizzeria dal Massy', 'ristorante', 'Via Cairoli 8'),
  ('Red Food', 'ristorante', 'burger take away'),
  ('Ristorante dei Consoli', 'ristorante', NULL),
  ('Ristorante Pizzeria da Emma', 'ristorante', NULL),
  ('Ristorante Pizzeria da Fulvio', 'ristorante', NULL),
  ('Ristorante Pizzeria PoggioManente', 'ristorante', NULL),
  ('Ristorante San Benedetto', 'ristorante', NULL),
  ('Rui Sushi', 'ristorante', 'Via Don Giuseppe Diana'),
  ('San Bartolomeo', 'ristorante', NULL),
  ('Sporting Hotel', 'ristorante', NULL),
  ('Taverna del Lupo', 'ristorante', NULL),
  ('Tessenaca', 'ristorante', NULL),
  ('Trattoria La Lanterna', 'ristorante', 'Via Gioia 23'),
  ('Trattoria San Martino', 'ristorante', NULL),
  ('7000 Caffè', 'bar', NULL),
  ('Al Ponte', 'bar', NULL),
  ('Amadeus', 'bar', 'pub'),
  ('Bar 2000', 'bar', NULL),
  ('Bar Bomboletti', 'bar', 'Casamorcia'),
  ('Bar Corona', 'bar', NULL),
  ('Bar delle Logge', 'bar', NULL),
  ('Bar Ducale', 'bar', NULL),
  ('Bar Emma', 'bar', NULL),
  ('Bar Europa', 'bar', NULL),
  ('Bar Fontevole', 'bar', NULL),
  ('Bar Jolly', 'bar', NULL),
  ('Bar Luigi', 'bar', NULL),
  ('Bar Madonna del Ponte', 'bar', NULL),
  ('Bar Mocaiana', 'bar', NULL),
  ('Bar Moderno', 'bar', NULL),
  ('Bar Mundial', 'bar', 'Padule, Via Lodi 4'),
  ('Bar Pasticceria Gli Angeli', 'bar', NULL),
  ('Bar Pizzeria Casamorcia', 'bar', 'Via dell''Assino 314'),
  ('Bar San Martino', 'bar', NULL),
  ('Bar Semonte', 'bar', NULL),
  ('Bar Sonic', 'bar', NULL),
  ('Bar Vagnarelli', 'bar', NULL),
  ('Bar-Gelateria 5 Colli', 'bar', 'gelateria'),
  ('Billopoto', 'bar', 'pub'),
  ('Black Bar', 'bar', NULL),
  ('Caffè del Teatro', 'bar', NULL),
  ('Caffè Firenze', 'bar', NULL),
  ('Caffè San Marco', 'bar', 'Via dei Cinque Colli 21'),
  ('Centrale', 'bar', NULL),
  ('Civico 10', 'bar', 'Corso Garibaldi 10'),
  ('Don Navarro', 'bar', NULL),
  ('Dragoni', 'bar', NULL),
  ('Due Bi Bar', 'bar', NULL),
  ('Fusion', 'bar', 'pub'),
  ('I Giardini Pensili', 'bar', NULL),
  ('Il Barre', 'bar', NULL),
  ('Il Luppolo – Drink & Burger', 'bar', 'pub, Via del Chiascio 16'),
  ('L''Arte Golosa', 'bar', 'gelateria'),
  ('L''Eugubino', 'bar', NULL),
  ('La Contessa', 'bar', NULL),
  ('La Gelateria – Via Perugina 81', 'bar', 'Via Perugina 81'),
  ('La Gelateria – Via della Repubblica 21', 'bar', 'Via della Repubblica 21'),
  ('La Meridiana', 'bar', 'gelateria'),
  ('Le 2 Rose', 'bar', NULL),
  ('Marino Lo Spuntino', 'bar', NULL),
  ('Martintempo', 'bar', 'pub'),
  ('New York', 'bar', NULL),
  ('Padeletti', 'bar', NULL),
  ('The Village', 'bar', 'pub'),
  ('Trix Bar', 'bar', NULL)
ON CONFLICT (lower(nome), categoria) DO NOTHING;

-- 2. Le strutture dell'elenco "Inviti email" (se la tabella esiste)
DO $$
BEGIN
  IF to_regclass('public.inviti_strutture') IS NOT NULL THEN
    INSERT INTO public.contatti_instagram (nome, categoria, email, telefono, indirizzo, messaggio_at, canale)
    SELECT DISTINCT ON (lower(s.nome), c.cat)
      s.nome, c.cat, s.email, s.telefono, s.indirizzo,
      s.prima_inviata_at,
      CASE WHEN s.prima_inviata_at IS NOT NULL THEN 'email' END
    FROM public.inviti_strutture s
    CROSS JOIN LATERAL (SELECT CASE
        WHEN lower(s.tipo) ~ 'agri' THEN 'agriturismo'
        WHEN lower(s.tipo) ~ '(b\s*&\s*b|bed|breakfast|^bnb$)' THEN 'bnb'
        WHEN lower(s.tipo) ~ '(hotel|albergo|resid)' THEN 'hotel'
        WHEN lower(s.tipo) ~ 'affitta' THEN 'affittacamere'
        WHEN lower(s.tipo) ~ '(casa|vacanz|appart)' THEN 'casa_vacanze'
        WHEN lower(s.tipo) ~ 'camp' THEN 'campeggio'
        ELSE 'altro' END AS cat) c
    ORDER BY lower(s.nome), c.cat, s.prima_inviata_at NULLS LAST
    ON CONFLICT (lower(nome), categoria) DO NOTHING;
  END IF;
END $$;

NOTIFY pgrst, 'reload schema';

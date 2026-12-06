-- ============================================================
-- VISIT GUBBIO - FOTO DELLE ATTIVITÀ E GESTIONE DA PARTE DEI TITOLARI
-- ============================================================
-- Esegui questo script UNA VOLTA nel "SQL Editor" di Supabase, tutto
-- insieme. Si può rieseguire senza errori.
--
-- Cosa aggiunge:
--   1. "Menu e foto" / "Listino e foto" / "Galleria": fino a 6 foto per
--      ristoranti, bar, hotel, agriturismi, botteghe e sport
--      (colonna "galleria").
--   2. "Gestisci questa attività": le richieste dei titolari
--      (tabella gestioni_attivita), approvate solo a mano dagli admin.
--   3. Le modifiche proposte dai titolari (tabella modifiche_attivita):
--      restano in revisione; se gli admin non decidono entro 2 giorni
--      si pubblicano da sole (programma automatico ogni ora).
--
-- Tutte le scritture passano dalla funzione "gestione-attivita", che
-- controlla chi sta facendo cosa: dall'app si può solo leggere.
-- ============================================================


-- ============================================================
-- 1. FOTO (fino a 6 per attività)
-- Ogni foto è {"url": "...", "thumb": "..."} (thumb = miniatura).
-- ============================================================

ALTER TABLE public.ristoranti ADD COLUMN IF NOT EXISTS galleria JSONB NOT NULL DEFAULT '[]'::jsonb;
ALTER TABLE public.bar        ADD COLUMN IF NOT EXISTS galleria JSONB NOT NULL DEFAULT '[]'::jsonb;
ALTER TABLE public.hotel      ADD COLUMN IF NOT EXISTS galleria JSONB NOT NULL DEFAULT '[]'::jsonb;
ALTER TABLE public.luoghi     ADD COLUMN IF NOT EXISTS galleria JSONB NOT NULL DEFAULT '[]'::jsonb;

-- Solo i titolari APPROVATI caricano foto, e solo nella loro cartella
-- "gestori/<id utente>/..." del bucket "immagini" (gli admin possono già
-- caricare ovunque). Un utente normale non può caricare niente.
DROP POLICY IF EXISTS "immagini_gestori_insert" ON storage.objects;
CREATE POLICY "immagini_gestori_insert"
  ON storage.objects FOR INSERT TO authenticated
  WITH CHECK (
    bucket_id = 'immagini'
    AND (storage.foldername(name))[1] = 'gestori'
    AND (storage.foldername(name))[2] = auth.uid()::text
    AND EXISTS (
      SELECT 1 FROM public.gestioni_attivita g
      WHERE g.user_id = auth.uid() AND g.stato = 'approvata'
    )
  );


-- ============================================================
-- 2. RICHIESTE DI GESTIONE
-- ============================================================

CREATE TABLE IF NOT EXISTS public.gestioni_attivita (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  entity_type TEXT NOT NULL CHECK (entity_type IN ('ristoranti', 'bar', 'hotel', 'luoghi')),
  entity_id   UUID NOT NULL,
  entity_nome TEXT,
  user_id     UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  nome        TEXT NOT NULL,
  telefono    TEXT NOT NULL,
  email       TEXT NOT NULL,
  messaggio   TEXT NOT NULL,
  stato       TEXT NOT NULL DEFAULT 'in_attesa'
              CHECK (stato IN ('in_attesa', 'approvata', 'rifiutata', 'revocata')),
  motivo      TEXT,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
  deciso_at   TIMESTAMPTZ
);

-- Un solo titolare approvato per attività e una sola richiesta in
-- attesa per persona e attività.
CREATE UNIQUE INDEX IF NOT EXISTS gestioni_un_titolare
  ON public.gestioni_attivita (entity_type, entity_id) WHERE stato = 'approvata';
CREATE UNIQUE INDEX IF NOT EXISTS gestioni_una_in_attesa
  ON public.gestioni_attivita (entity_type, entity_id, user_id) WHERE stato = 'in_attesa';
CREATE INDEX IF NOT EXISTS gestioni_per_utente ON public.gestioni_attivita (user_id);

ALTER TABLE public.gestioni_attivita ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "gestioni_read" ON public.gestioni_attivita;
CREATE POLICY "gestioni_read" ON public.gestioni_attivita
  FOR SELECT TO authenticated
  USING (user_id = auth.uid() OR public.is_admin());
GRANT SELECT ON public.gestioni_attivita TO authenticated;


-- ============================================================
-- 3. MODIFICHE PROPOSTE DAI TITOLARI
-- ============================================================

CREATE TABLE IF NOT EXISTS public.modifiche_attivita (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  entity_type TEXT NOT NULL CHECK (entity_type IN ('ristoranti', 'bar', 'hotel', 'luoghi')),
  entity_id   UUID NOT NULL,
  entity_nome TEXT,
  user_id     UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  dati        JSONB NOT NULL,          -- i campi nuovi
  precedenti  JSONB,                   -- gli stessi campi prima della modifica
  stato       TEXT NOT NULL DEFAULT 'in_revisione'
              CHECK (stato IN ('in_revisione', 'approvata', 'rifiutata', 'pubblicata_auto')),
  motivo      TEXT,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
  deciso_at   TIMESTAMPTZ
);

-- Una sola modifica in revisione per attività: una nuova sostituisce la
-- precedente ancora da controllare.
CREATE UNIQUE INDEX IF NOT EXISTS modifiche_una_in_revisione
  ON public.modifiche_attivita (entity_type, entity_id) WHERE stato = 'in_revisione';
CREATE INDEX IF NOT EXISTS modifiche_per_utente ON public.modifiche_attivita (user_id);

ALTER TABLE public.modifiche_attivita ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "modifiche_read" ON public.modifiche_attivita;
CREATE POLICY "modifiche_read" ON public.modifiche_attivita
  FOR SELECT TO authenticated
  USING (user_id = auth.uid() OR public.is_admin());
GRANT SELECT ON public.modifiche_attivita TO authenticated;


-- ============================================================
-- 4. PUBBLICAZIONE AUTOMATICA DOPO 2 GIORNI
-- Ogni ora il server pubblica le modifiche in revisione da più di 48
-- ore. Usa la stessa parola segreta dell'importazione degli eventi
-- (import_eventi_secret), quindi va eseguito DOPO
-- supabase_eventi_import_setup.sql.
-- ============================================================

CREATE EXTENSION IF NOT EXISTS pg_cron;
CREATE EXTENSION IF NOT EXISTS pg_net;

DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM cron.job WHERE jobname = 'pubblica-modifiche-attivita') THEN
    PERFORM cron.unschedule('pubblica-modifiche-attivita');
  END IF;
END $$;

SELECT cron.schedule(
  'pubblica-modifiche-attivita',
  '17 * * * *',
  $cron$
  SELECT net.http_post(
    url := 'https://kcoglivbakjyxszoruka.supabase.co/functions/v1/gestione-attivita',
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      -- chiave pubblica dell'app (la stessa di lib/main.dart)
      'Authorization', 'Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Imtjb2dsaXZiYWtqeXhzem9ydWthIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NzMwNDA0NTcsImV4cCI6MjA4ODYxNjQ1N30.ICFTE2V6Y62BjT2gagazjLvyW8RZIZUji_D575hC5sY',
      'x-import-secret', (
        SELECT decrypted_secret FROM vault.decrypted_secrets
        WHERE name = 'import_eventi_secret'
      )
    ),
    body := '{"azione": "pubblica_scadute"}'::jsonb,
    timeout_milliseconds := 60000
  );
  $cron$
);


-- ============================================================
-- 5. EMAIL DI BENVENUTO AI LOCALI (dicembre 2026)
-- Quando un admin inserisce un'attività con l'email del locale, la
-- funzione "gestione-attivita" manda un'email di benvenuto da
-- info@visitgubbio.eu. Qui resta traccia degli invii (una sola email
-- per attività e indirizzo). Le email non sono pubbliche: le leggono
-- solo gli admin.
-- ============================================================

CREATE TABLE IF NOT EXISTS public.benvenuti_attivita (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  entity_type TEXT NOT NULL CHECK (entity_type IN ('ristoranti', 'bar', 'hotel', 'luoghi')),
  entity_id   UUID NOT NULL,
  entity_nome TEXT,
  email       TEXT NOT NULL,
  titolare    TEXT,
  inviata_da  UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (entity_type, entity_id, email)
);

ALTER TABLE public.benvenuti_attivita ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "benvenuti_read" ON public.benvenuti_attivita;
CREATE POLICY "benvenuti_read" ON public.benvenuti_attivita
  FOR SELECT TO authenticated
  USING (public.is_admin());
GRANT SELECT ON public.benvenuti_attivita TO authenticated;

-- ============================================================
-- VISIT GUBBIO - STATISTICHE (pagina visitgubbio.eu/reports)
-- ============================================================
-- Esegui TUTTO nel "SQL Editor" di Supabase. Si può rilanciare.
--
-- Memoria dei numeri già letti da App Store e Google Play: i report
-- dei giorni passati non cambiano, così non li richiediamo ogni volta.
-- La legge e la scrive solo la funzione "gestione-attivita" (nessun
-- utente dell'app può vederla).
-- ============================================================

CREATE TABLE IF NOT EXISTS public.statistiche_cache (
  store         TEXT NOT NULL,
  chiave        TEXT NOT NULL,
  valore        JSONB NOT NULL,
  aggiornato_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (store, chiave)
);

ALTER TABLE public.statistiche_cache ENABLE ROW LEVEL SECURITY;
-- Nessuna policy: ci accede solo la funzione (service role).
REVOKE ALL ON public.statistiche_cache FROM anon, authenticated;

NOTIFY pgrst, 'reload schema';

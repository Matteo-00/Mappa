-- ============================================================
-- Visit Gubbio — "Questo locale ha già un titolare?"
--
-- Quando un locale è stato riscattato (richiesta approvata), il banner
-- "È il tuo locale? Gestisci questa attività" sparisce per tutti.
-- Questa funzione dice all'app solo SÌ/NO: non rivela chi è il titolare.
--
-- Si può eseguire più volte senza problemi.
-- ============================================================

CREATE OR REPLACE FUNCTION public.attivita_gestita(p_type TEXT, p_id UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.gestioni_attivita
    WHERE entity_type = p_type
      AND entity_id = p_id
      AND stato = 'approvata'
  );
$$;

REVOKE ALL ON FUNCTION public.attivita_gestita(TEXT, UUID) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.attivita_gestita(TEXT, UUID) TO anon, authenticated;

NOTIFY pgrst, 'reload schema';

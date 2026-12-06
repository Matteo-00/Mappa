-- ============================================================
-- VISIT GUBBIO - SICUREZZA DELLO SPAZIO FOTO (dicembre 2026)
-- ============================================================
-- Esegui TUTTO nel "SQL Editor" di Supabase. Si può rilanciare.
--
-- 1. Nello spazio foto possono caricare solo gli admin e i titolari
--    APPROVATI (nella loro cartella). Un utente normale non può
--    caricare niente, neanche chiamando il server a mano.
-- 2. Lo spazio "immagini" accetta solo immagini, fino a 15 MB.
-- ============================================================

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

UPDATE storage.buckets
SET file_size_limit = 15728640,          -- 15 MB
    allowed_mime_types = ARRAY['image/*']
WHERE id = 'immagini';

-- Controllo: chi può caricare nello spazio foto (devono uscire solo
-- immagini_admin_insert e immagini_gestori_insert).
SELECT policyname, cmd FROM pg_policies
WHERE schemaname = 'storage' AND tablename = 'objects' AND cmd = 'INSERT';

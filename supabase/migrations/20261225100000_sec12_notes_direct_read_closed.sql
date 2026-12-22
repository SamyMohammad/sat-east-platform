-- SEC-12: close the direct Storage read of the `notes` bucket for students (spec
-- 2026-12-22-stamped-notes-design.md, PR 2). Until now a student could download the clean PDF with
-- their own token; after this a student only gets a stamped copy through the `notes` Edge Function,
-- which reads the object with the service role. Teachers keep select: Storage needs it for the
-- teacher's remove and update (and the staff preview), whose policies are unchanged.
-- Built from the policy shape of 20261027100000_l3_notes.sql.
--
-- Not touched on purpose: private.notes_object_readable and its grants (the topic_assets policy and
-- notes_file_grant / notes_access still use it). The other policies on storage.objects are bucket
-- specific ('payment-proofs', 'notes' insert/update/delete: teacher only), so none of them lets a
-- student read the notes bucket.
--
-- Rollback, in a new migration (this restores student direct read, so it also undoes the fix):
--   drop policy "notes: teacher reads" on storage.objects;
--   create policy "notes: read accessible object" on storage.objects
--     for select to authenticated
--     using (bucket_id = 'notes' and private.notes_object_readable(name));

drop policy "notes: read accessible object" on storage.objects;
create policy "notes: teacher reads" on storage.objects
  for select to authenticated
  using (bucket_id = 'notes' and public.is_teacher());

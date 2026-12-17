-- Harden storage bucket limits and broadcast-media policies.
--
-- 1. Student documents: enforce the 5 MB app limit server-side and restrict
--    accepted MIME types (common documents/images plus generic binary).
-- 2. Broadcast media: only coordinators/super coordinators may upload, under
--    their own broadcast-images/{uid}/ folder. Deletion is restricted to
--    coordinators/super coordinators (own folder, or super coordinator).
-- 3. Coordinator document viewing uses both coordinator roles.

update storage.buckets
set file_size_limit = 5242880,
    allowed_mime_types = array[
      'application/pdf',
      'application/msword',
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      'application/vnd.ms-excel',
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      'application/vnd.ms-powerpoint',
      'application/vnd.openxmlformats-officedocument.presentationml.presentation',
      'image/jpeg',
      'image/png',
      'image/gif',
      'image/webp',
      'image/heic',
      'image/heif',
      'text/plain',
      'application/zip',
      'application/octet-stream'
    ]
where id = 'student-documents';

drop policy if exists "Coordinators can upload images" on storage.objects;
create policy "Coordinators can upload images"
  on storage.objects
  for insert
  to authenticated
  with check (
    bucket_id = 'broadcast-media'
    and (storage.foldername(name))[1] = 'broadcast-images'
    and (storage.foldername(name))[2] = auth.uid()::text
    and exists (
      select 1 from public.users u
      where u.id = auth.uid()
        and u.role in ('coordinator', 'super_coordinator')
    )
  );

drop policy if exists "Users can delete own uploads" on storage.objects;
create policy "Users can delete own uploads"
  on storage.objects
  for delete
  to authenticated
  using (
    bucket_id = 'broadcast-media'
    and (storage.foldername(name))[1] = 'broadcast-images'
    and exists (
      select 1 from public.users u
      where u.id = auth.uid()
        and (
          (u.role in ('coordinator', 'super_coordinator')
            and (storage.foldername(name))[2] = auth.uid()::text)
          or u.role = 'super_coordinator'
        )
    )
  );

drop policy if exists "Coordinators can view all documents" on storage.objects;
create policy "Coordinators can view all documents"
  on storage.objects
  for select
  to authenticated
  using (
    bucket_id = 'student-documents'
    and exists (
      select 1 from public.users u
      where u.id = auth.uid()
        and u.role in ('coordinator', 'super_coordinator')
    )
  );

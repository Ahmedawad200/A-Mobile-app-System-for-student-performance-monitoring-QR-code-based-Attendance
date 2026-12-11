-- ClassTrack storage/config hardening
-- 2026-04-09

-- Restrict app_config: read for authenticated users, write for service role.
drop policy if exists app_config_auth_read on app_config;
create policy app_config_auth_read
on app_config for select
to authenticated
using (true);

drop policy if exists app_config_service_write on app_config;
create policy app_config_service_write
on app_config for all
to service_role
using (true)
with check (true);

-- Ensure app-media bucket exists and is private.
insert into storage.buckets (id, name, public)
values ('app-media', 'app-media', false)
on conflict (id) do update set public = false;

-- Signed URL model: authenticated users may access own profile image objects.
drop policy if exists app_media_student_read_own on storage.objects;
create policy app_media_student_read_own
on storage.objects for select
to authenticated
using (
  bucket_id = 'app-media'
  and (
    split_part(name, '/', 1) = 'profile_images'
    and split_part(split_part(name, '/', 2), '_', 1) = auth.uid()::text
  )
);

drop policy if exists app_media_student_insert_own on storage.objects;
create policy app_media_student_insert_own
on storage.objects for insert
to authenticated
with check (
  bucket_id = 'app-media'
  and split_part(name, '/', 1) = 'profile_images'
  and split_part(split_part(name, '/', 2), '_', 1) = auth.uid()::text
);

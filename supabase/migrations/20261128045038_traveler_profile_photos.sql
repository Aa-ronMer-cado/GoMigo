insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('traveler-photos', 'traveler-photos', false, 8388608,
  array['image/jpeg', 'image/png', 'image/webp']);

create policy traveler_photo_owner on storage.objects
for all to authenticated
using (
  bucket_id = 'traveler-photos'
  and name = (select auth.uid()::text || '/avatar')
  and (select exists (
    select from public.profiles
    where id = (select auth.uid()) and role = 'traveler'
  ))
)
with check (
  bucket_id = 'traveler-photos'
  and name = (select auth.uid()::text || '/avatar')
  and (select exists (
    select from public.profiles
    where id = (select auth.uid()) and role = 'traveler'
  ))
);

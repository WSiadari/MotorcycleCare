-- migration v2 → v3: profile photo (run once in the SQL Editor; running it again changes nothing)
-- Adds the owner's profile photo: the user_accounts.avatar_path column, the set_my_avatar RPC and the private
-- "avatars" storage bucket with its policies. The app uploads the file itself, then calls set_my_avatar.

-- 1. the column: object path in the "avatars" bucket, or null
alter table public.user_accounts add column if not exists avatar_path text;

-- 2. the RPC: sets (or clears) the signed-in user's photo path; only a path in the user's own folder is accepted
create or replace function public.set_my_avatar(p_path text)
returns void language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
begin
  if p_path is not null and p_path not like v_uid::text || '/%' then
    raise exception 'Invalid photo path.' using errcode = 'check_violation';
  end if;
  update public.user_accounts set avatar_path = p_path where user_id = v_uid;
end;
$$;

revoke execute on function public.set_my_avatar(text) from public, anon;
grant execute on function public.set_my_avatar(text) to authenticated;

-- 3. the bucket: private, 5 MB, the same photo types as a receipt
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('avatars', 'avatars', false, 5242880, array['image/jpeg', 'image/png', 'image/webp', 'image/heic'])
on conflict (id) do update
  set public = false, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;

-- 4. the storage policies: the user writes and removes only their own files ("<user_id>/avatar-<time>.<ext>");
-- reading is allowed in the own folder, or for a user the caller can see in public.user_accounts (its RLS decides)
drop policy if exists "avatars: upload own" on storage.objects;
create policy "avatars: upload own" on storage.objects for insert to authenticated
  with check (bucket_id = 'avatars' and (storage.foldername(name))[1] = (select auth.uid())::text);
drop policy if exists "avatars: update own" on storage.objects;
create policy "avatars: update own" on storage.objects for update to authenticated
  using (bucket_id = 'avatars' and (storage.foldername(name))[1] = (select auth.uid())::text)
  with check (bucket_id = 'avatars' and (storage.foldername(name))[1] = (select auth.uid())::text);
drop policy if exists "avatars: delete own" on storage.objects;
create policy "avatars: delete own" on storage.objects for delete to authenticated
  using (bucket_id = 'avatars' and (storage.foldername(name))[1] = (select auth.uid())::text);
drop policy if exists "avatars: read" on storage.objects;
create policy "avatars: read" on storage.objects for select to authenticated
  using (bucket_id = 'avatars'
         and ((storage.foldername(name))[1] = (select auth.uid())::text
              or exists (select 1 from public.user_accounts u
                         where u.user_id::text = (storage.foldername(name))[1])));

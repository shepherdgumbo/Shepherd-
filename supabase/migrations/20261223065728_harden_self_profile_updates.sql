-- Protect profile review metadata from self-service edits.
-- Ordinary users may edit only their display name and updated_at.
-- Administrators retain the existing ability to manage profiles.
create or replace function private.enforce_profile_privileges()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  actor_role text;
begin
  if auth.uid() = old.id then
    select p.role
      into actor_role
      from public.profiles p
      where p.id = (select auth.uid());

    if actor_role is distinct from 'admin'
      and (
        new.id is distinct from old.id
        or new.email is distinct from old.email
        or new.role is distinct from old.role
        or new.seller_status is distinct from old.seller_status
        or new.seller_reviewed_at is distinct from old.seller_reviewed_at
        or new.seller_reviewed_by is distinct from old.seller_reviewed_by
        or new.created_at is distinct from old.created_at
        or new.legacy_id is distinct from old.legacy_id
      ) then
      raise exception 'Users may only update their own profile name';
    end if;
  end if;

  return new;
end;
$$;

revoke all on function private.enforce_profile_privileges()
from public, anon, authenticated;

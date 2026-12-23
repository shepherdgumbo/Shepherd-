create or replace function private.is_admin()
returns boolean language sql stable security definer
set search_path = ''
as $$
  select exists (select 1 from public.profiles p where p.id = (select auth.uid()) and p.role = 'admin');
$$;

create or replace function private.is_approved_seller()
returns boolean language sql stable security definer
set search_path = ''
as $$
  select exists (select 1 from public.profiles p where p.id = (select auth.uid()) and p.role = 'seller' and p.seller_status = 'approved');
$$;

create or replace function private.current_profile_role()
returns text language sql stable security definer
set search_path = ''
as $$
  select p.role from public.profiles p where p.id = (select auth.uid());
$$;

grant usage on schema private to authenticated;
grant execute on function private.is_admin() to authenticated;
grant execute on function private.is_approved_seller() to authenticated;
grant execute on function private.current_profile_role() to authenticated;
revoke all on function private.is_admin() from public, anon;
revoke all on function private.is_approved_seller() from public, anon;
revoke all on function private.current_profile_role() from public, anon;

drop policy if exists "profiles_select_self_or_admin" on public.profiles;
drop policy if exists "profiles_insert_self_customer_or_pending_seller" on public.profiles;
drop policy if exists "profiles_update_self_name" on public.profiles;
drop policy if exists "profiles_admin_update" on public.profiles;

create policy "profiles_select_self_or_admin" on public.profiles
for select to authenticated using (id = (select auth.uid()) or (select private.is_admin()));

create policy "profiles_insert_self_customer_or_pending_seller" on public.profiles
for insert to authenticated
with check (
  id = (select auth.uid())
  and role in ('customer','seller')
  and ((role = 'customer' and seller_status is null)
    or (role = 'seller' and seller_status = 'pending'))
);

create policy "profiles_update_self_name" on public.profiles
for update to authenticated
using (id = (select auth.uid()))
with check (
  id = (select auth.uid())
  and role = (select private.current_profile_role())
  and seller_status is not distinct from (
    select p.seller_status from public.profiles p where p.id = (select auth.uid())
  )
);

create policy "profiles_admin_update" on public.profiles
for update to authenticated
using ((select private.is_admin()))
with check ((select private.is_admin()));

drop policy if exists "products_public_approved_read" on public.products;
drop policy if exists "products_insert_approved_seller_pending" on public.products;
drop policy if exists "products_seller_update_own" on public.products;
drop policy if exists "products_admin_update" on public.products;
drop policy if exists "products_seller_delete_unapproved" on public.products;
drop policy if exists "products_admin_delete" on public.products;

create policy "products_public_approved_read" on public.products
for select to anon, authenticated
using (status = 'approved' or seller_id = (select auth.uid()) or (select private.is_admin()));

create policy "products_insert_approved_seller_pending" on public.products
for insert to authenticated
with check (seller_id = (select auth.uid()) and status = 'pending' and (select private.is_approved_seller()));

create policy "products_seller_update_own" on public.products
for update to authenticated
using (seller_id = (select auth.uid()) and (select private.is_approved_seller()))
with check (seller_id = (select auth.uid()));

create policy "products_admin_update" on public.products
for update to authenticated using ((select private.is_admin()))
with check ((select private.is_admin()));

create policy "products_seller_delete_unapproved" on public.products
for delete to authenticated using (seller_id = (select auth.uid()) and status <> 'approved');

create policy "products_admin_delete" on public.products
for delete to authenticated using ((select private.is_admin()));

create or replace function private.enforce_product_review_fields()
returns trigger language plpgsql
set search_path = ''
as $$
declare actor_role text;
begin
  select p.role into actor_role from public.profiles p where p.id = auth.uid();
  if actor_role is distinct from 'admin' then
    if new.status is distinct from old.status
      or new.reviewed_at is distinct from old.reviewed_at
      or new.reviewed_by is distinct from old.reviewed_by
      or new.seller_id is distinct from old.seller_id then
      raise exception 'Only administrators may change product review fields or ownership';
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists enforce_product_review_fields on public.products;
create trigger enforce_product_review_fields before update on public.products
for each row execute function private.enforce_product_review_fields();

drop policy if exists "orders_participant_or_admin_read" on public.orders;
drop policy if exists "orders_buyer_insert_verified_listing" on public.orders;
drop policy if exists "orders_buyer_cancel_pending" on public.orders;
drop policy if exists "orders_seller_manage_own" on public.orders;
drop policy if exists "orders_admin_update" on public.orders;

create policy "orders_participant_or_admin_read" on public.orders
for select to authenticated
using (buyer_id = (select auth.uid()) or seller_id = (select auth.uid()) or (select private.is_admin()));

create policy "orders_buyer_insert_verified_listing" on public.orders
for insert to authenticated
with check (
  buyer_id = (select auth.uid())
  and buyer_consent = true
  and payment_status = 'unpaid'
  and status = 'pending'
  and exists (
    select 1 from public.products pr
    join public.profiles sp on sp.id = pr.seller_id
    where pr.id = product_id and pr.status = 'approved'
      and pr.seller_id = seller_id and sp.role = 'seller'
      and sp.seller_status = 'approved' and pr.price = unit_price
      and pr.currency = currency and pr.title = product_title
  )
);

create policy "orders_buyer_cancel_pending" on public.orders
for update to authenticated
using (buyer_id = (select auth.uid()) and status = 'pending')
with check (buyer_id = (select auth.uid()) and status = 'cancelled');

create policy "orders_seller_manage_own" on public.orders
for update to authenticated
using (seller_id = (select auth.uid()) and status in ('pending','accepted'))
with check (seller_id = (select auth.uid()) and status in ('accepted','rejected','completed') and payment_status = 'unpaid');

create policy "orders_admin_update" on public.orders
for update to authenticated using ((select private.is_admin()))
with check ((select private.is_admin()));

create or replace function private.enforce_order_status_transition()
returns trigger language plpgsql
set search_path = ''
as $$
declare actor_role text;
begin
  if new.status is not distinct from old.status then return new; end if;
  select p.role into actor_role from public.profiles p where p.id = auth.uid();
  if actor_role = 'admin' then return new;
  elsif old.buyer_id = auth.uid() and old.status = 'pending' and new.status = 'cancelled' then return new;
  elsif old.seller_id = auth.uid()
    and ((old.status = 'pending' and new.status in ('accepted','rejected'))
      or (old.status = 'accepted' and new.status = 'completed')) then return new;
  end if;
  raise exception 'Invalid order status transition';
end;
$$;

create or replace function private.enforce_profile_privileges()
returns trigger language plpgsql
set search_path = ''
as $$
begin
  if auth.uid() = old.id and (new.role is distinct from old.role or new.seller_status is distinct from old.seller_status) then
    raise exception 'Users cannot change their own role or seller approval status';
  end if;
  return new;
end;
$$;

drop trigger if exists enforce_profile_privileges on public.profiles;
create trigger enforce_profile_privileges before update on public.profiles
for each row execute function private.enforce_profile_privileges();

revoke all on function private.enforce_product_review_fields() from public, anon, authenticated;
revoke all on function private.enforce_profile_privileges() from public, anon, authenticated;
revoke all on function private.enforce_order_status_transition() from public, anon, authenticated;

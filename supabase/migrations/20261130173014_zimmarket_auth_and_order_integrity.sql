create or replace function private.current_seller_status()
returns text language sql stable security definer
set search_path = ''
as $$
  select p.seller_status from public.profiles p where p.id = (select auth.uid());
$$;
grant execute on function private.current_seller_status() to authenticated;
revoke all on function private.current_seller_status() from public, anon;

drop policy if exists "profiles_update_self_name" on public.profiles;
create policy "profiles_update_self_name" on public.profiles
for update to authenticated
using (id = (select auth.uid()))
with check (
  id = (select auth.uid())
  and role = (select private.current_profile_role())
  and seller_status is not distinct from (select private.current_seller_status())
);

create or replace function private.can_place_order(
  p_product_id uuid,
  p_seller_id uuid,
  p_unit_price numeric,
  p_currency text,
  p_product_title text
)
returns boolean language sql stable security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.products pr
    join public.profiles sp on sp.id = pr.seller_id
    where pr.id = p_product_id
      and pr.status = 'approved'
      and pr.seller_id = p_seller_id
      and sp.role = 'seller'
      and sp.seller_status = 'approved'
      and pr.price = p_unit_price
      and pr.currency = p_currency
      and pr.title = p_product_title
  );
$$;
grant execute on function private.can_place_order(uuid,uuid,numeric,text,text) to authenticated;
revoke all on function private.can_place_order(uuid,uuid,numeric,text,text) from public, anon;

drop policy if exists "orders_buyer_insert_verified_listing" on public.orders;
create policy "orders_buyer_insert_verified_listing" on public.orders
for insert to authenticated
with check (
  buyer_id = (select auth.uid())
  and buyer_consent = true
  and payment_status = 'unpaid'
  and status = 'pending'
  and (select private.can_place_order(product_id,seller_id,unit_price,currency,product_title))
);

create or replace function private.handle_new_auth_user()
returns trigger language plpgsql security definer
set search_path = ''
as $$
declare requested_role text;
begin
  requested_role := case when new.raw_user_meta_data->>'role' = 'seller' then 'seller' else 'customer' end;
  insert into public.profiles (id,name,email,role,seller_status)
  values (
    new.id,
    coalesce(nullif(trim(new.raw_user_meta_data->>'name'),''), split_part(new.email,'@',1)),
    coalesce(new.email,''),
    requested_role,
    case when requested_role = 'seller' then 'pending' else null end
  )
  on conflict (id) do nothing;
  return new;
end;
$$;
revoke all on function private.handle_new_auth_user() from public, anon, authenticated;
drop trigger if exists on_auth_user_created_zimmarket on auth.users;
create trigger on_auth_user_created_zimmarket
after insert on auth.users
for each row execute function private.handle_new_auth_user();

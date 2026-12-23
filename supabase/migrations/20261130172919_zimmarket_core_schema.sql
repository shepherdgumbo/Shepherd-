create schema if not exists private;
revoke all on schema private from public, anon, authenticated;

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  name text not null check (char_length(name) between 1 and 100),
  email text not null,
  role text not null default 'customer' check (role in ('customer','seller','admin')),
  seller_status text check (seller_status in ('pending','approved','rejected')),
  seller_reviewed_at timestamptz,
  seller_reviewed_by uuid references public.profiles(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  legacy_id text unique,
  constraint profiles_seller_status_consistency check (
    (role = 'seller' and seller_status is not null)
    or (role <> 'seller' and seller_status is null)
  )
);

create table public.products (
  id uuid primary key default gen_random_uuid(),
  title text not null check (char_length(title) between 1 and 160),
  description text not null check (char_length(description) between 1 and 5000),
  price numeric(14,2) not null check (price >= 0),
  currency text not null check (currency in ('USD','ZWL')),
  category text not null check (char_length(category) between 1 and 60),
  seller_name text not null,
  seller_whatsapp text not null,
  city text not null default 'Zimbabwe',
  image_url text,
  seller_id uuid not null references public.profiles(id),
  status text not null default 'pending' check (status in ('pending','approved','rejected')),
  reviewed_at timestamptz,
  reviewed_by uuid references public.profiles(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  legacy_id text unique
);

create table public.orders (
  id uuid primary key default gen_random_uuid(),
  buyer_id uuid not null references public.profiles(id),
  buyer_email text not null,
  buyer_name text not null check (char_length(buyer_name) between 1 and 100),
  buyer_phone text not null check (char_length(buyer_phone) between 1 and 25),
  delivery_area text not null check (char_length(delivery_area) between 1 and 100),
  delivery_note text not null default '' check (char_length(delivery_note) <= 400),
  buyer_consent boolean not null check (buyer_consent = true),
  seller_id uuid not null references public.profiles(id),
  seller_name text not null,
  seller_city text not null,
  product_id uuid not null references public.products(id),
  product_title text not null,
  product_image_url text not null default '',
  quantity integer not null check (quantity between 1 and 99),
  unit_price numeric(14,2) not null check (unit_price >= 0),
  total numeric(14,2) not null check (total = unit_price * quantity),
  currency text not null check (currency in ('USD','ZWL')),
  payment_preference text not null,
  payment_status text not null default 'unpaid' check (payment_status = 'unpaid'),
  status text not null default 'pending' check (status in ('pending','accepted','rejected','completed','cancelled')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  legacy_id text unique
);

create index products_public_status_created_idx on public.products(status, created_at desc);
create index products_seller_created_idx on public.products(seller_id, created_at desc);
create index orders_buyer_created_idx on public.orders(buyer_id, created_at desc);
create index orders_seller_created_idx on public.orders(seller_id, created_at desc);

alter table public.profiles enable row level security;
alter table public.products enable row level security;
alter table public.orders enable row level security;

create policy "profiles_select_self_or_admin" on public.profiles
for select to authenticated
using (id = (select auth.uid()) or exists (
  select 1 from public.profiles p where p.id = (select auth.uid()) and p.role = 'admin'
));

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
  and role = (select p.role from public.profiles p where p.id = (select auth.uid()))
  and seller_status is not distinct from (
    select p.seller_status from public.profiles p where p.id = (select auth.uid())
  )
);

create policy "profiles_admin_update" on public.profiles
for update to authenticated
using (exists (select 1 from public.profiles p where p.id = (select auth.uid()) and p.role = 'admin'))
with check (exists (select 1 from public.profiles p where p.id = (select auth.uid()) and p.role = 'admin'));

create policy "products_public_approved_read" on public.products
for select to anon, authenticated
using (
  status = 'approved'
  or seller_id = (select auth.uid())
  or exists (select 1 from public.profiles p where p.id = (select auth.uid()) and p.role = 'admin')
);

create policy "products_insert_approved_seller_pending" on public.products
for insert to authenticated
with check (
  seller_id = (select auth.uid())
  and status = 'pending'
  and exists (select 1 from public.profiles p
    where p.id = (select auth.uid()) and p.role = 'seller' and p.seller_status = 'approved')
);

create policy "products_seller_update_own" on public.products
for update to authenticated
using (
  seller_id = (select auth.uid())
  and exists (select 1 from public.profiles p
    where p.id = (select auth.uid()) and p.role = 'seller' and p.seller_status = 'approved')
)
with check (
  seller_id = (select auth.uid())
  and status = (select old.status from public.products old where old.id = products.id)
  and reviewed_at is not distinct from (select old.reviewed_at from public.products old where old.id = products.id)
  and reviewed_by is not distinct from (select old.reviewed_by from public.products old where old.id = products.id)
);

create policy "products_admin_update" on public.products
for update to authenticated
using (exists (select 1 from public.profiles p where p.id = (select auth.uid()) and p.role = 'admin'))
with check (exists (select 1 from public.profiles p where p.id = (select auth.uid()) and p.role = 'admin'));

create policy "products_seller_delete_unapproved" on public.products
for delete to authenticated
using (seller_id = (select auth.uid()) and status <> 'approved');

create policy "products_admin_delete" on public.products
for delete to authenticated
using (exists (select 1 from public.profiles p where p.id = (select auth.uid()) and p.role = 'admin'));

create policy "orders_participant_or_admin_read" on public.orders
for select to authenticated
using (
  buyer_id = (select auth.uid())
  or seller_id = (select auth.uid())
  or exists (select 1 from public.profiles p where p.id = (select auth.uid()) and p.role = 'admin')
);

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
    where pr.id = product_id
      and pr.status = 'approved'
      and pr.seller_id = seller_id
      and sp.role = 'seller'
      and sp.seller_status = 'approved'
      and pr.price = unit_price
      and pr.currency = currency
      and pr.title = product_title
  )
);

create policy "orders_buyer_cancel_pending" on public.orders
for update to authenticated
using (buyer_id = (select auth.uid()) and status = 'pending')
with check (buyer_id = (select auth.uid()) and status = 'cancelled');

create policy "orders_seller_manage_own" on public.orders
for update to authenticated
using (seller_id = (select auth.uid()) and status in ('pending','accepted'))
with check (
  seller_id = (select auth.uid())
  and status in ('accepted','rejected','completed')
  and payment_status = 'unpaid'
);

create policy "orders_admin_update" on public.orders
for update to authenticated
using (exists (select 1 from public.profiles p where p.id = (select auth.uid()) and p.role = 'admin'))
with check (exists (select 1 from public.profiles p where p.id = (select auth.uid()) and p.role = 'admin'));

create or replace function private.enforce_order_status_transition()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  actor_role text;
begin
  if new.status is not distinct from old.status then
    return new;
  end if;

  select p.role into actor_role
  from public.profiles p
  where p.id = auth.uid();

  if actor_role = 'admin' then
    return new;
  elsif old.buyer_id = auth.uid() and old.status = 'pending' and new.status = 'cancelled' then
    return new;
  elsif old.seller_id = auth.uid()
    and ((old.status = 'pending' and new.status in ('accepted','rejected'))
      or (old.status = 'accepted' and new.status = 'completed')) then
    return new;
  end if;

  raise exception 'Invalid order status transition';
end;
$$;

create trigger enforce_order_status_transition
before update of status on public.orders
for each row execute function private.enforce_order_status_transition();

grant select on public.products to anon, authenticated;
grant select, insert, update, delete on public.profiles to authenticated;
grant select, insert, update, delete on public.products to authenticated;
grant select, insert, update on public.orders to authenticated;
grant usage on schema public to anon, authenticated;
grant usage on schema private to authenticated;
revoke all on function private.enforce_order_status_transition() from public, anon, authenticated;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('product-images','product-images',true,5242880,array['image/jpeg','image/png','image/webp'])
on conflict (id) do nothing;

create policy "product_images_public_read" on storage.objects
for select to anon, authenticated
using (bucket_id = 'product-images');

create policy "product_images_approved_seller_upload" on storage.objects
for insert to authenticated
with check (
  bucket_id = 'product-images'
  and (storage.foldername(name))[1] = (select auth.uid())::text
  and exists (select 1 from public.profiles p
    where p.id = (select auth.uid()) and p.role = 'seller' and p.seller_status = 'approved')
);

create policy "product_images_owner_update" on storage.objects
for update to authenticated
using (bucket_id = 'product-images' and (storage.foldername(name))[1] = (select auth.uid())::text)
with check (bucket_id = 'product-images' and (storage.foldername(name))[1] = (select auth.uid())::text);

create policy "product_images_owner_delete" on storage.objects
for delete to authenticated
using (bucket_id = 'product-images' and (storage.foldername(name))[1] = (select auth.uid())::text);

-- Keeps submitted order identity, contact, item and price fields immutable.
-- Payment status remains unpaid because ZimMarket does not process payments.
-- The constraint guard makes this safe to apply on an existing database where
-- the schema change was deployed before its migration-history row was recorded.
do $$
begin
  if not exists (
    select 1
    from pg_constraint
    where conname = 'orders_payment_preference_allowed'
      and conrelid = 'public.orders'::regclass
  ) then
    alter table public.orders
      add constraint orders_payment_preference_allowed
      check (payment_preference in (
        'Cash on delivery',
        'EcoCash',
        'OneMoney',
        'Bank transfer',
        'Discuss with seller'
      ));
  end if;
end;
$$;

create or replace function private.enforce_order_immutability()
returns trigger
language plpgsql
set search_path = ''
as $$
declare actor_role text;
begin
  select p.role into actor_role
  from public.profiles p
  where p.id = auth.uid();

  if actor_role = 'admin' then
    if new.payment_status is distinct from 'unpaid' then
      raise exception 'ZimMarket does not process payments';
    end if;
    return new;
  end if;

  if new.buyer_id is distinct from old.buyer_id
    or new.buyer_email is distinct from old.buyer_email
    or new.buyer_name is distinct from old.buyer_name
    or new.buyer_phone is distinct from old.buyer_phone
    or new.delivery_area is distinct from old.delivery_area
    or new.delivery_note is distinct from old.delivery_note
    or new.buyer_consent is distinct from old.buyer_consent
    or new.seller_id is distinct from old.seller_id
    or new.seller_name is distinct from old.seller_name
    or new.seller_city is distinct from old.seller_city
    or new.product_id is distinct from old.product_id
    or new.product_title is distinct from old.product_title
    or new.product_image_url is distinct from old.product_image_url
    or new.quantity is distinct from old.quantity
    or new.unit_price is distinct from old.unit_price
    or new.total is distinct from old.total
    or new.currency is distinct from old.currency
    or new.payment_preference is distinct from old.payment_preference
    or new.payment_status is distinct from 'unpaid'
    or new.legacy_id is distinct from old.legacy_id
    or new.created_at is distinct from old.created_at then
    raise exception 'Order details are immutable after submission';
  end if;

  return new;
end;
$$;

drop trigger if exists enforce_order_immutability on public.orders;
create trigger enforce_order_immutability
before update on public.orders
for each row execute function private.enforce_order_immutability();

revoke all on function private.enforce_order_immutability()
from public, anon, authenticated;

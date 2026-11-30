# ZimMarket Supabase migration (staged)

Supabase project: `roncorqgbnhbzotjprne` (ZimMarket, under ZimBusinessConnect).

## Current hosted database state

The hosted project has the initial `public.profiles`, `public.products`, and
`public.orders` tables. Row Level Security is enabled on all three. The
`product-images` Storage bucket is configured. Auth-user profile creation,
seller/listing review controls, order participant access, and order status
transitions are configured in the hosted database.

The current hosted database was initialized through the connected Supabase
management tools. The full initial baseline has not yet been consolidated into
a checked-in, replayable migration. Do not reset or recreate this project.
Before using a fresh database, first reconstruct and review the complete
baseline migration from the hosted schema.

## Checked-in migration

`migrations/20261130173200_order_integrity.sql` records the additional
order-integrity constraint and trigger that are already applied to the hosted
project. Do not reapply it to the same database without checking its migration
state first.

## Client configuration

The staged Expo client will use:

- `EXPO_PUBLIC_SUPABASE_URL`
- `EXPO_PUBLIC_SUPABASE_PUBLISHABLE_KEY`

Only the publishable key belongs in the mobile/web client. Never use a
`service_role` or secret key in any `EXPO_PUBLIC_*` variable.

## Migration rules

1. Keep Firebase configured as the current production backend until the
   Supabase client, auth, listings, seller/admin review, cart, and orders all
   pass web and Android tests.
2. Export and reconcile Firebase users, profiles, products, orders, and image
   references before switching. Preserve legacy IDs to make reconciliation
   possible. Never copy Firebase passwords or password hashes.
3. Do not auto-promote users to admin. Establish the first admin through a
   controlled, verified operator action after account identity is confirmed.
4. Preserve USD and ZWL as separate currencies; do not convert between them.
5. Seller listings remain pending until an administrator approves them.
6. Keep payment status unpaid; the app records payment preference only.
7. Do not retire Firebase until the Supabase release is verified and rollback
   is documented.

## Generated types

`../src/types/supabase.ts` was generated from the hosted schema on
2026-11-30. Regenerate it after any schema change.

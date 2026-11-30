# ZimMarket Supabase migration (staged)

Supabase project: `roncorqgbnhbzotjprne` (ZimMarket, under ZimBusinessConnect).

## Current hosted database state

The hosted project has the initial `public.profiles`, `public.products`, and
`public.orders` tables. Row Level Security is enabled on all three. The
`product-images` Storage bucket is configured. Auth-user profile creation,
seller/listing review controls, order participant access, and order status
transitions are configured in the hosted database.

The hosted migration history currently reports these four applied versions:

- `20261130172919_zimmarket_core_schema`
- `20261130172953_zimmarket_rls_policy_hardening`
- `20261130173014_zimmarket_auth_and_order_integrity`
- `20261130173048_zimmarket_foreign_key_indexes`

The complete SQL source for those four baseline migrations has not yet been
consolidated into this repository. Do not reset or recreate this project and
do not attempt to replay the baseline against the live project. Reconstruct,
review, and check in the complete baseline before treating this repository as
a reproducible fresh-project setup.

The hosted database also has the order-integrity constraint and trigger
recorded in `migrations/20261130173200_order_integrity.sql`. The Supabase
migration-history listing did not show a matching `20261130173200` entry at
the last check. The SQL is already present on the hosted database, so do not
reapply it blindly; reconcile the migration history and checked-in SQL before
running automated migration deployment.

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

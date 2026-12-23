# ZimMarket Supabase migration (staged)

Supabase project: `roncorqgbnhbzotjprne` (ZimMarket, under ZimBusinessConnect).

## Verified hosted database state

The project was restored on 2026-12-23 and verified as `ACTIVE_HEALTHY`.
The hosted schema has `public.profiles`, `public.products`, and
`public.orders`; Row Level Security is enabled on all three. The
`product-images` Storage bucket is configured with public read access and
restricted seller uploads.

The hosted database currently contains zero Auth users, profiles, products,
and orders. It is an empty destination, not a copy of the live Firebase
marketplace. Do not switch production traffic or retire Firebase until the
existing Firebase accounts, profiles, listings, orders, and image references
have been exported and reconciled.

## Migration source and history

The SQL source for the four original baseline migrations has been recovered
from the hosted migration ledger and checked into this directory:

- `20261130172919_zimmarket_core_schema.sql`
- `20261130172953_zimmarket_rls_policy_hardening.sql`
- `20261130173014_zimmarket_auth_and_order_integrity.sql`
- `20261130173048_zimmarket_foreign_key_indexes.sql`

The hosted migration ledger reports those four versions plus
`20261223065728_harden_self_profile_updates`.

The order integrity constraint, function, and trigger from
`20261130173200_order_integrity.sql` were already present on the hosted
database but that version was missing from the migration ledger during the
2026-12-23 audit. The checked-in migration is now guarded so applying it to
the existing schema does not try to add a duplicate constraint. Reconcile the
migration ledger with the checked-in file before normal automated deployment.

## Security and business rules

- Public product reads are limited to approved listings.
- Sellers must be approved before submitting listings or uploading images.
- Seller listing review fields and ownership are protected by database triggers.
- Buyers and sellers are restricted to their own order records and permitted
  status transitions.
- Order details are immutable after submission, except permitted status
  transitions. Payment status remains `unpaid`.
- Ordinary users may update only their own profile name and `updated_at`;
  role, email, seller review metadata, legacy identity and creation fields are
  protected by a database trigger. Administrators retain profile-management
  access.
- USD and ZWL remain separate currencies. No conversion is performed.
- Payment preferences are recorded only. ZimMarket does not process or verify
  EcoCash, OneMoney, bank transfers, or cash payments.

The latest Supabase checks completed for security, performance and health.
The database linter still reports performance warnings for multiple
permissive policies and informational unused-index notices; no security
findings were returned in that check.

## Client configuration

The staged Expo client will use:

- `EXPO_PUBLIC_SUPABASE_URL`
- `EXPO_PUBLIC_SUPABASE_PUBLISHABLE_KEY`

Only the publishable key belongs in the mobile/web client. Never use a
`service_role` or secret key in any `EXPO_PUBLIC_*` variable.

## Cutover rules

1. Keep Firebase configured as the production backend until the Supabase
   client, authentication, listings, seller/admin review, cart, and orders all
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

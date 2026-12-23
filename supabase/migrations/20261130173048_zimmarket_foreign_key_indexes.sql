create index if not exists orders_product_id_idx on public.orders(product_id);
create index if not exists products_reviewed_by_idx on public.products(reviewed_by);
create index if not exists profiles_seller_reviewed_by_idx on public.profiles(seller_reviewed_by);

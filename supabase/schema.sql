-- Run this once in Supabase: SQL Editor > New query > paste > Run

create table products (
  id text primary key,
  name text not null,
  description text,
  price_inr integer not null check (price_inr > 0),
  stock integer not null default 0 check (stock >= 0),
  image text,
  active boolean not null default true,
  sort integer not null default 0
);
create table orders (
  id uuid primary key default gen_random_uuid(),
  razorpay_order_id text unique,
  razorpay_payment_id text,
  status text not null default 'pending',  -- pending | paid | expired | paid_review
  items jsonb not null,
  amount_inr integer not null,
  name text, phone text, address text,
  created_at timestamptz not null default now()
);
alter table products enable row level security;
alter table orders enable row level security;
create policy "public can read active products" on products for select using (active);
-- orders: no policies, so only the server (service role) can touch them.

-- Reserve stock + create the order atomically (all or nothing)
create function place_order(p_items jsonb, p_name text, p_phone text, p_address text)
returns table(o_id uuid, o_amount int) language plpgsql security definer set search_path = public as $$
declare it jsonb; v_price int; v_name text; v_total int := 0; v_snap jsonb := '[]'; v_id uuid;
begin
  for it in select * from jsonb_array_elements(p_items) loop
    update products set stock = stock - (it->>'qty')::int
      where id = it->>'id' and active and stock >= (it->>'qty')::int
      returning price_inr, name into v_price, v_name;
    if not found then
      raise exception 'out_of_stock:%', coalesce((select name from products where id = it->>'id'), it->>'id');
    end if;
    v_total := v_total + v_price * (it->>'qty')::int;
    v_snap := v_snap || jsonb_build_array(jsonb_build_object('id', it->>'id', 'name', v_name, 'qty', (it->>'qty')::int, 'price', v_price));
  end loop;
  insert into orders(items, amount_inr, name, phone, address)
    values (v_snap, v_total, p_name, p_phone, p_address) returning id into v_id;
  return query select v_id, v_total;
end $$;

-- Give stock back for an unpaid order
create function cancel_order(p_order_id uuid) returns void
language plpgsql security definer set search_path = public as $$
declare it jsonb; v_status text; v_items jsonb;
begin
  select status, items into v_status, v_items from orders where id = p_order_id for update;
  if v_status is distinct from 'pending' then return; end if;
  for it in select * from jsonb_array_elements(v_items) loop
    update products set stock = stock + (it->>'qty')::int where id = it->>'id';
  end loop;
  update orders set status = 'expired' where id = p_order_id;
end $$;

-- Called by the Razorpay webhook after a verified payment
create function mark_paid(p_rz_order text, p_payment text, p_amount int) returns void
language plpgsql security definer set search_path = public as $$
begin
  update orders set status = 'paid', razorpay_payment_id = p_payment
    where razorpay_order_id = p_rz_order and status = 'pending' and amount_inr = p_amount;
  -- paid after the reservation expired: flag for you to check stock manually
  update orders set status = 'paid_review', razorpay_payment_id = p_payment
    where razorpay_order_id = p_rz_order and status = 'expired';
end $$;

-- Release stock held by unpaid orders older than 30 minutes
create function expire_stale_orders() returns void
language plpgsql security definer set search_path = public as $$
declare r record;
begin
  for r in select id from orders where status = 'pending' and created_at < now() - interval '30 minutes' loop
    perform cancel_order(r.id);
  end loop;
end $$;

revoke execute on function place_order, cancel_order, mark_paid, expire_stale_orders from public, anon, authenticated;

-- Run every 10 minutes (first enable the pg_cron extension: Database > Extensions)
-- select cron.schedule('expire-orders', '*/10 * * * *', 'select expire_stale_orders()');

-- Starter products (edit prices and stock here or in Table Editor)
insert into products (id, name, description, price_inr, stock, sort) values
 ('desk-clock','Desk Clock','Clean 3D-printed desk clock with a minimal camp-ready look.',799,10,1),
 ('tile-lamp','Glowing Tile Tower Lamp','Stacked tiles that diffuse warm light.',1299,10,2),
 ('fridge-spin','Rotating Fridge Organizer','Spinning organizer that keeps small items in reach.',899,10,3),
 ('xmas-decor','Festive Christmas Decor','Seasonal printed pieces in bold colours.',499,10,4),
 ('layer-lamp','Layered Glow Table Lamp','Layered shells that turn a small LED into a soft glow.',1199,10,5),
 ('phone-mount','Toormount Phone Mount','Sturdy 3D-printed mobile mount with the Toormount logo.',399,10,6);

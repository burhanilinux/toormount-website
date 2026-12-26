import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const cors = { "Access-Control-Allow-Origin": "*", "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type" };
const json = (b: unknown, s = 200) => new Response(JSON.stringify(b), { status: s, headers: { ...cors, "Content-Type": "application/json" } });

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);
  let b: any;
  try { b = await req.json(); } catch { return json({ error: "Bad request" }, 400); }

  const name = String(b.name ?? "").trim().slice(0, 100);
  const phone = String(b.phone ?? "").trim();
  const address = String(b.address ?? "").trim().slice(0, 400);
  const items = (Array.isArray(b.items) ? b.items : []).slice(0, 20)
    .map((i: any) => ({ id: String(i.id), qty: Math.floor(Number(i.qty)) }));
  if (!items.length || !name || !/^[0-9+\-\s]{8,15}$/.test(phone) || address.length < 10 || items.some((i) => !(i.qty >= 1 && i.qty <= 10)))
    return json({ error: "Please check your details and cart." }, 400);

  const sb = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
  // Prices and stock are decided by the database, never by the browser.
  const { data, error } = await sb.rpc("place_order", { p_items: items, p_name: name, p_phone: phone, p_address: address });
  if (error) {
    const m = error.message.match(/out_of_stock:(.+)/);
    return json({ error: m ? `Sorry, "${m[1]}" doesn't have enough stock.` : "Could not place the order." }, m ? 409 : 500);
  }
  const { o_id, o_amount } = data[0];

  const key = Deno.env.get("RAZORPAY_KEY_ID")!, secret = Deno.env.get("RAZORPAY_KEY_SECRET")!;
  const rz = await fetch("https://api.razorpay.com/v1/orders", {
    method: "POST",
    headers: { "Content-Type": "application/json", Authorization: "Basic " + btoa(`${key}:${secret}`) },
    body: JSON.stringify({ amount: o_amount * 100, currency: "INR", receipt: o_id, notes: { order_id: o_id } }),
  });
  const rd = await rz.json();
  if (!rz.ok) {
    await sb.rpc("cancel_order", { p_order_id: o_id });
    return json({ error: "Payment service is unavailable. Please try again." }, 502);
  }
  await sb.from("orders").update({ razorpay_order_id: rd.id }).eq("id", o_id);
  return json({ key_id: key, razorpay_order_id: rd.id, amount: o_amount });
});

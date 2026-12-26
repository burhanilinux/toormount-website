import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const enc = new TextEncoder();
async function hmacHex(secret: string, body: string) {
  const k = await crypto.subtle.importKey("raw", enc.encode(secret), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  const sig = await crypto.subtle.sign("HMAC", k, enc.encode(body));
  return [...new Uint8Array(sig)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

Deno.serve(async (req) => {
  const body = await req.text();
  const sig = req.headers.get("x-razorpay-signature") ?? "";
  if (sig !== await hmacHex(Deno.env.get("RAZORPAY_WEBHOOK_SECRET")!, body)) return new Response("bad signature", { status: 401 });

  const ev = JSON.parse(body);
  if (ev.event === "order.paid" || ev.event === "payment.captured") {
    const pay = ev.payload.payment.entity;
    const sb = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
    const { error } = await sb.rpc("mark_paid", { p_rz_order: pay.order_id, p_payment: pay.id, p_amount: Math.round(pay.amount / 100) });
    if (error) return new Response("db error", { status: 500 }); // Razorpay retries automatically
  }
  return new Response("ok");
});

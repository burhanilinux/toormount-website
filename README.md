# Toormount store (GitHub Pages + Supabase + Razorpay)

Frontend: static files on GitHub Pages (`index.html`, `config.js`, `logo.png`).
Backend: Supabase database (products, stock, orders) + 2 Edge Functions. Payments: Razorpay (UPI, cards, netbanking).
Only the server knows your Razorpay secret; the browser never sets prices or stock.

## One-time setup
1. **Razorpay**: create an account and copy the *Test* Key ID and Key Secret (Dashboard > Account & Settings > API Keys).
2. **Supabase**: create a project. SQL Editor > paste `supabase/schema.sql` > Run.
3. **Secrets + functions** (install the Supabase CLI, then in this folder):
   ```
   supabase init   # only if asked; keep the existing supabase/functions folder
   supabase login
   supabase link --project-ref YOUR-PROJECT-REF
   supabase secrets set RAZORPAY_KEY_ID=rzp_test_xxx RAZORPAY_KEY_SECRET=xxx RAZORPAY_WEBHOOK_SECRET=choose-a-long-random-string
   supabase functions deploy create-order
   supabase functions deploy razorpay-webhook --no-verify-jwt
   ```
4. **Razorpay webhook**: Dashboard > Account & Settings > Webhooks > Add:
   URL `https://YOUR-PROJECT-REF.supabase.co/functions/v1/razorpay-webhook`, secret = the same `RAZORPAY_WEBHOOK_SECRET`, event **order.paid**.
5. **config.js**: set `SUPABASE_URL` and `SUPABASE_ANON_KEY` (Supabase > Project Settings > API).
6. Push to GitHub. Test with Razorpay test UPI/cards. When happy, complete Razorpay KYC and swap in the *Live* keys (repeat the `secrets set` step).
7. Optional: enable the `pg_cron` extension and run the commented `cron.schedule` line in `schema.sql` so unpaid carts release their stock after 30 minutes.

## Day to day
- Change prices, stock, photos, names: Supabase > Table Editor > `products`.
- See orders: Table Editor > `orders` (status `paid` = ready to ship; `paid_review` = paid after reservation expired, check stock).

# Toormount store

Static storefront (no server needed). Cart is saved in the browser; checkout sends the order to your WhatsApp.

## Edit
- `products.js`: your WhatsApp number, product names, prices, descriptions, images.
- Product photos: add a folder `images/`, then set `image: "images/xyz.jpg"`.

## Host free on GitHub Pages
1. Create a new GitHub repo (e.g. `toormount`).
2. Upload everything in this folder (index.html, products.js, logo.png, README.md).
3. Repo Settings > Pages > Source: "Deploy from a branch", branch `main`, folder `/ (root)`, Save.
4. Your site goes live at `https://<username>.github.io/toormount/` in about a minute.
5. Custom domain: add it under Pages > Custom domain and set the DNS records GitHub shows.

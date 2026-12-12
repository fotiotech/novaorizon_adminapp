# Novaorizon Admin app

Mobile companion to the Novaorizon web admin in `../admin`. It signs in against
the existing Express API and uses the admin-only analytics, orders, and product
endpoints. The customer Flutter app remains in `../app`.

## Run locally

```powershell
cd adminapp
flutter pub get
flutter devices
flutter run
```

Android, iOS, and web targets are enabled. Use an Android emulator or a
connected Android device on Windows. iOS builds require macOS and Xcode.

For a local API on the Android emulator:

```powershell
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:3000
```

The app requires an account with the `admin` role. Its session token is sent as
`Authorization: Bearer …` with `x-auth-audience: admin`; the server continues to
enforce admin access on each protected endpoint. On Android and iOS the token
is stored using the platform secure-storage APIs.

The admin drawer groups destinations into sections (Sellers, Storefront,
Operations, Marketing, Admin) so the long menu stays scannable; Home, Orders and
Products remain the persistent bottom-bar tabs.

Current screens:

- **Home** — sales/stock overview with workspace switcher.
- **Orders** — searchable order list; order detail with actions (advance status,
  mark cash/offline payment received, approve/reject returns, verify returned
  items). Seller workspaces use the fulfilment screen instead.
- **Products** — searchable product list and the product editor.
- **Inventory** — stock levels, low/out-of-stock filters, and inline quantity +
  low-stock-threshold adjustments.
- **Customers** — searchable customer directory with a read-only profile detail
  (contact info, wallet/loyalty, saved addresses and payment methods, recent
  orders).
- **Promotions** — platform promotions with active/scheduled/expired/paused
  filters, rating-code search, pause/activate and delete. Full rule creation
  stays in the web admin.
- **Reviews** — moderation feed with rating filters and search; open a review to
  read the full text and delete it.
- **Notifications** — the admin inbox (unread filter, mark read/all, delete) plus
  a one-shot announcement sender that notifies every active admin.
- **Users** — directory with role filters/search, account details, and role
  changes (customer/seller/support/admin). Destructive user deletion stays in
  the web admin.
- **Shipping** — shipments (search/filters, advance delivery status — which syncs
  the order and notifies the customer — and edit tracking numbers) plus platform
  carriers (create/edit/delete with per-region base prices and delivery times).
- **Stores / Requests** — seller stores, brand/product review requests, and store
  approvals.
- **Store content** — seller storefront collections, promotions and blocks.
- **Account** — profile, workspace/store creation and signing out.

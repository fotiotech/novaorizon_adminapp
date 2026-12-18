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
- **Orders** — searchable order list plus a **Return requests** view with
  pending / refund-due / rejected filters; order detail with actions (advance
  status, mark cash/offline payment received, approve/reject returns, verify
  returned items). Seller workspaces use the fulfilment screen instead.
- **Products** — searchable, filterable product list with quick status/stock/
  category/delete actions; the product editor is a category-driven wizard
  (attribute sets → groups → fields, variant generation) with typed inputs
  (colour palette, file/URL, date, unit-aware numbers), a rich-text HTML
  description editor (formatting toolbar + live preview), a **Fields per
  variant** selector (only attributes that truly change per combination are
  captured per variant; the rest stay shared on the product — same behaviour
  for platform admins and sellers) and a per-step required-field progress
  summary.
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
- **Settings** — platform general settings: store identity (name, tagline,
  description, logo/favicon upload), contact details and address, business
  hours, commerce defaults (currency/symbol, timezone, language, order prefix,
  low-stock threshold), maintenance mode and social links. Integration secrets
  stay in the web admin.
- **Shipping** — shipments (search/filters, advance delivery status — which syncs
  the order and notifies the customer — and edit tracking numbers) plus platform
  carriers (create/edit/delete with per-region base prices and delivery times).
- **Payouts** — per-store payout batches with amount, period, destination and
  order allocations; reconcile `processing`/`unknown` batches as paid or failed
  with a required note (mirrors Monetbil reconciliation in the web admin).
- **Campaigns** — email/SMS campaign monitoring with audience/progress stats,
  per-status filters and start/pause sending. Creation and templates stay in the
  web admin.
- **Catalog data** — web-style category browsing (drill-down breadcrumbs,
  search, product/child counts, image upload, add-child, property mapping,
  delete), brand management (create/edit/delete, logo URL, active status), and
  units & unit families (families with base units, units with symbols/
  conversion factors/base-unit flag).
- **Attributes** — dynamic catalog schema: attribute sets (title/code/sort),
  attribute groups (nested groups with parent reassignment), and attribute
  definitions (type, unit family, select options).
- **Category property mapping** — opened from a category row in Catalog data:
  maps attribute sets → groups → attributes with required/highlight/variant/
  variant-attribute/store-offer flags, then assigns the property to the category.
  Inherited system properties are shown read-only.
- **Stores / Requests** — seller stores (create draft admin-owned stores,
  review details, transfer ownership, suspend/reactivate), brand/product review
  requests, and store approvals.
- **Store content** — seller storefront collections, promotions and blocks.
- **Account** — profile, workspace/store creation and signing out.


## 2026-12-14 - drill-down navigation, parity, and web-only route coverage

- The drawer mirrors the web admin sidebar. Both surfaces render from the shared
  manifest `shared/admin-navigation.json` (generated into
  `adminapp/lib/navigation/admin_nav_generated.dart` and
  `admin/src/components/ui/menu-config.generated.ts` by
  `node scripts/generate-admin-nav.mjs`): same section titles, order, nested
  drill-down, role gating and web routes. Web-only destinations open the mobile
  counterpart or a "web admin only" notice when no mobile backend exists.
- Routes shared by admin and seller are single-sourced: the seller-only web
  route duplicates (`/seller/catalog`, `/seller/orders`, `/seller/storefront`,
  `/seller`) were removed and the proxy keeps compatibility redirects to the
  canonical shared routes (`/catalog/products`, `/orders/orders`,
  `/dashboard/overview`, `/channels/store/content/placements`). The navigation
  manifest keeps shared routes single-sourced; the only repeated web paths are
  explicit first-child parent mirrors (`mirror: true`) that keep a parent
  landing page reachable after drilling down.
- Every web admin route now has a mobile implementation except **Chat**
  (Firestore/Firebase is not configured in this repo and the mobile app has no
  Firebase SDK/credentials; the web chat page is equally non-operational).
- Web-only routes now implemented on mobile: seller shipping settings and store
  carriers, customer segments, expenses, Facebook advertising, storefront
  navigation menus, meta tags, POS (in-person sales), audit logs, integration
  secrets, and admin notifications (reusing the existing inbox screen).
- Seller onboarding (Account -> Store -> Payment) upgrades a customer account to
  seller; the account screen links to it. EN/FR message bundles from
  `shared/i18n/*.json` are generated for this and future screens.
## 2026-12-14 - profile access + translation continuation

- **Profile is now reachable on mobile**: tap the avatar in the app bar (or the
  Profile card on the Account tab). The profile screen covers edit name/phone,
  interface language (EN/FR, persisted on the profile and in secure storage),
  change password, saved addresses (add/delete), payment methods (Mobile Money /
  PayPal, add/delete), support contact and sign out.
- **Translation continued**: the shared EN/FR bundles grew to 247 keys and now
  cover the profile, account, login/sign-up, forgot-password and the drill-down
  drawer (section titles, link labels, back/close tooltips, web-only notice).
  The last chosen language is stored locally so the signed-out auth screens open
  in it.
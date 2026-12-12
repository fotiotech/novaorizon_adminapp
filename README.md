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

Current screens: overview, searchable orders, searchable products, and account.

# CartBoat — mobile app

Flutter customer app for the CartBoat multi-vendor marketplace. Customers browse every shop, fill one cart and check out once. The backend splits the order into one package per seller; the app follows each package from the shop to the door.

## Run it

```bash
flutter pub get
flutter run                      # Android / iOS device or emulator
```

Build-time settings (all optional, via `--dart-define`):

| Define | Default | Purpose |
| --- | --- | --- |
| `API_BASE_URL` | `https://multivendorbackend.vercel.app/api/v1` | Backend REST API. The realtime socket uses the same host (without `/api/v1`). |
| `WEB_BASE_URL` | `https://multivendorforntend.vercel.app` | CartBoat website. Terms and Privacy Policy open from here, inside the app. |

```bash
flutter run --dart-define=API_BASE_URL=https://staging.example.com/api/v1
```

**Local backend from a phone/emulator.** Android blocks plain `http://` traffic, so use an `https` tunnel (ngrok, cloudflared) for `API_BASE_URL`, and set the backend's `API_PUBLIC_URL` to the same tunnel so SSLCommerz can call it back.

## Release builds

Releases are signed with an upload key that lives **outside** the repository.

1. Create a keystore once (keep it and its passwords backed up; losing it means you can never update the published app):
   ```bash
   keytool -genkeypair -v -storetype JKS -keystore ~/.cartboat-keys/cartboat-release.jks \
     -alias cartboat -keyalg RSA -keysize 2048 -validity 10000
   ```
2. Create `android/key.properties` (git-ignored):
   ```properties
   storeFile=C:/Users/you/.cartboat-keys/cartboat-release.jks
   storePassword=...
   keyAlias=cartboat
   keyPassword=...
   ```
   CI can point at a secret file instead: `CARTBOAT_KEY_PROPERTIES=/path/key.properties`.
3. Build:
   ```bash
   flutter build apk --release                     # one fat APK (~58 MB, all CPUs)
   flutter build apk --release --split-per-abi     # three smaller APKs: arm64-v8a, armeabi-v7a, x86_64 (~20 MB each)
   flutter build appbundle --release               # for the Play Store (it splits per device itself)
   ```
   Add `--obfuscate --split-debug-info=build/symbols` for a release you publish, and keep `build/symbols` to read crash stack traces.

A release build **fails** if `key.properties` is missing, instead of quietly signing with the debug key. For a throw-away local build only: `ALLOW_DEBUG_SIGNED_RELEASE=true flutter build apk --release`.

Version comes from `pubspec.yaml` (`version: 1.0.0+1` = name `1.0.0`, code `1`); raise the code for every upload. The application ID is `com.cartboat.cartboat` and must not change once published.

**Web preview (optional).** The backend only allows a few CORS origins, so preview the Flutter web build through the bundled same-origin proxy (it forwards `Authorization`, `X-Client` and friends):

```bash
flutter build web --dart-define=API_BASE_URL=http://localhost:3100/api/v1
python tool/dev_web_proxy.py     # http://localhost:3100  (BACKEND=... to change the target)
```

## Features

| Area | What's there |
| --- | --- |
| Onboarding | Animated splash, 3-step parallax onboarding |
| Home / Explore / Search | Promo carousel, category strip, flash sale countdown, rails, infinite grid, category tree, live suggestions with recent searches |
| Product | Gallery, variant picker, stock, quantity, specs, similar items, ratings and reviews, "Chat with seller", Buy now (single-item checkout that leaves the cart alone) |
| Cart | Grouped per seller, swipe to remove with undo, price and stock re-sync, savings banner |
| Checkout | Contact and address (remembered), COD / card / mobile banking / online payment, coupon code, loyalty points, order review. Online methods open SSLCommerz in a WebView and are always confirmed with the server before the cart is cleared |
| Orders | History with status filters and paging, detail with timeline, courier and tracking number, pull to refresh, "Message shop", "Rate this order", "Get help" |
| Tracking | Public tracking by order number + phone or by link, no sign-in needed |
| Account | Sign up with phone or email + OTP, sign in, notifications, saved items, rewards (points, referral code, Facebook bonus), reviews, messages, support tickets, become a seller, light / dark / auto theme, English / বাংলা |

Cart, saved items, recent searches, theme and language live on the device. Access and refresh tokens live in the platform keystore (`flutter_secure_storage`). Android backup is turned off, so none of it is copied off the phone.

## How it talks to the backend

Every request sends `X-Client: mobile`. The backend then returns a refresh token in the login response body (the web uses an HTTP-only cookie instead).

| Endpoint | Used for |
| --- | --- |
| `POST /auth/signup`, `/auth/signup/verify`, `/auth/signup/resend` | Customer sign-up by phone or email with a 6-digit OTP (the password is held in memory only, to sign in right after verification) |
| `POST /auth/login` (`identifier` + `password`), `GET /auth/me` | Sign in, session restore |
| `POST /auth/refresh`, `POST /auth/logout` | Token refresh (see below), sign-out that also ends the server session |
| `POST /auth/be-seller`, `/auth/be-seller-otp`, `/auth/resend-otp` | Become a seller |
| `GET /public/categories/menu`, `/public/product-filter-categories`, `/public/products`, `/public/search/suggest` | Browse and search |
| `GET /products/slug/:slug`, `GET /products/cart/view` | Product page, cart price and stock refresh |
| `POST /orders` | Checkout: one request, the backend splits it per seller. Online methods return `paymentAction` (SSLCommerz URL + `tranId`) |
| `GET /orders/my` | Order history (one row per shop package; `status` = all / pending / processing / shipped / delivered / cancelled / returned) |
| `GET /orders/:orderId` | Order detail (parent order id; needs sign-in) |
| `GET /payments/status/:tranId` | The only source of truth for "was I charged" |
| `GET /track/:token`, `POST /track/lookup` | Public tracking |
| `POST /coupons/validate`, `GET /settings/public` | Coupon check, which programs are on |
| `GET /loyalty/me`, `/loyalty/referrals`, `/loyalty/facebook-proofs` (+ `POST`) | Points, referral code, Facebook bonus |
| `GET /reviews/product/:id`, `/reviews/eligible`, `POST /reviews`, `/reviews/seller`, `POST /reviews/:id/helpful` | Ratings and reviews |
| `/inquiry*` | Chat with a shop (product or order based), unread counts, `?after=` incremental fetch |
| `/support/tickets*` | Support tickets |
| `GET /notifications/` | Notifications |

**Sessions.** The access token lasts 15 minutes. On a `401` the HTTP layer refreshes once (parallel requests share a single refresh call) and retries. `/auth/me` is refreshed too, so an app opened after a long idle time stays signed in. Only a definite "no" from `/auth/refresh` ends the session (the person is sent to sign-in with a "session expired" message); being offline or a `5xx` keeps the tokens.

**Realtime.** Chat and support use Socket.IO (WebSocket, with polling fallback) on the API host. The socket re-authenticates whenever REST rotates the access token. When the socket cannot connect, as on the serverless deployment, every open thread polls `?after=<last id>` every 4 seconds and lists refresh slowly (45 s), paused while the app is in the background.

**Payments.** After the WebView closes the app polls `/payments/status/:tranId` (the WebView result URL is only a hint). `pending` or a network error never counts as "not charged": the person gets a "Confirming your payment" step and the cart is kept until the server says `paid`. Leaving the payment page on purpose skips that wait. An unpaid online order is released by the backend after a while.

Seller and admin endpoints belong to the web dashboard and are intentionally not in this app.

## Languages

Every screen is available in English and বাংলা. The text lives in three tables merged into `kAllStrings`: `lib/core/l10n/strings.dart` (core), `strings_more.dart` (hand-written: accessibility labels, password recovery, notifications, validation messages, relative time) and `strings_features.dart` (one `f.*` entry per screen string). Use `context.tr('some.key', {'name': value})`; `{name}` placeholders let word order differ. English that sits in data tables (promo banners, order stages, payment options, sort names, raw API values such as `PAID`) is translated at render time with `context.trText(...)` / `context.trValue(...)`. A missing translation falls back to English.

Guards: `test/strings_test.dart` (every key unique, non-empty English and Bangla, Bangla text really Bangla, placeholders consistent, every `context.tr('key')` used in `lib/` exists, data tables have Bangla) and `test/l10n_lint_test.dart` (fails on a literal English `Text('…')` or `label:`/`hint:`/`tooltip:`/`title:` argument in `lib/features`; proper nouns go in `test/l10n_allowlist.dart`). Known gaps: dates and month names, server-supplied text (product names, order notes, API error messages) and the dynamic variant attribute names are shown as the server sends them. The language picker is in Account → Preferences. The bundled font (Plus Jakarta Sans) is Latin-only, so Bangla text and the ৳ sign use the device's own Bengali font (`kFontFallback` in `lib/core/theme/app_theme.dart`).

## Accessibility and tests

- Custom tap targets (cards, chips, tiles) use `Pressable`, which exposes button semantics, a label and the selected state and grows the touch area to 48 dp. Material controls (`IconButton`, `ChoiceChip`, `Switch`, form fields) bring their own semantics; every icon-only button has a tooltip. Not everything goes through `Pressable`, and nothing audits this automatically.
- Toasts are live regions and are announced to screen readers. The OTP field is a real text field with a spoken label (`test/otp_semantics_test.dart`).
- Colour tokens and every gradient that carries text (promo banners, coral/teal banners, category heroes, chat timestamps) are checked by `test/contrast_test.dart`: text 4.5:1 on **both** gradient stops, input borders 3:1, light and dark.
- `test/text_scale_test.dart` renders Home, Explore and the other main screens at 1.3x, 1.5x and 2x text on a 360x640 phone and fails on any overflow. The test font is wider than the shipped one, so a pass is conservative.
- The app content is capped at 720 dp wide on tablets/web (`AppFrame`, `ContentWidth`).
- `flutter analyze` and `flutter test` must both be clean.

**Tested:** token refresh (single flight, session-expired once, outage keeps the session), payment verification polling and its dialog states, sign-up/forgot-password/seller OTP flows with a fake repository, strings and l10n lint, contrast, text scale, order/review/tracking models, router redirects, error log.
**Not tested automatically:** the SSLCommerz WebView itself, Socket.IO realtime, push/background behaviour, image loading, real screen-reader behaviour on devices (TalkBack/VoiceOver), and the Bangla glyph rendering on real devices. Check these by hand before a release.

**Diagnostics.** `FlutterError.onError` and `PlatformDispatcher.onError` write to a local ring buffer (`lib/core/diagnostics/error_log.dart`, last 30 entries, kept in `shared_preferences`). Nothing is sent over the network; add a crash-reporting SDK later if you want remote reports.

**Release guard check.** The Gradle build refuses to build a release without `key.properties`. To check nobody removed that guard (does not build anything): `dart run tool/check_release.dart`. It is also covered by `test/release_guard_test.dart`.

## Project structure

```
lib/
  core/        config, l10n, network (Dio, refresh interceptor), realtime (Socket.IO), router, storage, theme, utils
  data/        models + repositories (one per API area)
  state/       Riverpod controllers (auth, cart, catalog, orders, preferences, engagement)
  shared/      design-system widgets (logo, cards, buttons, skeletons, toast…)
  features/    one folder per screen/flow
assets/brand/  logo sources (SVG) and rendered PNGs
tool/          gen_icons.py (icon table), dev_web_proxy.py (web preview)
test/          logic, contract, contrast, text-scale, l10n and render smoke tests
```

## Brand

- **Logo:** a boat whose hull is a shopping basket under a price-tag sail. Sources in `assets/brand/`. In-app it's drawn by `CartBoatMark`.
- **Palette:** Tide `#0E5F68` (primary), Deep Tide `#0A4550`, Sail (deals/accent; the light theme uses the deeper `#CC3B14` so white text on it reads), Seafoam `#6FE0D2`, Ink `#0F1B24`, Sand `#FAF8F4`. Full light/dark tokens in `lib/core/theme/app_colors.dart`.
- **Type:** Plus Jakarta Sans (400–800), bundled.
- **Motion:** one set of tokens in `lib/core/theme/tokens.dart`.

## Icons

Icons are [Phosphor](https://phosphoricons.com) (MIT). The `phosphor_flutter` package no longer compiles on Flutter 3.44 (it extends `IconData`, which is now `final`), so the fonts are bundled in `assets/fonts/phosphor/` and `lib/core/theme/phosphor_icons.g.dart` lists only the glyphs in use. After using a new icon name, regenerate:

```bash
dart pub cache add phosphor_flutter --version 2.1.0   # once, to get the glyph tables
python tool/gen_icons.py <pub-cache>/hosted/pub.dev/phosphor_flutter-2.1.0
```

Use `AppIcon` instead of `Icon` so duotone glyphs render both layers.

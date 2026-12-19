# How the Vesmo app works

The Android app for Vesmo customers. It talks only to the backend's customer
API (`/v1`), which lives in the `vesmo` repo. To see how the whole system
fits together, read `vesmo/docs/how-it-works/README.md` first. This page
explains the inside of the app. Running and testing it are in
[README.md](../README.md).

## What the app does

- **Services tab:** pick an app (WhatsApp, Telegram, …), then a country. Buy
  a number with vCredits and watch the code arrive.
- **My numbers tab:** active numbers with their codes and countdowns, and
  history.
- **Wallet tab:** buy vCredit packs (Google Play or Korapay), and see every
  credit movement.
- **Account tab:** profile, help and support, legal pages, sign out, delete
  the account.

Visitors can browse prices without an account. Buying needs one.

## Stack

| Part | Choice |
|---|---|
| UI | Flutter with Material widgets, a custom dark silver theme (`lib/ui/theme.dart`), and fonts bundled in `assets/fonts` |
| State | Riverpod 3 (`flutter_riverpod`) |
| Navigation | go_router |
| HTTP | `http` package, wrapped by `HttpVesmoApi` |
| Storage | `flutter_secure_storage` (Android Keystore-backed) for the sign-in token, the saved screens and the chosen country |
| Payments | `in_app_purchase` for Google Play; `webview_flutter` for Korapay's checkout inside the app |
| Other | `connectivity_plus` (online or not), `package_info_plus` (version shown in Account), `country_flags`, `flutter_svg` |

## Folders

| Path | What |
|---|---|
| `lib/main.dart` | Startup |
| `lib/config.dart` | API address (`--dart-define=VESMO_API`), support email, legal links |
| `lib/api/` | `models.dart` (JSON shapes), `vesmo_api.dart` (the `VesmoApi` interface and `ApiException`), `http_api.dart` (the real client) |
| `lib/state/` | Riverpod providers: session, saved screens, connection, region, Google Play, logos, onboarding |
| `lib/ui/router.dart` | Every route |
| `lib/ui/shell.dart` | The four tabs and the bottom menu |
| `lib/ui/screens/` | One file per screen or sheet |
| `lib/ui/widgets/` | Shared pieces: SIM card, error view, offline retry, skeletons, scroll view with big titles and pull to refresh |
| `lib/ui/motion/` | Springs, `Pressable`, page transitions, `VesmoSheet`, rolling numbers, list entrances |
| `lib/ui/art/` | Silver art: floating SIM card, brand tiles, flag coins, coins flowing into the balance |
| `lib/ui/onboarding/` | Three pages shown once, on the first launch while signed out |
| `lib/format.dart`, `lib/names.dart` | Formatting credits, money, countdowns and dates; app display names |
| `store/` | Play Store screenshots and feature graphic. `screens_test.dart` draws the real screens with demo data; `bash store/export.sh` lays them out and saves them to `store/out/`. Not part of `flutter test`. |

## Startup

`lib/main.dart`:

1. Read the saved sign-in and the saved copy of the screens, while Android's
   launch screen is still up. This waits at most 2 seconds.
2. Start the app. If a saved profile was found, it opens signed in, showing
   that saved copy, **even with no connection**.
3. In the background, `session.restore()` renews the sign-in with the
   server and refreshes the profile. If the server says the sign-in is no
   longer valid, the customer is signed out and the saved copy is wiped.
4. `OnboardingGate` shows onboarding once, on the first launch by someone
   signed out.

## Talking to the API

- `VesmoApi` (`lib/api/vesmo_api.dart`) is an interface with one method per
  endpoint. `HttpVesmoApi` implements it, and tests use `test/fake_api.dart`
  instead. Screens never build URLs.
- **Tokens:** the access token (15 minutes) is kept in memory. The refresh
  token is saved in secure storage whenever it changes. On a 401, the client
  refreshes once and retries the request once.
- **Errors** are `ApiException` with the API's `code` and `message`. A
  request that never got an answer has `code == 'network'`; `isOffline(error)`
  (`lib/ui/widgets/error_view.dart`) checks for it.
- **Base URL:** `https://api.vesmo.techfamz.com` by default. Use
  `--dart-define=VESMO_API=...` for a local backend. Plain `http` is allowed
  in debug and profile builds only.

## State

All shared state is in Riverpod providers in `lib/state/`:

| Provider | Holds |
|---|---|
| `sessionProvider` | Signed in or not, the profile (`Me`: name, email, balance, unread support replies), notices like "You were signed out" |
| `snapshotsProvider` | The saved copy of the screens (see below) |
| `connectionBackProvider` | Fires when the phone comes back online, so screens retry on their own |
| `regionProvider` | The country whose currency the wallet shows. Guessed from the SIM card, the mobile network, then the phone's language setting; the customer can change it. Countries without a Korapay currency pay in US dollars. |
| `playPurchasesProvider` | Google Play purchases in progress and their outcome |
| `logoProvider` | App logos, fetched once per app |

Screen-local data (a list, a form) stays in the screen's own `State`.

## Opening as it was left, offline too

`lib/state/snapshots.dart` keeps a copy of:

- the profile and balance;
- the apps list;
- the numbers, with their last codes;
- the wallet's packs (per country) and history.

It is saved in encrypted secure storage after each successful load, and read
once at launch.

- Each screen first shows its saved copy, then reloads. Offline, the screen
  shows one "no connection" toast and reloads by itself when the connection
  returns (`OfflineRetry`).
- A load is saved only if the same account is still signed in when the
  answer arrives, so one account never sees another's data.
- The copy is wiped on sign-out, on account deletion, and when the server
  ends the session.
- Actions that need the server (buying, topping up, signing in) say they
  need a connection.

## Buying a number

1. Services → an app (`service_screen.dart`) → a country
   (`country_sheet.dart`) → confirm (`confirm_sheet.dart`).
2. Confirming sends `POST /v1/orders` with a fresh UUID as the idempotency
   key, so a retry can't buy twice.
   - If the price changed, the sheet shows the new price and asks again.
   - If credits are short, it offers a top-up.
3. The number screen (`order_screen.dart`) asks `GET /v1/orders/{id}` every 3
   seconds while it's open and the order is still waiting, and shows each
   code as it arrives. Offline, it stops asking until the connection returns.
4. From there the customer can copy the number or code, cancel before a code
   arrives (refunded), say the number was already used (refunded), or mark
   it done.

## Buying vCredits

The wallet (`wallet_screen.dart`) lists packs from `GET /v1/packs` in the
region's currency. Tapping a pack opens **"Pay with"**
(`pay_with_sheet.dart`):

- **Google Play:** shown when the pack has a Play product ID and Google
  returns its details. The price is Google's own, in the buyer's Play
  currency.
- **Korapay:** shown when the pack has a price in the customer's currency
  and the owner hasn't switched Korapay off for the app.
- If only one method is available, the tap goes straight to it.

**Korapay:**
1. The customer must have a verified email first.
2. `POST /v1/payments/korapay` returns a checkout address.
3. `checkout_sheet.dart` opens it in a web view inside the app.
4. When Korapay redirects to the return address, or the customer closes the
   sheet, the app calls `POST /v1/payments/{id}/check` and the wallet shows
   the result.

**Google Play** (`lib/state/play_billing.dart`, `play_purchases.dart`):
1. The purchase starts with `obfuscatedAccountId` set to the customer's
   public ID, so it can only be credited to that account.
2. When Google confirms, the app sends the token to `POST /v1/payments/play`.
3. **Only after the server says it credited the purchase** does the app tell
   Google the purchase is finished. Anything else stays unfinished. Google
   keeps it, and the app sends it again on the next start, sign-in or wallet
   visit, which is safe because the server credits each purchase once.
4. Outcomes (credited, pending, bought on another account, failed) appear as
   toasts on whichever tab is open.

## Look and motion

The owner's design choices, which new screens should follow:

- Black background with silver objects: the SIM card, V coins, flag coins.
  No boxy containers around art.
- Every animation is a spring (`lib/ui/motion/springs.dart`). Presses sink
  slightly (`Pressable`); sheets slide up and shrink the page behind.
- Messages are toasts that drop from the top. Success uses a black-and-white
  tick, **never green**. Red is for errors and unread dots.
- Loading shows skeletons, not spinners.
- The bottom menu is a wide pill. The open tab grows into a dark `#2C2C2C`
  capsule with its label. Neighbouring tabs must not jiggle when it moves.
- The phone's "Remove animations" setting is respected.

## Tests

```sh
flutter test
flutter analyze
```

- Widget tests build the real app with `pumpApp` (`test/test_app.dart`) on
  top of `FakeVesmoApi` (`test/fake_api.dart`) and `FakePlayBilling`. Nothing
  touches the network, Google Play or a browser.
- `pumpApp` turns on "Remove animations" unless a test passes
  `motion: true`.
- Write the test first and watch it fail, then make it pass.

## Releasing

- **Version:** `version: 1.0.0+2` in `pubspec.yaml` means version 1.0.0,
  build 2. **Raise the build number before every Play upload**: Play refuses
  a build number it has seen.
- **Signing:** release builds are signed with the upload key, using
  `android/key.properties` (path and passwords). That file and the key file
  are never committed. Without `key.properties`, release builds fall back to
  the debug key, which Play refuses.
- **Bundle for Play:** `flutter build appbundle --release` →
  `build/app/outputs/bundle/release/app-release.aab`.
- **Install on a phone over USB:** `flutter build apk --release
  --split-per-abi`, then `adb install` the `arm64-v8a` file. Split builds add
  2000 to the build number for 64-bit phones, so Account shows `(2002)` for
  build 2. That's expected.
- An app signed with a different key can't be updated in place: uninstall
  the old one first, which signs the customer out.

## Not in the app yet

- Google sign-in (the backend supports it: `POST /v1/auth/google`).
- Push notifications when a code arrives (the backend sends them once the
  app registers a token with `POST /v1/me/push-tokens`).
- Showing every code when one number receives several: the backend stores
  them all; check that the number screen lists each one.

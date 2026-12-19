# Vesmo Android app

Flutter app for Vesmo customers: pick an app, pick a country, buy a one-time
number with vCredits, and watch the code arrive. vCredits are bought with
Google Play or Korapay (in the customer's currency where Korapay collects
it, US dollars elsewhere).

**How the app works inside** (startup, state, offline copy, buying,
payments, releasing): [`docs/how-it-works.md`](docs/how-it-works.md).

Package: `com.techfamz.vesmo` · minimum Android 7.0 (API 24).

This repo is only the app. The backend it talks to, the admin panel, the
landing site, the brand files and the overall design live in the `vesmo`
repo (next to this one: `../vesmo`). The app shares no code with it; it only
calls the backend's customer API (`/v1`).

App docs: [`docs/`](docs/) (decisions, plans, design). The product-wide
design is `vesmo/docs/superpowers/specs/2026-12-08-vesmo-design.md`; plans
written before the split still say `app/...` for paths that are now at the
root of this repo.

## Run it

```sh
flutter pub get
flutter run                                              # talks to https://api.vesmo.techfamz.com
flutter run --dart-define=VESMO_API=http://10.0.2.2:8080 # local backend from the Android emulator
```

On a phone plugged in over USB (USB debugging on), forward the port and use
a profile build — compiled like release, so it starts fast:

```sh
adb reverse tcp:8080 tcp:8080
flutter build apk --profile --target-platform android-arm64 --dart-define=VESMO_API=http://127.0.0.1:8080
adb install -r build/app/outputs/flutter-apk/app-profile.apk
```

`10.0.2.2` is the emulator's address for your computer. Plain `http` is
allowed in debug and profile builds only (`android/app/src/{debug,profile}/AndroidManifest.xml`);
release builds need `https`.

Other build-time values:

| `--dart-define` | Default | |
|---|---|---|
| `VESMO_API` | `https://api.vesmo.techfamz.com` | customer API base |

The Account tab shows the installed app's version, read from the phone, so it
always matches `version:` in `pubspec.yaml` (for example `1.0.0 (2)`: version
1.0.0, build 2). Raise the build number before each Play upload.

Support email, terms and privacy links are constants in `lib/config.dart`.

## Test

```sh
flutter test
flutter analyze
```

Tests use `test/fake_api.dart` (an in-memory `VesmoApi`) and never touch the
network or a browser.

`pumpApp`/`pumpWith` turn on the phone's "Remove animations" unless a test
passes `motion: true`, so springs jump and looping art stays still. Screens
with floating art never "settle" with motion on: wait a fixed time instead of
`pumpAndSettle()`.

## Local backend for a full run

From the `vesmo` repo's `backend/` (see its README): `vesmo migrate`, `vesmo settings set
--credit-value-usd 0.003667 --markup-percent 30`, add a pack in the admin panel, then `vesmo serve`. With
no SMTP configured, email verification codes are printed in the backend log.
`vesmo credits grant --email you@example.com --credits 1000 --reason test`
gives a test account credits. Without a 5SIM key buying a number answers
"temporarily unavailable"; without a Korapay key, buying credits does too.

## Layout

| Path | What |
|---|---|
| `lib/api/` | models, `VesmoApi` interface, HTTP client (token refresh, one retry) |
| `lib/state/` | session (sign-in, restore, refresh token in secure storage), saved copy of the screens, connection, region, Google Play, providers |
| `lib/ui/screens/` | Numbers (home, service, confirm), number screen, Orders, Wallet, Account, sign-in flows |
| `lib/ui/widgets/` | SIM card, panels, form parts, `VesmoScrollView` (big titles, pull to refresh), empty states |
| `lib/ui/motion/` | springs, `Pressable`, iPhone page transition, `VesmoSheet`, list entrance, rolling numbers, fading tabs |
| `lib/ui/art/` | style A art: floating SIM card, brand tiles, flag coins, coins flowing into the balance coin |
| `lib/ui/onboarding/` | the three onboarding pages and the gate that shows them once |
| `lib/format.dart`, `lib/names.dart` | credits, money, countdowns, dates, phone numbers, display names |
| `store/` | Play Store screenshots and feature graphic, drawn from the real screens; `bash store/export.sh` makes them again (see `store/README.md`) |

## Motion and onboarding

Every animation is a spring (`lib/ui/motion/springs.dart`, tune them there).
Onboarding shows once, on the first launch by someone signed out; to see it
again, clear the app's data (`adb shell pm clear com.techfamz.vesmo`) or
reinstall. To check smoothness, build with the frame-timing overlay:

```sh
flutter build apk --profile --target-platform android-arm64 \
  --dart-define=VESMO_API=http://127.0.0.1:8080 --dart-define=VESMO_PERF=true
```

Not yet in the app: Google sign-in and push notifications.

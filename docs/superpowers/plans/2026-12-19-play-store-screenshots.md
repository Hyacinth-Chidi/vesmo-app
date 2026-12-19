# Play Store Screenshots Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Ship the SIM card's app logo with a flag badge (server plus app) and produce the six Play Store screenshots and the feature graphic from the real app.

**Architecture:** The server adds `country_iso` to every order reply, from the catalogue's `countries` table. The app reads it into `Order.countryIso` and the SIM card draws the logo tile with the flag badge. A render test under `vesmo-app/store/` draws real screens with fictional demo data. An HTML page lays out the store frames, and a script exports them as 24-bit PNGs.

**Tech Stack:** Go and PostgreSQL (backend), Flutter and Riverpod (app), headless Chrome and Python PIL (export).

**Spec:** `vesmo-app/docs/superpowers/specs/2026-12-19-play-store-screenshots-design.md`

## Global Constraints

- **Commits:** under the owner's git profile (Hyacinth-Chidi), with no Co-Authored-By line and no Claude attribution.
- **No push or merge.** The owner decides (a push to vesmo `main` deploys).
- **No subagents.** The final review is a self-review.
- **Line endings:** vesmo-app source files are CRLF in the working copy. Keep their line endings.
- **Play limits:** screenshots are 1080 × 1920 and the feature graphic is 1024 × 500. Both are 24-bit PNG with no alpha, each under 8 MB.
- **Demo phone numbers** only from ranges set aside for fiction: +1 xxx 555 01xx, +44 7700 900xxx.
- **No new green.** Screen readers skip the logo and flag (the subtitle names them).
- **Repos:** Task 1 is in `vesmo` (branch `order-country-iso`). Tasks 2–4 are in `vesmo-app` (branch `store-screenshots`).

## Review Focus

1. **Offline copies saved before this change** have no `country_iso`. The card shows no flag, and nothing crashes.
2. **Lowercase codes** (`gb`) from the server still show the flag.
3. **A narrow phone (320 dp) with a waiting number:** the countdown, logo and chip don't overlap.
4. **A country missing from the catalogue** gives `""`, so there's no flag. Covered in both the server and the app.
5. **The buy reply** is built in Go rather than reloaded, so it must carry the code too.

---

### Task 1: Orders carry the country's two-letter code (server)

**Files:**
- Modify: `vesmo/backend/internal/orders/service.go` (the `Order` struct, and `reserve`'s INSERT … RETURNING)
- Modify: `vesmo/backend/internal/orders/query.go` (`orderCols`, `scanOrder`)
- Modify: `vesmo/backend/internal/httpapi/orders.go` (`orderJSON`, `toOrderJSON`)
- Test: `vesmo/backend/internal/orders/buy_test.go`, `vesmo/backend/internal/httpapi/api_test.go`

**Interfaces:**
- Produces: `orders.Order.CountryISO string`, and the JSON field `"country_iso"`. It's `""` when the order's country isn't in `countries`.

- [ ] **Step 1: Write the failing tests**
  - `TestOrdersCarryCountryISO` (buy_test.go): `e.buy("k1")` (usa) returns `CountryISO == "us"`. `e.svc.Get(...)` and `e.svc.List(ctx, e.user, false, 0, 10)[0]` both give `"us"`.
  - `TestOrderCountryISOEmptyForUnknownCountry`: after a buy, `UPDATE orders SET country='atlantis'`. `Get` then gives `CountryISO == ""`.
  - `TestRegisterBuyFlow` (api_test.go): add `r.body["country_iso"] == "us"` for the buy reply and `got.body["country_iso"] == "us"` for `GET /v1/orders/{id}`.
- [ ] **Step 2: Run them and watch them fail**
  - Run: `cd backend && TEST_DATABASE_URL="$(cat ~/.vesmo/test_database_url)" go test ./internal/orders/ ./internal/httpapi/ -run 'CountryISO|RegisterBuyFlow'`
  - Expected: compile error (`CountryISO` undefined).
- [ ] **Step 3: Implement**
  - In `orderCols`, add `COALESCE((SELECT c.iso FROM countries c WHERE c.slug = orders.country), '')` and scan it into `CountryISO`.
  - In `reserve`, add the same expression to `RETURNING` (Buy's reply is built from it).
  - In `orderJSON`, add `CountryISO string \`json:"country_iso"\``.
- [ ] **Step 4: Run the tests, then the whole backend**
  - Run: the Step 2 command, then `go vet ./... && go test ./...` with the same `TEST_DATABASE_URL`.
  - Expected: PASS.
- [ ] **Step 5: Commit:** "Order replies include the country's two-letter code"

### Task 2: The app's Order keeps the country code

**Files:**
- Modify: `vesmo-app/lib/api/models.dart` (`Order`)
- Modify: `vesmo-app/test/fake_api.dart` (`testOrder` gains `String countryIso = ''`)
- Test: `vesmo-app/test/models_json_test.dart`

**Interfaces:**
- Consumes: JSON `country_iso` (Task 1).
- Produces: `Order.countryIso` (a `String`; the named parameter `countryIso` defaults to `''`). `toJson` writes `'country_iso'`.

- [ ] **Step 1: Write the failing tests**
  - In 'Order comes back the same from its saved JSON', give the first order `countryIso: 'GB'` and assert `back.countryIso == o.countryIso` for both orders.
  - New test 'Order without country_iso reads as no code': `Order.fromJson` of a map without the key gives `countryIso == ''`.
- [ ] **Step 2: Run and watch them fail**
  - Run: `flutter test test/models_json_test.dart`
  - Expected: compile error (no `countryIso`).
- [ ] **Step 3: Implement** the field, `fromJson` (`j['country_iso'] as String? ?? ''`), `toJson`, and `testOrder`'s parameter.
- [ ] **Step 4: Run** `flutter test test/models_json_test.dart`. Expected: PASS.
- [ ] **Step 5: Commit:** "Orders keep the country's two-letter code"

### Task 3: The SIM card shows the app's logo with a flag badge

**Files:**
- Modify: `vesmo-app/lib/ui/widgets/sim_card.dart`
- Modify: `vesmo-app/lib/ui/screens/order_screen.dart`
- Test: `vesmo-app/test/order_screen_test.dart`

**Interfaces:**
- Consumes: `Order.countryIso` (Task 2); `ServiceAvatar(slug:, name:, size:)`; `Flag(iso, size:)`, which has key `flag-<lowercase iso>`.
- Produces: `SimCard({..., required String serviceSlug, required String serviceName, String countryIso = ''})`, plus these keys:
  - `ValueKey('sim-logo')`: the 44 dp logo box;
  - `ValueKey('sim-chip')`: the chip.

- [ ] **Step 1: Write the failing tests** (order_screen_test.dart, using the existing `open` helper):
  - `simCardShowsAppLogoWithFlagBadge`:
    - Set up `testOrder(countryIso: 'GB')`. `sim-logo` and `flag-gb` are both descendants of `SimCard`.
    - The logo's right edge is within 30 dp of the card's right edge.
    - The flag's centre is right of and above the logo's centre.
  - `simCardFlagAcceptsLowercaseCode`: `countryIso: 'gb'` still finds `flag-gb`.
  - `simCardHasNoFlagWhenCountryUnknown`: `countryIso: ''` shows no `flag-` key under `SimCard`, and `sim-logo` is still there.
  - `countdownSitsLeftOfTheLogo`:
    - Set up an active order. The right edge of 'Time left' is left of the logo's left edge, and they overlap vertically.
    - On a 320 dp-wide screen, the countdown's left edge is right of `sim-chip`'s right edge.
- [ ] **Step 2: Run them and watch them fail**
  - Run: `flutter test test/order_screen_test.dart`
  - Expected: FAIL (no `sim-logo`).
- [ ] **Step 3: Implement**
  - Lay out the card's right end as in the spec: a `Row` at `right: 7, top: 40` holding [countdown column, gap 14] when active, then the logo.
  - The logo box is 44 dp, with a `Stack(clipBehavior: Clip.none)` and the flag in a 2 dp `#EDEDED` ring at `right: -7, top: -7`, wrapped in `ExcludeSemantics`.
  - `order_screen` passes `o.service`, the app's display name and `o.countryIso`.
- [ ] **Step 4: Run** `flutter test`, then `flutter analyze`. Expected: all pass, no issues.
- [ ] **Step 5: Commit:** "The SIM card shows the app's logo with the country's flag"

### Task 4: Store screenshots and feature graphic

**Files:**
- Create in `vesmo-app/store/`:
  - `README.md`, `screens_test.dart`, `frames.html`, `export.sh`;
  - `logos/{tiktok,whatsapp,telegram,instagram,google}.svg`;
  - `out/1-number.png` … `out/6-support.png` and `out/feature-graphic.png` (generated).
- Modify: `vesmo-app/.gitignore` (ignore `store/screens/`, the intermediate renders)
- Delete: `vesmo-app/test/zz_store_shots_test.dart` and `vesmo-app/test/store/`, the untracked mock-up files.

**Interfaces:**
- Consumes: the Task 3 card, plus `FakeVesmoApi`, `testContainer` and `pumpApp` from `test/`.

- [ ] **Step 1: Save the logos** with `curl https://api.vesmo.techfamz.com/v1/logos/<slug>`, then check each is an SVG.
- [ ] **Step 2: Write `screens_test.dart`**
  - Load fonts from the test bundle's `FontManifest.json`.
  - Use the demo data from the mock-ups: TikTok/USA with code 482913, Telegram/UK waiting, WhatsApp/UK, Google/Canada refunded, the four packs, and the support thread.
  - Render `home`, `service`, `number`, `numbers` and `wallet` at 1080 × 2340 (dpr 2.75), and `support` at 1080 × 1840, into `store/screens/`.
- [ ] **Step 3: Run the render**
  - Run: `flutter test store/screens_test.dart --update-goldens`
  - Expected: six PNGs. Look at each one: the number screen shows the TikTok logo with the US flag badge.
- [ ] **Step 4: Write the frames page and the export script**
  - `frames.html?f=1..6` shows one 1080 × 1920 frame, `?f=feature` the 1024 × 500 graphic, and no parameter an overview.
  - `export.sh` renders the screens, screenshots each frame with Chrome (`--allow-file-access-from-files --force-device-scale-factor=1`), converts the results to RGB with PIL, and prints sizes.
- [ ] **Step 5: Run the export**
  - Run: `bash store/export.sh`
  - Expected: seven PNGs in `store/out/` with the exact sizes, mode RGB, each under 8 MB. Look at every image.
- [ ] **Step 6:** Delete the mock-up files. Run `flutter analyze` (clean) and `flutter test` (all pass).
- [ ] **Step 7: Commit** "Play Store screenshots and feature graphic", then copy `store/out/*.png` to `C:\Users\HP\Desktop\vesmo-play-store\`.

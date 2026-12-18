# Open the App as It Was Left: Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The app opens to its last saved state (signed in, profile and balance, apps list, My numbers, Wallet), with or without a connection, then refreshes from the server.

**Architecture:**
- A `Snapshots` store keeps the last copy of what each screen showed. It lives in the phone's secure storage and is read into memory once at launch, before the first frame. Screens are seeded from it and save to it after each successful load.
- `SessionController` signs in from the saved profile straight away and checks with the server afterwards.
- A new invisible `OfflineRetry` widget shares `ErrorView`'s offline rules: a toast, a retry when the connection comes back, a retry after 10 s. It covers screens that show a saved copy.

**Tech Stack:** Flutter 3.50.2, Dart 3.14.2, flutter_riverpod 3.5.0, and flutter_secure_storage 11.2.0, which is already a dependency.

**Spec:** `docs/superpowers/specs/2026-12-18-open-as-left-design.md`

## Global Constraints

- Repo `vesmo-app`, branch `offline-state`, cut from `play-billing` at 18ef3a8.
- Files are CRLF: keep each file's line endings.
- No new dependencies. Saved copies go in secure storage under keys that start with `vesmo.snap.`.
- Commit under the owner's git profile. No Co-Authored-By or other Claude line.
- Test command: `export PATH="/c/dev/flutter/bin:$PATH" && flutter test && flutter analyze`. Expected: all tests pass (243 before this plan) and "No issues found!".
- The offline message is the existing `errorText(ApiException.network())`, "Can't reach Vesmo. Check your connection and try again.", shown with the existing toast. No new copy, colours or UI elements.
- Saved data never crosses accounts. The account part of the copy is wiped on sign-out, account deletion and a refused sign-in, and replaced at sign-in and registration.

## Review Focus

1. **Another account signs in on the same phone.** It must never see the previous account's numbers, history or balance. Tests in Task 3 cover sign-in and a different account behind the saved token.
2. **A saved copy that can't be read:** an older app version's shape, or a phone restored from a backup where secure storage throws or hangs. It is ignored, the screen loads as before, and the launch screen is never held for more than 2 s. Tests are in Task 2.
3. **Packs saved for one country** are never shown after "Country for prices" changes, so prices never appear in the wrong currency. Test in Task 7.
4. **The number screen offline with a saved copy** stops asking every 3 s and toasts once, then polls again once the connection is back. Test in Task 6.
5. **Launch with a token but no saved profile** (the first launch after this update), offline: the app signs itself in when the connection returns, without a restart. Test in Task 3.

---

### Task 1: Models can be saved

**Files:**
- Modify: `lib/api/models.dart`
- Test: `test/models_json_test.dart` (new)

**Interfaces:**
- Produces: `Map<String, dynamic> toJson()` on `Service`, `Sms`, `Order`, `Me`, `LedgerEntry`, `PackCurrency`, `Pack` and `PackList`. Keys and nesting must match each class's `fromJson` exactly:
  - dates are `toIso8601String()`;
  - `LedgerEntry` puts `paid: {minor, currency}` only when `paidMinor` is set;
  - `Pack` puts `play: {product_id}` only when `playProductId` is set;
  - `PackList` writes `currency: null` when there is none.

- [ ] **Step 1: Write the failing tests.** Use one test per model, each named `'<Model> comes back the same from its saved JSON'`. Each one decodes `X.fromJson(jsonDecode(jsonEncode(x.toJson())) as Map<String, dynamic>)` and compares every field:
  - **Order:** two sms (`testSms('482913')`), `expiresAt` set and `null`, and `needsReview: true`.
  - **LedgerEntry:** one with `paidMinor: 499900, paidCurrency: 'NGN'` and `orderId`; one with neither.
  - **Pack:** one with `playProductId: 'pack_330'` and `priceMinor: null`; one the other way round.
  - **PackList:** `currency: null`, `korapayInApp: false`, `korapayFeeOnTop: true`.
  - **Me:** `supportUnread: 2`.
  - **Service:** `fromCredits: null`.
- [ ] **Step 2: Run** `flutter test test/models_json_test.dart`. Expected: compile errors, because `toJson` isn't defined.
- [ ] **Step 3: Add the `toJson()` methods** to `lib/api/models.dart`.
- [ ] **Step 4: Run** `flutter test test/models_json_test.dart`. Expected: all pass.
- [ ] **Step 5: Commit:** `git add lib/api/models.dart test/models_json_test.dart && git commit -m "Models: save back to the JSON they came from"`

### Task 2: The saved copy

**Files:**
- Create: `lib/state/snapshots.dart`
- Modify: `test/test_app.dart`. Add `MemorySnapshotStore` and a `SnapshotStore? snapshots` parameter on `testContainer` that overrides `snapshotStoreProvider`, defaulting to an empty `MemorySnapshotStore()`.
- Test: `test/snapshots_test.dart` (new)

**Interfaces:**
- Consumes: the Task 1 `toJson()` methods and the existing `fromJson`.
- Produces, in `lib/state/snapshots.dart`:
  ```dart
  /// Where the last copy of the app's screens is kept between launches.
  abstract class SnapshotStore {
    Future<Map<String, String>> readAll();
    Future<void> write(String key, String? value); // null deletes
  }
  class SecureSnapshotStore implements SnapshotStore { ... }
  class Snapshots {
    Snapshots(SnapshotStore store);
    Future<void> load();
    Me? get me;                                   void saveMe(Me me);
    List<Service>? services({required bool popular}); void saveServices(List<Service> list, {required bool popular});
    List<Order>? get orders;                      void saveOrders(List<Order> orders);
    Order? order(String id);                      void saveOrder(Order o);
    PackList? packs(String country);              void savePacks(String country, PackList list);
    List<LedgerEntry>? get ledger;                void saveLedger(List<LedgerEntry> entries);
    void clearAccount();
  }
  final snapshotStoreProvider = Provider<SnapshotStore>((ref) => SecureSnapshotStore());
  final snapshotsProvider = Provider<Snapshots>((ref) => Snapshots(ref.watch(snapshotStoreProvider)));
  ```
- Store keys, given to the store without a prefix: `me`, `services.popular`, `services.all`, `orders`, `packs`, `ledger`. `packs` holds `{"country": "NG", "list": {...}}`.
- `SecureSnapshotStore` writes `vesmo.snap.<key>` through `FlutterSecureStorage`. Its `readAll()` keeps only those keys, strips the prefix, and returns `{}` on any error.
- `load()` gives up after 2 s and leaves the copy empty. Reads decode lazily; a value that fails to decode reads as `null`.
- Saves update memory at once and write to the store without awaiting. Write errors are ignored, and a write is skipped when the encoded value hasn't changed.
- `saveOrders` keeps every active order plus the first 50 others. `saveOrder` replaces the saved order with the same id, or adds it first.
- `clearAccount()` removes `me`, `orders`, `packs` and `ledger`. The apps list stays.

- [ ] **Step 1: Write the failing tests** in `test/snapshots_test.dart`:
  - `'saved copies come back after a restart'`: save one of each through one `Snapshots`, then `load()` a new `Snapshots` over the same `MemorySnapshotStore` and read the same values back (spot-check one field of each).
  - `'clearAccount keeps only the apps list'`.
  - `'a copy that cannot be read is ignored'`: store `{'me': '{not json', 'orders': '[{"id": 1}]'}`, then `load()`; `me` and `orders` are `null` and nothing throws.
  - `'an unreadable store gives an empty copy'`: `readAll` throws, so `load()` completes and `me` is `null`.
  - `'a store that never answers gives up after 2 seconds'`: a `testWidgets` test where `readAll` returns a never-completing future. `load()` completes after `tester.pump(const Duration(seconds: 2))`.
  - `'packs saved for another country are not returned'`: `savePacks('NG', …)`, then `packs('KE')` is `null` and `packs('NG')` is not.
  - `'saveOrder replaces the saved order with the same id'`.
  - `'saveOrders keeps active numbers and the last 50 others'`: 2 active and 60 others go in; 52 come out, both active ones included.
- [ ] **Step 2: Run** `flutter test test/snapshots_test.dart`. Expected: compile errors, because `snapshots.dart` doesn't exist.
- [ ] **Step 3: Implement** `lib/state/snapshots.dart`, then `MemorySnapshotStore` and the `testContainer` override in `test/test_app.dart`.
- [ ] **Step 4: Run** `flutter test test/snapshots_test.dart`. Expected: all pass. Then run the whole suite: all pass.
- [ ] **Step 5: Commit:** `git add lib/state/snapshots.dart test/test_app.dart test/snapshots_test.dart && git commit -m "Keep the last copy of the app's screens on the phone"`

### Task 3: The session opens from the saved copy

**Files:**
- Modify: `lib/state/session.dart`
- Modify: `lib/main.dart`
- Test: `test/session_test.dart`

**Interfaces:**
- Consumes: `snapshotsProvider` and `Snapshots` from Task 2; `connectionBackProvider` from `lib/state/connection.dart`.
- Produces:
  - **`Future<void> SessionController.restoreSaved()`.** It reads the token and runs `Snapshots.load()`, with no API calls. A second call returns the same future.
    - Token and saved `me`: `SessionState(signedIn: true, me: saved, restoring: true)`.
    - No token: `clearAccount()`, then `SessionState()`.
    - Token but no saved `me`: the state stays `SessionState(restoring: true)`.
  - **`Future<void> restore()`.** It awaits `restoreSaved()`, then checks with the server.
    - **Success:** if the saved `me.id` differs from the fresh one, call `clearAccount()` first. Then `saveMe(fresh)` and `SessionState(signedIn: true, me: fresh)`.
    - **Status 0:** set `SessionState(signedIn: true, me: saved)` when there is a saved profile, otherwise `SessionState()`. Keep the token, and check again on the next `connectionBackProvider` change and every 10 s until the check succeeds or is refused. Use a `static const retryAfter = Duration(seconds: 10)`.
    - **Refused:** clear the token, then `clearAccount()` and `SessionState()`.
  - **`signIn` and `register`:** `clearAccount()`, then `saveMe(me)`.
  - **`refreshMe()`:** before the server check has succeeded, run the check instead. After it, `saveMe` the fresh profile.
  - **`signOut`, `deleteAccount` and the `onSignedOut` callback:** all call `clearAccount()`.
- **`main()`:**
  ```dart
  WidgetsFlutterBinding.ensureInitialized();
  final container = ProviderContainer();
  final session = container.read(sessionProvider.notifier);
  await session.restoreSaved().timeout(const Duration(seconds: 2), onTimeout: () {});
  session.restore().ignore();
  runApp(UncontrolledProviderScope(container: container, child: const VesmoApp()));
  ```
  Remove the microtask `restore()` from `_VesmoAppState.initState`.

- [ ] **Step 1: Write the failing tests.** Seed a saved profile with `MemorySnapshotStore({'me': jsonEncode(Me(..., balance: 900).toJson())})`; the server's `me` has balance 1240.
  - `'opens signed in from the saved profile before the server answers'`: hold `restore` with `api.gates['restore']`. After `restoreSaved()`, the session is signed in with balance 900. Release the gate; after `restore()` the balance is 1240.
  - `'offline launch keeps the saved profile'`: `errors['restore'] = [ApiException.network()]`. The session is signed in with balance 900 and the token is still `'r1'`.
  - `'a refused sign-in signs out and wipes the copy'`: `errors['restore'] = [ApiException(401, 'signed_out', '')]`. The session is signed out, the token is `null`, and `snapshots.me` and `snapshots.orders` are `null`; `services(popular: false)` is kept.
  - `'offline launch without a saved profile signs in when the connection comes back'`: a `testWidgets` test with a connectivity `StreamController`. The first `restore` fails with a network error and the session is signed out. Send `none` then `wifi`: the session is signed in with balance 1240.
  - `'offline launch retries after 10 seconds with no word from the phone'`: a `testWidgets` test. Fail once, then `t.pump(const Duration(seconds: 10))`: the session is signed in.
  - `'sign-in replaces the saved copy'`: first save orders under another profile, then `signIn`. `snapshots.orders` is `null` and `snapshots.me` is the new profile.
  - `'a different account behind the saved token wipes the old copy'`: the saved `me.id` is `'u0'` with saved orders, and the server's `me.id` is `'u1'`. After `restore()`, `snapshots.orders` is `null`.
  - `'refreshMe saves the profile'`, and `'refreshMe before the server check runs the check'`, which expects the calls `restore(r1)` and `me` once the network is back.
  - Extend `signOutClearsEverything`: `snapshots.me` is `null` afterwards.
  - Add `'deleting the account wipes the copy'`.
  - Keep `'no stored token means guest'`, which expects no API calls, and `restoresSessionFromStoredToken`, which expects `restoring` to be false at the end.
- [ ] **Step 2: Run** `flutter test test/session_test.dart`. Expected: the new tests fail. They stay signed out offline, there's no `restoreSaved`, and the copy isn't wiped.
- [ ] **Step 3: Implement** the changes in `session.dart` and `main.dart`.
- [ ] **Step 4: Run** `flutter test test/session_test.dart`, then the whole suite. Expected: all pass.
- [ ] **Step 5: Commit:** `git add lib/state/session.dart lib/main.dart test/session_test.dart && git commit -m "Open signed in from the saved profile, offline too"`

### Task 4: An offline retry for screens that show a saved copy

**Files:**
- Modify: `lib/ui/widgets/error_view.dart`
- Test: `test/auto_retry_test.dart`

**Interfaces:**
- Produces `class OfflineRetry extends ConsumerStatefulWidget { const OfflineRetry({super.key, required this.error, required this.onRetry}); }`.
  - It draws nothing (`SizedBox.shrink()`).
  - When `error` is a network `ApiException`, it uses exactly `ErrorView`'s offline rules:
    - a toast, unless an automatic retry ran within the last 30 s;
    - a retry on the next `connectionBackProvider` change;
    - a retry after `autoRetryAfter`.
  - For any other error it does nothing.
  - Move the shared timer, listener and toast logic out of `_ErrorViewState` into one private mixin that both states use. `ErrorView`'s behaviour doesn't change.

- [ ] **Step 1: Write the failing tests** in `test/auto_retry_test.dart`. Host `OfflineRetry` in a small `ConsumerStatefulWidget` through `pumpWith`, and count the `onRetry` calls.
  - `'a saved copy offline: one toast, and a reload when the connection comes back'`
  - `'a saved copy offline: a reload after 10 seconds with no word from the phone'`
  - `'a saved copy offline: an automatic retry that fails again stays quiet'`
  - `'a saved copy with another error: nothing happens'`
- [ ] **Step 2: Run** `flutter test test/auto_retry_test.dart`. Expected: compile error, because `OfflineRetry` isn't defined.
- [ ] **Step 3: Implement** it: extract the mixin and add `OfflineRetry`.
- [ ] **Step 4: Run** `flutter test test/auto_retry_test.dart`. Expected: all pass, including the 7 existing `ErrorView` tests.
- [ ] **Step 5: Commit:** `git add lib/ui/widgets/error_view.dart test/auto_retry_test.dart && git commit -m "Offline retry for screens that show a saved copy"`

### Task 5: Home opens with the saved apps list

**Files:**
- Modify: `lib/ui/screens/home_screen.dart`
- Test: `test/open_as_left_test.dart` (new; Tasks 6 and 7 add to it)

**Interfaces:**
- Consumes: `snapshotsProvider` from Task 2 and `OfflineRetry` from Task 4.
- **`initState`:** before `_load()`, seed `_popular` from `services(popular: true)` and `_all` from `services(popular: false)`. When signed in, seed `_waiting` from the saved orders that are active and have no sms.
- **`_load()` success:** `saveServices` both lists.
- **Build:** when `_all != null` and `_error` is a network `ApiException`, add `OfflineRetry(error: _error!, onRetry: _load)` to the children.

- [ ] **Step 1: Write the failing tests.** Set `api.services_ = sampleApps()` and `errors['services']` to network errors.
  - `'offline, home shows the saved apps list and says once that it is offline'`: the saved `services.all` holds WhatsApp. Expect 'WhatsApp', the toast (`ValueKey('toast')`), and no 'Try again'.
  - `'home saves the apps list it loads'`
  - `'home reloads by itself when the connection comes back'`
  - `'offline, saved numbers waiting for a code show on home'`: signed in, with a saved active order for `whatsapp` that has no sms. Expect '1 waiting for a code'.
- [ ] **Step 2: Run** `flutter test test/open_as_left_test.dart`. Expected: failures. Home shows 'Try again' and nothing is saved.
- [ ] **Step 3: Implement** the changes in `home_screen.dart`.
- [ ] **Step 4: Run** `flutter test test/open_as_left_test.dart test/home_test.dart test/auto_retry_test.dart`. Expected: all pass.
- [ ] **Step 5: Commit:** `git add lib/ui/screens/home_screen.dart test/open_as_left_test.dart && git commit -m "Home opens with the saved apps list"`

### Task 6: My numbers and the number screen open with their saved copy

**Files:**
- Modify: `lib/ui/screens/orders_screen.dart`
- Modify: `lib/ui/screens/order_screen.dart`
- Test: `test/open_as_left_test.dart`

**Interfaces:**
- Consumes: `Snapshots.orders`, `order(id)`, `saveOrders` and `saveOrder` from Task 2, and `OfflineRetry` from Task 4.
- **Orders screen:**
  - When signed in, seed `_active` and `_history` from the saved orders before `_load()`. `_history` is the non-active ones, first 50.
  - On success, `saveOrders([...active, ...history])`.
  - Build: add `OfflineRetry` when `_history != null` and `_error` is a network error.
- **Order screen:**
  - In `initState`, seed `_order = snapshots.order(widget.id)` and call `_noteCode` on it. With `_hadCode` still null, it only records whether a code was there.
  - On success, `saveOrder(o)`.
  - On a network failure while `_order != null`, don't `_schedule()` the 3 s poll; `OfflineRetry(error: _error!, onRetry: _refresh)` takes over the retries. The next success schedules the poll again.
  - Every other failure behaves as today.

- [ ] **Step 1: Write the failing tests.** Sign in first, then seed with `c.read(snapshotsProvider).saveOrders([...])`. Use the `t0` clock as in `order_screen_test.dart`.
  - `'offline, My numbers shows the saved numbers'`: one active and one refunded order are saved, and `orders` fails offline. Both rows show, and there's no 'Try again'.
  - `'My numbers saves what it loads'`
  - `'offline, a saved number opens with its last code and number'`: `/order/o1` with a saved `testSms('482913')`. Expect '482913' and '+44 7700 900461'.
  - `'offline, the number screen stops asking every 3 seconds'`: after a 9 s pump, `orderCalls` is 1. A connectivity change to `wifi` with the server back brings a reload.
  - `'a saved number past its expiry shows 0:00'`
  - `'the number screen saves the latest copy'`: the server's reply has an sms, and `snapshots.order('o1')!.sms` is not empty afterwards.
- [ ] **Step 2: Run** `flutter test test/open_as_left_test.dart`. Expected: the new tests fail.
- [ ] **Step 3: Implement** the changes in both screens.
- [ ] **Step 4: Run** `flutter test test/open_as_left_test.dart test/orders_test.dart test/order_screen_test.dart`. Expected: all pass.
- [ ] **Step 5: Commit:** `git add lib/ui/screens/orders_screen.dart lib/ui/screens/order_screen.dart test/open_as_left_test.dart && git commit -m "My numbers and each number open with their saved copy"`

### Task 7: The Wallet opens with its saved packs and history

**Files:**
- Modify: `lib/ui/screens/wallet_screen.dart`
- Test: `test/open_as_left_test.dart`

**Interfaces:**
- Consumes: `Snapshots.packs`, `savePacks`, `ledger` and `saveLedger` from Task 2, and `OfflineRetry` from Task 4.
- **`initState`, when signed in:**
  - seed `_ledger` from the saved copy;
  - seed `_packs` from `packs(country)` only when `ref.read(regionProvider).value` is non-null and equals the saved country;
  - `_products` stays `{}` until Google answers.
- **Saving:**
  - `_load()` success saves the packs with their country, and the ledger.
  - `_reloadPacks` success saves the packs with the country they were loaded for.
- **Build:** add `OfflineRetry(error: _error!, onRetry: _load)` when `_packs != null` and `_error` is a network error.

- [ ] **Step 1: Write the failing tests.** Run `await c.read(regionProvider.future)` before pumping, so the region is known.
  - `'offline, the wallet shows the saved packs and history'`: NG packs, one top-up row, and `packs` failing offline. The pack rows and the history row show, and there's no 'Try again'.
  - `'the wallet saves what it loads'`
  - `'packs saved for another country are not shown'`: the region is `KE` and the saved packs are for `NG`, with `packs` failing offline. Expect 'Try again' and no '₦'.
- [ ] **Step 2: Run** `flutter test test/open_as_left_test.dart`. Expected: the new tests fail.
- [ ] **Step 3: Implement** the changes in `wallet_screen.dart`.
- [ ] **Step 4: Run** the whole suite: `flutter test && flutter analyze`. Expected: all pass, and "No issues found!".
- [ ] **Step 5: Commit:** `git add lib/ui/screens/wallet_screen.dart test/open_as_left_test.dart && git commit -m "The wallet opens with its saved packs and history"`

### Task 8: Check on the owner's phone

**Files:** none.

- [ ] **Step 1: Build** with `flutter build apk --release --split-per-abi`, which uses the upload key from `android/key.properties`.
- [ ] **Step 2: Install when the owner connects the phone.** The old build was signed with the debug key, so uninstall it first with `adb uninstall com.techfamz.vesmo`; the owner signs in again. Then `adb install` the arm64 APK.
- [ ] **Step 3: The owner checks the result:**
  - Sign in and visit Home, My numbers and Wallet.
  - Close the app, turn off Wi-Fi and data, and open it. It shows the name, balance, apps, numbers and wallet, with one offline toast.
  - Turn the connection back on. Everything refreshes by itself.

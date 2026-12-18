import 'dart:async' show AsyncError;

// Riverpod's AsyncError would quietly take the place of dart:async's, which
// the ParallelWaitError below holds; hidden, so that catch can match.
import 'package:flutter_riverpod/flutter_riverpod.dart' hide AsyncError;
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../motion/pressable.dart';
import '../../api/vesmo_api.dart';
import '../../format.dart';
import '../../names.dart';
import '../../state/play_billing.dart';
import '../../state/play_purchases.dart';
import '../../state/providers.dart';
import '../../state/region.dart';
import '../../state/snapshots.dart';
import '../motion/entrance.dart';
import '../motion/rolling_number.dart';
import '../art/empty_art.dart';
import '../widgets/empty_state.dart';
import '../theme.dart';
import 'top_up_sheet.dart';
import '../widgets/vesmo_scroll_view.dart';
import '../widgets/error_view.dart';
import '../widgets/form_bits.dart';
import '../widgets/v_coin.dart';
import '../widgets/skeleton.dart';
import '../widgets/toast.dart';
import 'checkout_sheet.dart';
import 'pay_with_sheet.dart';

const _kindWords = {
  'topup': 'vCredits bought',
  'purchase': 'Number bought',
  'refund': 'Refund',
  'bonus': 'Bonus',
  'reversal': 'Payment reversed',
  'adjustment': 'Adjustment',
};

/// The Wallet tab: balance, credit packs paid with Google Play or Korapay, and credit history.
class WalletScreen extends ConsumerStatefulWidget {
  const WalletScreen({super.key});
  @override
  ConsumerState<WalletScreen> createState() => _WalletScreenState();
}

class _WalletScreenState extends ConsumerState<WalletScreen> {
  PackList? _packs;

  /// Google's details for the packs sold on Google Play, by product ID.
  /// Empty when Google Play billing doesn't work on this phone.
  Map<String, PlayProduct> _products = const {};
  List<LedgerEntry>? _ledger;
  Object? _error;
  int? _buying;
  bool _checking = false, _stillPending = false;
  late final AppLifecycleListener _life;

  @override
  void initState() {
    super.initState();
    _life = AppLifecycleListener(onResume: () {
      if (ref.read(pendingPaymentProvider) != null) _check();
    });
    if (ref.read(sessionProvider).signedIn) {
      _seed(ref.read(regionProvider).value);
      _load();
    }
  }

  /// Starts from the packs and history the phone kept, so they show at once,
  /// offline too; _load then brings them up to date.
  void _seed(String? country) {
    final saved = ref.read(snapshotsProvider);
    _ledger ??= saved.ledger;
    if (country != null) _packs ??= saved.packs(country);
  }

  @override
  void dispose() {
    _life.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final api = ref.read(apiProvider);
    final account = ref.read(sessionProvider).me?.id;
    // A Google Play purchase left unfinished (the app closed, the network
    // dropped) is sent to the server again on every visit.
    ref.read(playPurchasesProvider.notifier).restore().ignore();
    try {
      final country = await ref.read(regionProvider.future);
      // On a phone the country is often only known now: show its saved packs.
      if (mounted && _packs == null) setState(() => _seed(country));
      final (packs, ledger) = await (api.packs(country: country), api.ledger()).wait;
      final products = await _playProducts(packs);
      // An answer for an account that has since signed out (or been replaced)
      // is dropped: it mustn't show, or be saved, for the next one.
      if (!mounted || ref.read(sessionProvider).me?.id != account) return;
      ref.read(snapshotsProvider)
        ..savePacks(country, packs)
        ..saveLedger(ledger);
      setState(() {
        _packs = packs;
        _products = products;
        _ledger = ledger;
        _error = null;
      });
    } on ParallelWaitError<(PackList?, List<LedgerEntry>?), (AsyncError?, AsyncError?)> catch (e) {
      if (mounted) setState(() => _error = e.errors.$1?.error ?? e.errors.$2?.error ?? e);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  /// Fresh prices: the country changed (pass it: the provider's future can
  /// still hold the old one while listeners run), or the server said they moved.
  Future<void> _reloadPacks([String? newCountry]) async {
    final account = ref.read(sessionProvider).me?.id;
    try {
      final String country = newCountry ?? await ref.read(regionProvider.future);
      final p = await ref.read(apiProvider).packs(country: country);
      final products = await _playProducts(p);
      if (!mounted || ref.read(sessionProvider).me?.id != account) return;
      ref.read(snapshotsProvider).savePacks(country, p);
      setState(() {
        _packs = p;
        _products = products;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  /// Google's details for [list]'s Google Play products, when billing works here.
  Future<Map<String, PlayProduct>> _playProducts(PackList list) async {
    final ids = {for (final p in list.packs) ?p.playProductId};
    if (ids.isEmpty) return const {};
    final billing = ref.read(playBillingProvider);
    Future<Map<String, PlayProduct>> ask() async =>
        await billing.available() ? await billing.products(ids) : const <String, PlayProduct>{};
    try {
      return await ask().timeout(const Duration(seconds: 8));
    } catch (_) {
      return const {}; // Google Play isn't answering: Korapay only, for now.
    }
  }

  /// Korapay can take [p] here: it's on in the app and the pack has a price in the list's currency.
  bool _korapayFor(Pack p) => _packs!.korapayInApp && p.priceMinor != null && _packs!.currency != null;

  /// Google Play can sell [p] here: Google knows its product.
  PlayProduct? _playFor(Pack p) => p.playProductId == null ? null : _products[p.playProductId];

  String _korapayPrice(Pack p) => formatMoney(p.priceMinor!, _packs!.currency!);

  /// Both ways to pay: ask which. One: use it.
  Future<void> _tap(Pack p) async {
    final play = _playFor(p);
    final korapay = _korapayFor(p);
    if (play != null && korapay) {
      final method = await showPayWithSheet(context,
          credits: p.credits,
          playPrice: play.price,
          korapayPrice: _packs!.korapayFeeOnTop ? '${_korapayPrice(p)} + fee' : _korapayPrice(p));
      if (!mounted) return;
      if (method == PayMethod.googlePlay) await _buyOnPlay(p, play);
      if (method == PayMethod.korapay) await _buy(p);
    } else if (play != null) {
      await _buyOnPlay(p, play);
    } else if (korapay) {
      await _buy(p);
    }
  }

  /// Opens Google's checkout. No email check: Google has the buyer's account.
  /// What happens next arrives from Google Play and shows on any screen.
  Future<void> _buyOnPlay(Pack p, PlayProduct product) async {
    setState(() => _buying = p.id);
    try {
      await ref.read(playPurchasesProvider.notifier).buy(product);
    } finally {
      if (mounted) setState(() => _buying = null);
    }
  }

  Future<void> _reloadLedger() async {
    try {
      final l = await ref.read(apiProvider).ledger();
      if (mounted) setState(() => _ledger = l);
    } catch (_) {/* the list keeps its last good copy */}
  }

  Future<void> _askToVerify() async {
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Verify your email to buy vCredits'),
        content: const Text('We sent a 6-digit code to your email when you signed up. Enter it to unlock buying vCredits.'),
        actions: [
          Pressable(child: TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Not now'))),
          Pressable(child: FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Verify email'),
          )),
        ],
      ),
    );
    if (go == true && mounted) context.push('/verify-email?next=/wallet');
  }

  Future<void> _buy(Pack p) async {
    final me = ref.read(sessionProvider).me;
    if (me != null && !me.emailVerified) return _askToVerify();
    final currency = _packs?.currency;
    if (currency == null) return;
    final toast = toaster(context);
    setState(() => _buying = p.id);
    try {
      final pay = await ref.read(apiProvider).startKorapay(p.id, currency: currency.code, amountMinor: p.priceMinor!);
      ref.read(pendingPaymentProvider.notifier).set(pay);
      if (mounted) setState(() => _stillPending = false);
      final url = pay.checkoutUrl;
      if (url == null || !mounted) {
        if (url == null) toast("Couldn't open the Korapay payment page. Try again.", kind: ToastKind.error);
        return;
      }
      // Korapay's page opens in a sheet inside the app; once it's done (or
      // closed), ask the server straight away how the payment went.
      await ref.read(checkoutProvider)(context, Uri.parse(url));
      if (mounted) await _check();
    } on ApiException catch (e) {
      if (e.code == 'email_unverified') {
        if (mounted) await _askToVerify();
      } else if (e.code == 'price_changed') {
        // Never charge a price the customer didn't see: show the new ones.
        toast('Prices just updated');
        await _reloadPacks();
      } else if (e.code == 'currency_unavailable') {
        toast(errorText(e), kind: ToastKind.error);
        await _reloadPacks();
      } else {
        toast(errorText(e), kind: ToastKind.error);
      }
    } catch (e) {
      toast(errorText(e), kind: ToastKind.error);
    } finally {
      if (mounted) setState(() => _buying = null);
    }
  }

  Future<void> _check() async {
    final pending = ref.read(pendingPaymentProvider);
    if (pending == null || _checking) return;
    final toast = toaster(context);
    setState(() => _checking = true);
    try {
      final p = await ref.read(apiProvider).checkPayment(pending.id);
      switch (p.status) {
        case 'succeeded':
          ref.read(pendingPaymentProvider.notifier).clear();
          _stillPending = false;
          if (mounted) showTopUpReceived(context, p.creditsGranted ?? 0);
          ref.read(sessionProvider.notifier).refreshMe().ignore();
          _reloadLedger();
        case 'pending':
          _stillPending = true;
        default:
          ref.read(pendingPaymentProvider.notifier).clear();
          _stillPending = false;
          toast("Payment didn't go through.", kind: ToastKind.error);
      }
    } catch (e) {
      _stillPending = true;
      toast(errorText(e), kind: ToastKind.error);
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(sessionProvider.select((s) => s.signedIn), (was, now) {
      if (now && was != true) {
        _load();
      } else if (!now) {
        ref.read(pendingPaymentProvider.notifier).clear();
        setState(() {
          _packs = null;
          _ledger = null;
          _stillPending = false;
        });
      }
    });
    ref.listen(regionProvider.select((r) => r.value), (was, now) {
      if (was == null || now == null || was == now || !ref.read(sessionProvider).signedIn) return;
      setState(() => _packs = null);
      _reloadPacks(now);
    });
    final session = ref.watch(sessionProvider);
    return Scaffold(
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(child: EntranceGroup(ready: _ledger != null, child: !session.signedIn ? _guest() : _signedIn(session.me?.balance ?? 0))),
        // Showing the saved packs: say once there's no connection, and
        // refresh when it comes back. Outside the list, which builds only
        // what is near the screen.
        if (session.signedIn && _packs != null && _error != null) OfflineRetry(error: _error!, onRetry: _load),
      ]),
    );
  }

  Widget _guest() => VesmoScrollView(
        title: 'Wallet',
        children: [
          Padding(
          padding: const EdgeInsets.fromLTRB(14, 48, 14, 0),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const CoinsArt(),
            const SizedBox(height: 12),
            Text('Sign in to buy vCredits', style: ui(18, weight: 600), textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Text('vCredits pay for numbers. Buy them once, use them any time.',
                style: ui(14, color: VesmoColors.muted), textAlign: TextAlign.center),
            const SizedBox(height: 20),
            Pressable(child: FilledButton(onPressed: () => context.push('/sign-in?next=/wallet'), child: const Text('Sign in'))),
          ]),
        ),
        ],
      );

  Widget _signedIn(int balance) {
    final pending = ref.watch(pendingPaymentProvider);
    return VesmoScrollView(
      title: 'Wallet',
      onRefresh: () async {
        await Future.wait([_load(), ref.read(sessionProvider.notifier).refreshMe()]);
      },
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 120),
      children: [
          Text('Your vCredits', style: ui(13, color: VesmoColors.muted)),
          const SizedBox(height: 6),
          Row(children: [
            const VCoin(size: 32),
            const SizedBox(width: 10),
            RollingNumber(balance, key: ValueKey(ref.read(sessionProvider).me?.id), style: numberStyle(30)),
            const SizedBox(width: 8),
            Padding(padding: const EdgeInsets.only(top: 8), child: Text('vCredits', style: ui(17, color: VesmoColors.faint))),
          ]),
          if (pending != null && _stillPending) ...[
            const SizedBox(height: 16),
            Panel(
              padding: const EdgeInsets.all(14),
              child: Row(children: [
                Expanded(child: Text('Waiting for Korapay to confirm your payment…', style: ui(14, weight: 500))),
                const SizedBox(width: 10),
                Pressable(child: OutlinedButton(
                  style: OutlinedButton.styleFrom(minimumSize: const Size(0, 40)),
                  onPressed: _checking ? null : _check,
                  child: const Text('Check again'),
                )),
              ]),
            ),
          ],
          const SizedBox(height: 26),
          Text('Buy vCredits', style: ui(15, weight: 600)),
          const SizedBox(height: 10),
          if (_packs == null)
            _error != null
                ? ErrorView(error: _error!, onRetry: _load)
                : const SkeletonRows(rows: 2, leading: false)
          else if (_packs!.currency == null && !_packs!.packs.any((p) => _playFor(p) != null))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text("Top-ups aren't available in your country yet.", style: ui(14, color: VesmoColors.muted)),
            )
          else ...[
            for (final p in _packs!.packs) Padding(padding: const EdgeInsets.only(bottom: 8), child: _pack(p)),
            // Korapay's fee depends on how the customer pays, so it can only be named, not priced, here.
            if (_packs!.korapayFeeOnTop && _packs!.packs.any(_korapayFor))
              Padding(
                padding: const EdgeInsets.only(top: 2, bottom: 6),
                child: Text('Korapay adds its fee at checkout.', style: ui(12.5, color: VesmoColors.muted)),
              ),
          ],
          const SizedBox(height: 18),
          Text('History', style: ui(15, weight: 600)),
          const SizedBox(height: 10),
          if (_ledger != null && _ledger!.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: EmptyState(
                art: CoinsArt(),
                title: 'No payments yet',
                body: 'Top-ups, purchases and refunds show up here.',
              ),
            )
          else if (_ledger != null)
            Entrance(
              index: 0,
              rise: false,
              child: Panel(child: Column(children: [
                for (var i = 0; i < _ledger!.length; i++) Entrance(index: i, child: _entry(_ledger![i])),
              ])),
            ),
      ],
    );
  }

  Widget _pack(Pack p) {
    final play = _playFor(p);
    final korapay = _korapayFor(p);
    // Korapay's price, else Google's.
    final price = korapay ? _korapayPrice(p) : play?.price;
    return Panel(
        key: const ValueKey('pack'),
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                VAmount(groupDigits(p.credits), coin: 22, gap: 7, style: numberStyle(17)),
                if (p.badge.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(color: VesmoColors.raised, borderRadius: BorderRadius.circular(99)),
                    child: Text(p.badge, style: ui(11, weight: 600)),
                  ),
              ]),
              const SizedBox(height: 2),
              Text(price ?? 'Not available right now', style: ui(13, color: VesmoColors.muted)),
            ]),
          ),
          Pressable(child: FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(84, 42)),
            onPressed: _buying != null || price == null ? null : () => _tap(p),
            child: _buying == p.id
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Buy'),
          )),
        ]),
      );
  }

  Widget _entry(LedgerEntry e) => Padding(
        key: ValueKey('entry-${e.id}'),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_kindWords[e.kind] ?? prettyName(e.kind), style: ui(14, weight: 500)),
              const SizedBox(height: 2),
              Text(formatWhen(e.createdAt, now: ref.read(clockProvider)()), style: ui(12, color: VesmoColors.faint)),
            ]),
          ),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(
              formatSigned(e.amount),
              style: numberStyle(15, color: e.amount > 0 ? VesmoColors.success : VesmoColors.text),
            ),
            // What a top-up cost, in the currency it was paid in.
            if (e.paidMinor != null && e.paidCurrency != null) ...[
              const SizedBox(height: 2),
              Text(formatMoney(e.paidMinor!, currencyFor(e.paidCurrency!)), style: ui(12, color: VesmoColors.faint)),
            ],
          ]),
        ]),
      );
}

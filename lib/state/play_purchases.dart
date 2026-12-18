import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/vesmo_api.dart';
import '../ui/widgets/form_bits.dart' show errorText;
import 'play_billing.dart';
import 'providers.dart';

/// What happened to a Google Play purchase, for the app to show.
sealed class PlayEvent {}

/// The server credited a purchase: [credits] vCredits arrived.
class PlayReceived extends PlayEvent {
  PlayReceived(this.credits);
  final int credits;
}

/// Google hasn't confirmed the payment yet (cash at a shop, for example).
class PlayPending extends PlayEvent {}

/// The purchase was made while signed in to another Vesmo account.
class PlayOtherAccount extends PlayEvent {}

/// Google Play or the server refused. [message] says why.
class PlayFailed extends PlayEvent {
  PlayFailed(this.message);
  final String message;
}

final playPurchasesProvider = NotifierProvider<PlayPurchases, PlayEvent?>(PlayPurchases.new);

/// Sends Google Play purchases to the server, and finishes each one with
/// Google only after the server says it succeeded. Anything else stays
/// unfinished: Google keeps it, and the next restore() (app start, sign-in,
/// wallet visit) sends it again.
class PlayPurchases extends Notifier<PlayEvent?> {
  StreamSubscription<List<PlayUpdate>>? _sub;

  /// Tokens queued or being sent, and tokens finished during this run.
  final _busy = <String>{};
  final _finished = <String>{};

  /// One purchase at a time.
  Future<void> _queue = Future<void>.value();

  PlayBilling get _billing => ref.read(playBillingProvider);
  bool get _signedIn => ref.read(sessionProvider).signedIn;

  @override
  PlayEvent? build() {
    ref.listen<bool>(sessionProvider.select((s) => s.signedIn), (was, now) {
      if (now && was != true && _sub != null) unawaited(restore());
    });
    ref.onDispose(() => _sub?.cancel());
    return null;
  }

  /// Listens to Google Play for as long as the app runs. Safe to call again.
  void start() {
    if (_sub != null) return;
    _sub = _billing.updates.listen(_onUpdates, onError: (Object _) {});
    if (_signedIn) unawaited(restore());
  }

  /// Opens Google's checkout for [product], tagged with the customer's public ID.
  Future<void> buy(PlayProduct product) async {
    final me = ref.read(sessionProvider).me;
    if (me == null) return;
    try {
      await _billing.buy(product, accountId: me.id);
    } catch (_) {
      _emit(PlayFailed("Couldn't open Google Play. Please try again."));
    }
  }

  /// Asks Google for purchases nobody finished; they come back as updates.
  Future<void> restore() async {
    if (!_signedIn) return;
    try {
      await _billing.restore();
    } catch (_) {
      // Best effort: the next app start or wallet visit asks again.
    }
  }

  void _onUpdates(List<PlayUpdate> updates) {
    // Signed out: Google keeps them, and signing in asks for them again.
    if (!_signedIn) return;
    for (final u in updates) {
      switch (u.status) {
        case PlayStatus.pending:
          _emit(PlayPending());
        case PlayStatus.error:
          _emit(PlayFailed("Google Play couldn't finish the payment. Please try again."));
          // An unfinished earlier purchase makes Google refuse a new one ("already owned").
          unawaited(restore());
        case PlayStatus.canceled:
          break;
        case PlayStatus.purchased || PlayStatus.restored:
          if (!_finished.contains(u.token) && _busy.add(u.token)) _queue = _queue.then((_) => _send(u));
      }
    }
  }

  Future<void> _send(PlayUpdate u) async {
    try {
      final before = ref.read(sessionProvider).me?.balance;
      final r = await ref.read(apiProvider).submitPlay(u.productId, u.token);
      if (r.payment.status != 'succeeded') {
        // Google hasn't settled it: leave it unfinished, to be sent again later.
        if (r.payment.status == 'pending' && u.status == PlayStatus.purchased) _emit(PlayPending());
        return;
      }
      _finished.add(u.token);
      await _billing.complete(u);
      // An already-credited purchase coming back leaves the balance as it was.
      if (before != null && r.balance <= before) return;
      _emit(PlayReceived(r.payment.creditsGranted ?? r.balance - (before ?? 0)));
      if (ref.mounted) await ref.read(sessionProvider.notifier).refreshMe();
    } on ApiException catch (e) {
      if (e.code == 'purchase_mismatch') {
        _emit(PlayOtherAccount());
      } else if (e.code != 'network') {
        _emit(PlayFailed(errorText(e)));
      }
    } catch (e) {
      _emit(PlayFailed(errorText(e)));
    } finally {
      _busy.remove(u.token);
    }
  }

  void _emit(PlayEvent e) {
    if (ref.mounted) state = e;
  }
}

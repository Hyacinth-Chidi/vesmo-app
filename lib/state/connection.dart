import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The phone's network readings: the current one when listening starts,
/// then each change. Replaced in tests.
final connectivityReadingsProvider = Provider<Stream<List<ConnectivityResult>>>(
  (ref) => Connectivity().onConnectivityChanged,
);

/// Counts the times the connection came back: the phone went from no network
/// to a network, or moved to a different one (mobile data → Wi-Fi). Screens
/// that failed for want of a connection reload when it changes.
final connectionBackProvider = NotifierProvider<ConnectionBack, int>(ConnectionBack.new);

class ConnectionBack extends Notifier<int> {
  @override
  int build() {
    Set<ConnectivityResult>? last;
    final sub = ref.watch(connectivityReadingsProvider).listen(
      (reading) {
        final now = reading.toSet();
        final changed = last != null && !setEquals(last, now);
        last = now;
        if (changed && now.any((r) => r != ConnectivityResult.none)) state++;
      },
      onError: (Object _) {}, // no readings on this phone: the timed retry still runs
    );
    ref.onDispose(sub.cancel);
    return 0;
  }
}

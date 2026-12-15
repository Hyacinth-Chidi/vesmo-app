import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'dart:io' show HttpClient;

import 'package:http/io_client.dart';

import '../api/http_api.dart';
import '../api/vesmo_api.dart';
import '../config.dart';
import 'session.dart';

export 'payments.dart' show launcherProvider, pendingPaymentProvider, PendingPayment;
export 'session.dart' show SessionState, SessionController, TokenStore;

final tokenStoreProvider = Provider<TokenStore>((ref) => SecureTokenStore());

/// Idle connections stay open 60 s (Dart's default is 15 s; nginx keeps them
/// 75 s), so typing a password doesn't cost a new secure connection.
final apiProvider = Provider<VesmoApi>(
  (ref) => HttpVesmoApi(IOClient(HttpClient()..idleTimeout = const Duration(seconds: 60)), apiBase,
      saveRefresh: (r) => ref.read(tokenStoreProvider).write(r)),
);

final sessionProvider = NotifierProvider<SessionController, SessionState>(SessionController.new);

/// The clock, replaceable in tests.
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

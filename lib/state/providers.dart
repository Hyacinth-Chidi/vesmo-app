import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'dart:io' show HttpClient;

import 'package:http/io_client.dart';
import 'package:package_info_plus/package_info_plus.dart';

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

/// The installed app's version, as Google Play shows it: "1.0.0 (2)" is
/// version 1.0.0, build 2. Both come from pubspec.yaml's `version:` line.
final appVersionProvider = FutureProvider<String>((ref) async {
  final info = await PackageInfo.fromPlatform();
  return info.buildNumber.isEmpty ? info.version : '${info.version} (${info.buildNumber})';
});

/// The clock, replaceable in tests.
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../api/vesmo_api.dart';
import 'connection.dart';
import 'providers.dart';
import 'snapshots.dart';

/// Where the refresh token is kept between app launches.
abstract class TokenStore {
  Future<String?> read();
  Future<void> write(String? value);
}

class SecureTokenStore implements TokenStore {
  static const _key = 'vesmo.refresh';
  final _storage = const FlutterSecureStorage();

  @override
  Future<String?> read() async {
    try {
      return await _storage.read(key: _key);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(String? value) => value == null ? _storage.delete(key: _key) : _storage.write(key: _key, value: value);
}

class SessionState {
  const SessionState({this.signedIn = false, this.me, this.restoring = false, this.notice});
  final bool signedIn;
  final Me? me;
  final bool restoring;
  final String? notice;
}

class SessionController extends Notifier<SessionState> {
  VesmoApi get _api => ref.read(apiProvider);
  Snapshots get _snaps => ref.read(snapshotsProvider);

  /// How long an offline launch waits before asking the server again, when the
  /// phone gives no sign that the connection is back.
  static const retryAfter = Duration(seconds: 10);

  Future<void>? _saved, _checking;

  /// The saved refresh token, until the server has had its say on it.
  String? _token;

  /// The server has confirmed this launch's sign-in.
  bool _checked = false;

  /// Set while an offline launch waits to ask the server again.
  Timer? _retry;

  @override
  SessionState build() {
    ref.read(apiProvider).onSignedOut = () {
      _forget();
      state = const SessionState(notice: 'You were signed out. Please sign in again.');
    };
    ref.listen(connectionBackProvider, (_, _) {
      if (_retry != null) _check();
    });
    ref.onDispose(() => _retry?.cancel());
    return const SessionState(restoring: true);
  }

  /// On launch, before the first frame: the saved sign-in and the last copy of
  /// the screens. With a saved profile the app opens signed in straight away.
  Future<void> restoreSaved() => _saved ??= () async {
        final token = await ref.read(tokenStoreProvider).read();
        await _snaps.load();
        _token = token;
        if (token == null) {
          _snaps.clearAccount();
          state = const SessionState();
          return;
        }
        final saved = _snaps.me;
        if (saved != null) state = SessionState(signedIn: true, me: saved, restoring: true);
      }();

  /// On launch: the saved copy, then the server's word on the saved sign-in.
  Future<void> restore() async {
    await restoreSaved();
    await _check();
  }

  /// Renews the saved sign-in with the server. Offline, what's shown stays and
  /// the server is asked again when the connection comes back, or after
  /// [retryAfter]; refused, the sign-in and the saved copy are forgotten.
  Future<void> _check() {
    final token = _token;
    if (token == null) return Future.value();
    return _checking ??= () async {
      _retry?.cancel();
      _retry = null;
      try {
        await _api.restore(token);
        final me = await _api.me();
        _token = null;
        _checked = true;
        final saved = _snaps.me;
        if (saved != null && saved.id != me.id) _snaps.clearAccount();
        _snaps.saveMe(me);
        state = SessionState(signedIn: true, me: me);
      } on ApiException catch (e) {
        if (e.status != 0) {
          await ref.read(tokenStoreProvider).write(null);
          _forget();
          state = const SessionState();
          return;
        }
        final saved = _snaps.me;
        state = saved != null ? SessionState(signedIn: true, me: saved) : const SessionState();
        _retry = Timer(retryAfter, _check);
      } finally {
        _checking = null;
      }
    }();
  }

  // The profile comes with the tokens from current servers; older ones need a trip.
  Future<void> signIn(String email, String password) async {
    final t = await _api.login(email, password);
    _start(t.me ?? await _api.me());
  }

  Future<void> register(String email, String password, String name) async {
    final t = await _api.register(email, password, name);
    _start(t.me ?? await _api.me());
  }

  /// A fresh sign-in: the last account's copy goes, this profile is saved.
  void _start(Me me) {
    _forget();
    _checked = true;
    _snaps.saveMe(me);
    state = SessionState(signedIn: true, me: me);
  }

  Future<void> refreshMe() async {
    if (!state.signedIn) return;
    if (!_checked) return _check();
    final me = await _api.me();
    _snaps.saveMe(me);
    state = SessionState(signedIn: true, me: me);
  }

  Future<void> signOut() async {
    await _api.logout();
    await ref.read(tokenStoreProvider).write(null);
    _forget();
    state = const SessionState();
  }

  /// Deletes the account (the server anonymises it) and signs out here.
  Future<void> deleteAccount(String password) async {
    await _api.deleteAccount(password);
    await ref.read(tokenStoreProvider).write(null);
    _forget();
    state = const SessionState(notice: 'Your account was deleted.');
  }

  void clearNotice() {
    if (state.notice != null) state = SessionState(signedIn: state.signedIn, me: state.me);
  }

  /// Ends this launch's sign-in here: no retries, and the account's saved copy goes.
  void _forget() {
    _token = null;
    _checked = false;
    _retry?.cancel();
    _retry = null;
    _snaps.clearAccount();
  }
}

import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../api/vesmo_api.dart';

/// Where the last copy of the app's screens is kept between launches.
abstract class SnapshotStore {
  Future<Map<String, String>> readAll();

  /// Saves [value] under [key]; null deletes it.
  Future<void> write(String key, String? value);
}

/// The phone's secure storage, where the sign-in key also lives: encrypted.
class SecureSnapshotStore implements SnapshotStore {
  static const _prefix = 'vesmo.snap.';
  final _storage = const FlutterSecureStorage();

  @override
  Future<Map<String, String>> readAll() async {
    try {
      final all = await _storage.readAll();
      return {
        for (final e in all.entries)
          if (e.key.startsWith(_prefix)) e.key.substring(_prefix.length): e.value,
      };
    } catch (_) {
      return {};
    }
  }

  @override
  Future<void> write(String key, String? value) =>
      value == null ? _storage.delete(key: '$_prefix$key') : _storage.write(key: '$_prefix$key', value: value);
}

/// The last copy of what the app showed: the profile, the apps list, the
/// numbers and the wallet. It is read once at launch, so the app opens as it
/// was left, with or without a connection; each screen saves what it loads.
class Snapshots {
  Snapshots(this._store);
  final SnapshotStore _store;
  final Map<String, String> _saved = {};

  static const _me = 'me', _popular = 'services.popular', _all = 'services.all';
  static const _orders = 'orders', _packs = 'packs', _ledger = 'ledger';

  /// Reads the copy into memory. A store that fails, or takes more than 2 s,
  /// leaves it empty: the screens then load from the server as before.
  Future<void> load() async {
    try {
      final all = await _store.readAll().timeout(const Duration(seconds: 2));
      _saved
        ..clear()
        ..addAll(all);
    } catch (_) {
      // Unreadable (a phone restored from a backup) or stuck: start empty.
    }
  }

  Me? get me => _read(_me, (j) => Me.fromJson(j as Map<String, dynamic>));
  void saveMe(Me me) => _write(_me, me.toJson());

  List<Service>? services({required bool popular}) =>
      _read(popular ? _popular : _all, (j) => [for (final s in j as List) Service.fromJson(s as Map<String, dynamic>)]);
  void saveServices(List<Service> list, {required bool popular}) =>
      _write(popular ? _popular : _all, [for (final s in list) s.toJson()]);

  List<Order>? get orders => _read(_orders, (j) => [for (final o in j as List) Order.fromJson(o as Map<String, dynamic>)]);

  /// Keeps every active number and the first 50 others.
  void saveOrders(List<Order> orders) {
    var others = 0;
    _write(_orders, [
      for (final o in orders)
        if (o.isActive || others++ < 50) o.toJson(),
    ]);
  }

  Order? order(String id) => orders?.where((o) => o.id == id).firstOrNull;

  /// Replaces the saved order with [o]'s id, or adds [o] first.
  void saveOrder(Order o) {
    final list = orders ?? const <Order>[];
    final at = list.indexWhere((x) => x.id == o.id);
    saveOrders(at < 0 ? [o, ...list] : [...list.take(at), o, ...list.skip(at + 1)]);
  }

  /// The packs as last priced for [country]; null when they were priced for another.
  PackList? packs(String country) => _read<PackList?>(_packs, (j) {
        final saved = j as Map<String, dynamic>;
        return saved['country'] == country ? PackList.fromJson(saved['list'] as Map<String, dynamic>) : null;
      });
  void savePacks(String country, PackList list) => _write(_packs, {'country': country, 'list': list.toJson()});

  List<LedgerEntry>? get ledger =>
      _read(_ledger, (j) => [for (final e in j as List) LedgerEntry.fromJson(e as Map<String, dynamic>)]);
  void saveLedger(List<LedgerEntry> entries) => _write(_ledger, [for (final e in entries) e.toJson()]);

  /// Forgets the account's part (profile, numbers, packs, history), whether
  /// or not it was read; the apps list stays.
  void clearAccount() {
    for (final key in const [_me, _orders, _packs, _ledger]) {
      _saved.remove(key);
      unawaited(_store.write(key, null).catchError((Object _) {}));
    }
  }

  T? _read<T>(String key, T Function(Object? json) decode) {
    final text = _saved[key];
    if (text == null) return null;
    try {
      return decode(jsonDecode(text));
    } catch (_) {
      return null; // damaged, or saved in a shape this version doesn't read
    }
  }

  void _write(String key, Object json) {
    final text = jsonEncode(json);
    if (_saved[key] == text) return;
    _saved[key] = text;
    unawaited(_store.write(key, text).catchError((Object _) {}));
  }
}

final snapshotStoreProvider = Provider<SnapshotStore>((ref) => SecureSnapshotStore());
final snapshotsProvider = Provider<Snapshots>((ref) => Snapshots(ref.watch(snapshotStoreProvider)));

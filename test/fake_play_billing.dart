import 'dart:async';

import 'package:vesmo/state/play_billing.dart';

/// Google Play in memory: script availability and products, emit purchase
/// updates and read what the app asked for. A purchase stays owned until the
/// app finishes it, and restore() sends owned purchases back as restored, as
/// Google does with purchases nobody consumed.
class FakePlayBilling implements PlayBilling {
  FakePlayBilling({this.isAvailable = false, Map<String, PlayProduct>? products}) : products_ = products ?? {};

  bool isAvailable;
  Map<String, PlayProduct> products_;

  /// Thrown by buy() when set.
  Object? buyError;

  final bought = <(String, String)>[]; // (product ID, account ID)
  int restores = 0;
  final completed = <String>[]; // purchase tokens
  final _owned = <String, PlayUpdate>{};
  final _updates = StreamController<List<PlayUpdate>>.broadcast();

  void emit(List<PlayUpdate> list) {
    for (final u in list) {
      if (u.status == PlayStatus.purchased || u.status == PlayStatus.restored) _owned[u.token] = u;
    }
    _updates.add(list);
  }

  @override
  Stream<List<PlayUpdate>> get updates => _updates.stream;

  @override
  Future<bool> available() async => isAvailable;

  @override
  Future<Map<String, PlayProduct>> products(Set<String> ids) async =>
      {for (final id in ids) if (products_.containsKey(id)) id: products_[id]!};

  @override
  Future<void> buy(PlayProduct product, {required String accountId}) async {
    final e = buyError;
    if (e != null) throw e;
    bought.add((product.id, accountId));
  }

  @override
  Future<void> restore() async {
    restores++;
    if (_owned.isEmpty) return;
    _updates.add([
      for (final u in _owned.values) PlayUpdate(productId: u.productId, token: u.token, status: PlayStatus.restored),
    ]);
  }

  @override
  Future<void> complete(PlayUpdate update) async {
    completed.add(update.token);
    _owned.remove(update.token);
  }
}

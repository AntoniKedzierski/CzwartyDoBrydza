import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/api_client.dart';
import '../../core/models.dart';
import '../../core/session.dart';

/// Systemy zalogowanego i ten jeden, którym teraz gra - razem z jego skrótem na kartę. Wybór pamięta urządzenie.
class SystemsController extends ChangeNotifier {
  SystemsController(this._auth) {
    unawaited(refresh());
  }

  static const _chosenKey = 'cdb.system';

  final AuthController _auth;

  List<BiddingSystemSummary> systems = const [];
  bool loaded = false;
  BiddingSystemSummary? chosen;
  SystemDigest? digest;
  String? error;

  int _generation = 0;

  /// Pobiera wszystko od nowa, a do tego czasu pokazuje to, co było - także skrót poprzedniego systemu, bo karta przechodzi z niego
  /// płynnie w nowy.
  Future<void> refresh() async {
    final generation = ++_generation;
    final api = _auth.api;
    try {
      await _auth.restored;
      final list = await api.listSystems();
      final remembered = (await SharedPreferences.getInstance()).getString(_chosenKey);
      if (generation != _generation) {
        return;
      }
      systems = list;
      loaded = true;
      chosen = list.where((system) => system.id == remembered).firstOrNull ?? _richest(list);
      if (chosen == null) {
        digest = null;
      }
      error = null;
      notifyListeners();

      final id = chosen?.id;
      if (id != null) {
        final loadedDigest = await api.getDigest(id);
        if (generation != _generation) {
          return;
        }
        digest = loadedDigest;
        notifyListeners();
      }
    } catch (reason) {
      if (generation == _generation) {
        error = describeError(reason);
        if (digest?.systemId != chosen?.id) {
          digest = null;
        }
        notifyListeners();
      }
    }
  }

  Future<void> choose(String id) async {
    await (await SharedPreferences.getInstance()).setString(_chosenKey, id);
    await refresh();
  }

  /// Zanim ktoś wybierze: system, w którym jest najwięcej do zagrania.
  static BiddingSystemSummary? _richest(List<BiddingSystemSummary> systems) =>
      systems.isEmpty ? null : systems.reduce((best, system) => system.bidCount > best.bidCount ? system : best);

  @override
  void dispose() {
    _generation++;
    super.dispose();
  }
}

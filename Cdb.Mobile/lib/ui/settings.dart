import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Pisma do wyboru. Pliki są zmienne, więc mają w sobie wszystkie warianty: grubość bierze się z `fontWeight`, a resztę z
/// `fontVariations` - szerokość (`wdth`: Inconsolata 50-200, Kode Mono 75-125) i zaokrąglenie (`ROND` 0-100, tylko Kode Mono).
enum AppFont {
  inconsolata('Inconsolata', 'Suits Inconsolata', 0.623),
  kodeMono('Kode Mono', 'Suits KodeMono', 0.7);

  const AppFont(this.family, this.suits, this.capHeight);

  final String family;

  /// Czcionka ze znakami kolorów o wysokości wersalików tego pisma (`tool/suits_font.py`).
  final String suits;

  /// Wysokość cyfr i wielkich liter, w em (`sCapHeight` z pliku).
  final double capHeight;

  static AppFont of(BuildContext context) {
    final family = DefaultTextStyle.of(context).style.fontFamily;
    return values.firstWhere((font) => font.family == family, orElse: () => inconsolata);
  }
}

/// Wygląd wybrany pod trybikiem; pamięta go urządzenie.
class AppSettings extends ChangeNotifier {
  AppSettings(this._prefs);

  final SharedPreferences _prefs;

  static const _fontKey = 'cdb.font';
  static const _lightKey = 'cdb.light';

  AppFont get font => AppFont.values.asNameMap()[_prefs.getString(_fontKey)] ?? AppFont.inconsolata;

  set font(AppFont font) {
    _prefs.setString(_fontKey, font.name);
    notifyListeners();
  }

  bool get light => _prefs.getBool(_lightKey) ?? false;

  set light(bool light) {
    _prefs.setBool(_lightKey, light);
    notifyListeners();
  }
}

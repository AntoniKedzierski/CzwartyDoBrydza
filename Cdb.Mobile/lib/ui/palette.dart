import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Kolory aplikacji opisane rolami, a nie nazwami, żeby paletę dało się podmienić w całości. Widoki nie czytają jej wprost, tylko
/// przez `AppColors`; dodanie palety to jeden wpis w `palettes`.
class AppPalette {
  const AppPalette({
    required this.name,
    required this.swatches,
    required this.base,
    required this.tint,
    required this.primary,
    required this.primaryEnd,
    required this.strong,
    required this.soft,
    required this.accent,
    required this.text,
    required this.textSoft,
    required this.highlight,
    required this.logo,
  });

  final String name;

  /// Kolory, z których paleta powstała - tak pokazuje ją przełącznik.
  final List<Color> swatches;

  /// Tło aplikacji i kolor, którego domieszka robi z niego kolejne powierzchnie.
  final Color base;
  final Color tint;

  /// Główna akcja widoku; `primaryEnd` domyka jej gradient na dużych powierzchniach.
  final Color primary;
  final Color primaryEnd;

  /// Kolory kart, kafli i poświaty w tle: pierwszy i drugi plan.
  final Color strong;
  final Color soft;

  /// Stan: zaznaczenie, bieżące miejsce, fokus.
  final Color accent;

  final Color text;
  final Color textSoft;

  /// Nazwy i liczby, które mają się wybić ponad zwykły tekst.
  final Color highlight;

  /// Cztery kolory gradientu logo, od lewej góry.
  final List<Color> logo;
}

const _forestLogo = [Color(0xFFEFEAD8), Color(0xFFD0C9C0), Color(0xFF6D8B74), Color(0xFF5F7161)];

const palettes = [
  AppPalette(
    name: 'Forest',
    swatches: [Color(0xFF111111), Color(0xFF5F7161), Color(0xFF6D8B74), Color(0xFFD0C9C0), Color(0xFFEFEAD8), Color(0xFFF3F3F3)],
    base: Color(0xFF111111),
    tint: Color(0xFF5F7161),
    primary: Color(0xFFEFEAD8),
    primaryEnd: Color(0xFFD0C9C0),
    strong: Color(0xFF6D8B74),
    soft: Color(0xFF5F7161),
    accent: Color(0xFF8BAA92),
    text: Color(0xFFF3F3F3),
    textSoft: Color(0xFFD0C9C0),
    highlight: Color(0xFFEFEAD8),
    logo: _forestLogo,
  ),
  AppPalette(
    name: 'Vibrant',
    swatches: [Color(0xFF3EC1D3), Color(0xFFF6F7D7), Color(0xFFFF9A00), Color(0xFFFF165D)],
    base: Color(0xFF0D1417),
    tint: Color(0xFF2A6570),
    primary: Color(0xFFFF9A00),
    primaryEnd: Color(0xFFFF165D),
    strong: Color(0xFF3EC1D3),
    soft: Color(0xFFFF165D),
    accent: Color(0xFF3EC1D3),
    text: Color(0xFFF6F7D7),
    textSoft: Color(0xFFC9CDB9),
    highlight: Color(0xFFF6F7D7),
    logo: [Color(0xFFF6F7D7), Color(0xFFFF9A00), Color(0xFFFF165D), Color(0xFF3EC1D3)],
  ),
  AppPalette(
    name: 'Monument',
    swatches: [Color(0xFFF39189), Color(0xFFBB8082), Color(0xFF6E7582), Color(0xFF046582)],
    base: Color(0xFF07161C),
    tint: Color(0xFF046582),
    primary: Color(0xFFF39189),
    primaryEnd: Color(0xFFBB8082),
    strong: Color(0xFF046582),
    soft: Color(0xFF6E7582),
    accent: Color(0xFFD39A9A),
    text: Color(0xFFF3F3F3),
    textSoft: Color(0xFFC5C9D1),
    highlight: Color(0xFFF39189),
    logo: [Color(0xFFF39189), Color(0xFFBB8082), Color(0xFF6E7582), Color(0xFF046582)],
  ),
  AppPalette(
    name: 'Shrooms',
    swatches: [Color(0xFF1A120B), Color(0xFF3C2A21), Color(0xFFD5CEA3), Color(0xFFE5E5CB)],
    base: Color(0xFF1A120B),
    tint: Color(0xFF796C55),
    primary: Color(0xFFE5E5CB),
    primaryEnd: Color(0xFFD5CEA3),
    // Między brązem a piaskiem: czterem kolorom palety brakuje środka, a karta nie może zlać się z tłem.
    strong: Color(0xFF796C55),
    soft: Color(0xFF3C2A21),
    accent: Color(0xFFD5CEA3),
    text: Color(0xFFE5E5CB),
    textSoft: Color(0xFFD5CEA3),
    highlight: Color(0xFFE5E5CB),
    logo: [Color(0xFFE5E5CB), Color(0xFFD5CEA3), Color(0xFFA79D7C), Color(0xFF796C55)],
  ),
];

final activePalette = ValueNotifier(palettes.first);

const _key = 'cdb.palette';

/// Wczytuje wybór z urządzenia i zapisuje każdy następny.
Future<void> restorePalette() async {
  final prefs = await SharedPreferences.getInstance();
  final stored = prefs.getString(_key);
  activePalette.value = palettes.firstWhere((palette) => palette.name == stored, orElse: () => palettes.first);
  activePalette.addListener(() => prefs.setString(_key, activePalette.value.name));
}

/// Przerysowuje wszystko pod sobą po zmianie palety. Kolory czyta się z `AppColors` bez kontekstu, więc żaden widget sam się
/// o zmianie nie dowie - trzeba odświeżyć całe drzewo. Stan widoków przy tym zostaje.
class PaletteScope extends StatefulWidget {
  const PaletteScope({super.key, required this.builder});

  final WidgetBuilder builder;

  @override
  State<PaletteScope> createState() => _PaletteScopeState();
}

class _PaletteScopeState extends State<PaletteScope> {
  @override
  void initState() {
    super.initState();
    activePalette.addListener(_repaint);
  }

  @override
  void dispose() {
    activePalette.removeListener(_repaint);
    super.dispose();
  }

  void _repaint() {
    void refresh(Element element) {
      element.markNeedsBuild();
      element.visitChildren(refresh);
    }

    refresh(context as Element);
  }

  @override
  Widget build(BuildContext context) => widget.builder(context);
}

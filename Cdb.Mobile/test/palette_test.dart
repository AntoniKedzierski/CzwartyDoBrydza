import 'package:cdb_client/features/home/system_card.dart';
import 'package:cdb_client/ui/palette.dart';
import 'package:cdb_client/ui/theme.dart';
import 'package:cdb_client/ui/tiles.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Każda paleta, także dopisana później, musi zostawić napisy czytelne.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(() => activePalette.value = palettes.first);

  for (final palette in palettes) {
    test('${palette.name}: kontrast', () {
      activePalette.value = palette;
      void legible(String what, Color text, Color background, double least) =>
          expect(AppColors.contrast(text, background), greaterThanOrEqualTo(least), reason: what);

      for (final surface in [AppColors.surfaceBase, AppColors.surfaceRaised, AppColors.surfaceOverlay]) {
        legible('tekst', AppColors.textPrimary, surface, 7);
        legible('tekst drugorzędny', AppColors.textMuted, surface, 4.5);
        legible('stan', AppColors.accent, surface, 4.5);
      }
      legible('główna akcja', AppColors.onPrimary, AppColors.primary, 4.5);
      legible('licznik', AppColors.onAccent, AppColors.accent, 4.5);
      // Nazwa systemu zaczyna się na piątej części wysokości karty, opis tuż pod nią, przed trzecią.
      final [top, middle, _] = SystemCard.gradientColors;
      Color cardAt(double height) => Color.lerp(top, middle, height / SystemCard.gradientStops[1])!;
      legible('nazwa na karcie', AppColors.highlight, cardAt(0.2), 3);
      legible('opis na karcie', AppColors.textPrimary, cardAt(0.27), 4.5);
      for (final tone in TileTone.values) {
        if (tone.colors case [final from, final to]) {
          legible('kafel ${tone.name}', tone.foreground, Color.lerp(from, to, 0.5)!, 4.5);
          legible('ikonka kafla ${tone.name}', tone.foreground, from, 3);
        }
      }
    });
  }

  test('wybór palety zostaje na urządzeniu', () async {
    SharedPreferences.setMockInitialValues({});
    await restorePalette();
    activePalette.value = palettes.last;
    await pumpEventQueue();
    expect((await SharedPreferences.getInstance()).getString('cdb.palette'), palettes.last.name);
  });
}

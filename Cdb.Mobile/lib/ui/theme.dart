import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'palette.dart';
import 'squircle.dart';

export 'squircle.dart';

/// Role kolorów, czytane z palety, która jest akurat aktywna (`activePalette`). Dlatego to nie są stałe: `const` zamroziłby
/// paletę z chwili kompilacji.
abstract final class AppColors {
  static AppPalette get _palette => activePalette.value;

  /// Powierzchnie i ramki to tło z rosnącą domieszką koloru palety.
  static Color _surface(double tint) => Color.lerp(_palette.base, _palette.tint, tint)!;

  static Color get surfaceBase => _palette.base;
  static Color get surfaceRaised => _surface(0.13);
  static Color get surfaceOverlay => _surface(0.235);
  static Color get surfaceHover => _surface(0.36);
  static Color get borderSubtle => _surface(0.38);
  static Color get borderStrong => _surface(0.66);

  static Color get textPrimary => _palette.text;
  static Color get textSoft => _palette.textSoft;
  static Color get textMuted => Color.lerp(_palette.base, _palette.textSoft, 0.8)!;
  static Color get highlight => _palette.highlight;

  /// Najmocniejsza rzecz na ekranie, zarezerwowana dla jednej głównej akcji widoku.
  static Color get primary => _palette.primary;
  static Color get primaryEnd => _palette.primaryEnd;
  static Color get onPrimary => _palette.base;

  /// Kolory kart, kafli i poświaty w tle.
  static Color get strong => _palette.strong;
  static Color get soft => _palette.soft;

  /// Stan: zaznaczenie, bieżące miejsce, fokus.
  static Color get accent => _palette.accent;
  static Color get accentSoft => accent.withValues(alpha: 0.17);
  static Color get accentGlow => accent.withValues(alpha: 0.34);
  static Color get accentBright => Color.lerp(accent, Colors.white, 0.35)!;
  static Color get onAccent => _palette.base;

  /// Kolor ściemniony do tła. Jasny gaśnie słabiej, żeby został sobą.
  static Color deepen(Color color) => Color.lerp(color, _palette.base, color.computeLuminance() > 0.25 ? 0.25 : 0.6)!;

  /// Kolor ściemniony tylko o tyle, żeby dało się na nim czytać jasny tekst. Ciemnego nie rusza.
  static Color behindText(Color color) {
    var result = color;
    for (var step = 1; step <= 20 && contrast(textPrimary, result) < 3; step++) {
      result = Color.lerp(color, _palette.base, step / 20)!;
    }
    return result;
  }

  /// Czytelny napis na danym kolorze: ciemny albo jasny, zależnie od tego, który bardziej się odcina.
  static Color on(Color color) => contrast(_palette.text, color) >= contrast(_palette.base, color) ? _palette.text : _palette.base;

  /// Kontrast według WCAG: od 1 do 21.
  static double contrast(Color a, Color b) {
    final (first, second) = (a.computeLuminance(), b.computeLuminance());
    return (math.max(first, second) + 0.05) / (math.min(first, second) + 0.05);
  }

  static const amberFlame = Color(0xFFFFB515);
  static const danger = Color(0xFFFF5757);
  static const dangerSoft = Color(0x26FF5757);
  static const warning = Color(0xFFFFB515);

  static const clubs = Color(0xFF17C964);
  static const diamonds = Color(0xFFFF9E28);
  static const hearts = Color(0xFFFF5757);
  static const spades = Color(0xFF6190FF);
  static const noTrump = Color(0xFFF07AF0);
}

/// Krój całej aplikacji. Jego cyfry mają różne szerokości, a kolumny liczą na równe, więc cechy idą zawsze razem z nazwą.
const appFont = 'Plus Jakarta Sans';
const appFontFeatures = [FontFeature.tabularFigures()];

/// Skala pisma. Na telefonie o stopień wyżej niż w przeglądarce: tekst ciągły ma 16 px, żeby dało się go czytać z ręki.
abstract final class AppText {
  /// Wyłącznie podpisy zakładek w shellu - jak w pasku iOS.
  static const xxs = 11.0;
  static const xs = 13.0;
  static const sm = 14.0;
  static const base = 16.0;
  static const lg = 18.0;
  static const xl = 24.0;
  static const xxl = 30.0;
}

/// Odstępy w rytmie 4 px.
abstract final class Space {
  static const s1 = 4.0;
  static const s2 = 8.0;
  static const s3 = 12.0;
  static const s4 = 16.0;
  static const s5 = 24.0;
  static const s6 = 32.0;
}

abstract final class Radii {
  static const xs = 6.0;
  static const sm = 12.0;
  static const md = 16.0;
  static const lg = 22.0;
  static const xl = 30.0;
}

abstract final class Motion {
  static const fast = Duration(milliseconds: 120);
  static const normal = Duration(milliseconds: 200);
  static const slow = Duration(milliseconds: 320);
  static const easeOut = Cubic(0.22, 1, 0.36, 1);

  /// Powrót po dotknięciu: lekko przestrzelony, jak sprężyna.
  static const spring = Cubic(0.34, 1.7, 0.5, 1);
}

/// Trzy rozmiary przycisku i żadnego czwartego (DESIGN.md, rozdz. 2), dostrojone do palca: każdy cel ma co najmniej 40 px.
enum ButtonSize {
  /// Główne akcje ekranu startowego.
  large(56, AppText.lg, 22),

  /// Nagłówek shella, paski narzędzi, strony, karty.
  normal(44, AppText.sm, 18),

  /// Wszystko w arkuszach, oknach i wiersze paginacji.
  small(40, AppText.xs, 16);

  const ButtonSize(this.height, this.fontSize, this.iconSize);

  final double height;
  final double fontSize;
  final double iconSize;

  double get padding => switch (this) {
    ButtonSize.large => 20,
    ButtonSize.normal => 14,
    ButtonSize.small => 12,
  };

  double get gap => 8;

  double get radius => this == ButtonSize.large ? Radii.lg : Radii.sm;
}

ThemeData buildTheme() {
  final scheme = ColorScheme.dark(
    primary: AppColors.accent,
    onPrimary: AppColors.onAccent,
    secondary: AppColors.accentBright,
    surface: AppColors.surfaceRaised,
    onSurface: AppColors.textPrimary,
    error: AppColors.danger,
    outline: AppColors.borderStrong,
    outlineVariant: AppColors.borderSubtle,
  );

  final base = ThemeData(useMaterial3: true, colorScheme: scheme, fontFamily: appFont, brightness: Brightness.dark);

  return base.copyWith(
    scaffoldBackgroundColor: AppColors.surfaceBase,
    canvasColor: AppColors.surfaceBase,
    dividerColor: AppColors.borderSubtle,
    textTheme: base.textTheme.apply(bodyColor: AppColors.textPrimary, displayColor: AppColors.textPrimary, fontFamily: appFont, fontFeatures: appFontFeatures),
    textSelectionTheme: TextSelectionThemeData(cursorColor: AppColors.accent, selectionColor: AppColors.accentGlow, selectionHandleColor: AppColors.accent),
    appBarTheme: AppBarTheme(
      backgroundColor: AppColors.surfaceRaised,
      foregroundColor: AppColors.textPrimary,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleSpacing: 0,
    ),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(shape: squircle(Radii.sm))),
    iconButtonTheme: IconButtonThemeData(style: IconButton.styleFrom(shape: squircle(Radii.sm))),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: AppColors.surfaceOverlay,
      modalBackgroundColor: AppColors.surfaceOverlay,
      showDragHandle: true,
      dragHandleColor: AppColors.borderStrong,
      shape: const RoundedSuperellipseBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.xl))),
    ),
    dialogTheme: DialogThemeData(backgroundColor: AppColors.surfaceOverlay, shape: squircle(Radii.xl)),
    snackBarTheme: SnackBarThemeData(
      shape: squircle(Radii.md),
      backgroundColor: AppColors.surfaceOverlay,
      contentTextStyle: TextStyle(color: AppColors.textPrimary, fontSize: AppText.sm, height: 1.2, fontFamily: appFont, fontFeatures: appFontFeatures),
      behavior: SnackBarBehavior.floating,
    ),
    tooltipTheme: TooltipThemeData(
      decoration: squircleBox(color: AppColors.surfaceOverlay, radius: Radii.sm),
      textStyle: TextStyle(color: AppColors.textPrimary, fontSize: AppText.xs, height: 1.2, fontFamily: appFont, fontFeatures: appFontFeatures),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: AppColors.accent),
    scrollbarTheme: ScrollbarThemeData(thumbColor: WidgetStateProperty.all(AppColors.borderStrong)),
  );
}

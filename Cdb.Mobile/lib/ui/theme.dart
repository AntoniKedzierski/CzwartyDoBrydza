import 'package:material_ui/material_ui.dart';

/// Paleta przeniesiona 1:1 z `theme.css` klienta webowego.
abstract final class AppColors {
  static const surfaceBase = Color(0xFF131313);
  static const surfaceRaised = Color(0xFF1E1E1E);
  static const surfaceOverlay = Color(0xFF242424);
  static const surfaceHover = Color(0xFF2B2B2B);
  static const borderSubtle = Color(0xFF2E2E2E);
  static const borderStrong = Color(0xFF3D3D3D);
  static const textPrimary = Color(0xFFE6EFEE);
  static const textMuted = Color(0xFF9AA3A2);

  static const accent = Color(0xFF4FBAB4);
  static const accentSoft = Color(0x244FBAB4);
  static const accentGlow = Color(0x4D4FBAB4);
  static const pearlAqua = Color(0xFF9BD2CF);
  static const onAccent = Color(0xFF0E1C1B);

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
  static const sm = 6.0;
  static const md = 10.0;
  static const lg = 16.0;
}

abstract final class Motion {
  static const fast = Duration(milliseconds: 120);
  static const normal = Duration(milliseconds: 200);
  static const slow = Duration(milliseconds: 320);
  static const easeOut = Cubic(0.22, 1, 0.36, 1);
}

/// Trzy rozmiary przycisku i żadnego czwartego (DESIGN.md, rozdz. 2), dostrojone do palca: każdy cel ma co najmniej 40 px.
enum ButtonSize {
  /// Nagłówek aplikacji i szuflada.
  large(48, AppText.base, 20),

  /// Paski narzędzi, strony, karty.
  normal(44, AppText.sm, 18),

  /// Wszystko w arkuszach, oknach i wiersze paginacji.
  small(40, AppText.xs, 16);

  const ButtonSize(this.height, this.fontSize, this.iconSize);

  final double height;
  final double fontSize;
  final double iconSize;

  double get padding => switch (this) {
    ButtonSize.large => 16,
    ButtonSize.normal => 14,
    ButtonSize.small => 12,
  };

  double get gap => 8;
}

ThemeData buildTheme() {
  const scheme = ColorScheme.dark(
    primary: AppColors.accent,
    onPrimary: AppColors.onAccent,
    secondary: AppColors.pearlAqua,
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
    textTheme: base.textTheme.apply(
      bodyColor: AppColors.textPrimary,
      displayColor: AppColors.textPrimary,
      fontFamily: appFont,
      fontFeatures: appFontFeatures,
    ),
    textSelectionTheme: const TextSelectionThemeData(
      cursorColor: AppColors.accent,
      selectionColor: AppColors.accentGlow,
      selectionHandleColor: AppColors.accent,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.surfaceRaised,
      foregroundColor: AppColors.textPrimary,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleSpacing: 0,
    ),
    drawerTheme: const DrawerThemeData(backgroundColor: AppColors.surfaceRaised),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: AppColors.surfaceOverlay,
      modalBackgroundColor: AppColors.surfaceOverlay,
      showDragHandle: true,
      dragHandleColor: AppColors.borderStrong,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.lg))),
    ),
    dialogTheme: const DialogThemeData(
      backgroundColor: AppColors.surfaceOverlay,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(Radii.lg))),
    ),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: AppColors.surfaceOverlay,
      contentTextStyle: TextStyle(color: AppColors.textPrimary, fontSize: AppText.sm, height: 1.2, fontFamily: appFont, fontFeatures: appFontFeatures),
      behavior: SnackBarBehavior.floating,
    ),
    tooltipTheme: const TooltipThemeData(
      decoration: BoxDecoration(color: AppColors.surfaceOverlay, borderRadius: BorderRadius.all(Radius.circular(Radii.sm))),
      textStyle: TextStyle(color: AppColors.textPrimary, fontSize: AppText.xs, height: 1.2, fontFamily: appFont, fontFeatures: appFontFeatures),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: AppColors.accent),
    scrollbarTheme: ScrollbarThemeData(thumbColor: WidgetStateProperty.all(AppColors.borderStrong)),
  );
}

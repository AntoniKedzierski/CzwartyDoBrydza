import 'package:material_ui/material_ui.dart';

import 'settings.dart';

/// Cała paleta: czerń, biel i kolory kart. Która z dwóch pierwszych jest tłem, a która tuszem, mówi motyw - widoki pytają o
/// `AppColors.paper` i `AppColors.ink`.
abstract final class AppColors {
  static const black = Color(0xFF060606);
  static const white = Color(0xFFFAFAFA);

  static const clubs = Color(0xFF05C95A);
  static const diamonds = Color(0xFFFF9412);
  static const hearts = Color(0xFFFF4646);
  static const spades = Color(0xFF5185FF);
  static const noTrump = Color(0xFFF06EF0);

  static Color paper(BuildContext context) => Theme.of(context).colorScheme.surface;
  static Color ink(BuildContext context) => Theme.of(context).colorScheme.onSurface;
}

BorderSide appLine(BuildContext context) => BorderSide(color: AppColors.ink(context));

/// Krój wybiera się w ustawieniach (`AppFont`). Tekst bez stylu ma `small`; rozmiary liczbowe są dla znaków kolorów, które rysuje się przy piśmie.
abstract final class AppText {
  static const small = 16.0;
  static const base = 18.0;

  static const strong = TextStyle(fontWeight: FontWeight.bold);
  static const heading = TextStyle(fontSize: base, fontWeight: FontWeight.bold);
  static const title = TextStyle(fontSize: 24, fontWeight: FontWeight.bold);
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

/// Układ ekranu startowego jako części jego wysokości, więc na każdym ekranie wygląda tak samo. Wzorem jest 2400 px przy gęstości 2,625.
abstract final class ScreenParts {
  static const _model = 2400 / 2.625;

  /// Zakładki dolnego paska i odstęp nad i pod nimi.
  static const tabs = 78 / _model;
  static const tabsGap = 28 / _model;

  /// Pusta przestrzeń od przycisków do zakładek i taka sama od nagłówka do karty.
  static const space = 0.13;
}

enum ButtonSize {
  /// Główne akcje ekranu startowego.
  large(height: 62, text: 21, icon: 25, padding: 17, gap: 11),
  normal(height: 44),

  /// Wszystko w arkuszach i oknach oraz numery stron.
  small(height: 40);

  const ButtonSize({required this.height, this.text = AppText.small, this.icon = 18, this.padding = 12, this.gap = 8});

  final double height;
  final double text;
  final double icon;
  final double padding;
  final double gap;

  /// Ikonka przycisku bez ramki.
  static const bareIcon = 24.0;
}

ThemeData buildTheme({required AppFont font, required bool light}) {
  final (paper, ink) = light ? (AppColors.white, AppColors.black) : (AppColors.black, AppColors.white);
  final frame = Border.all(color: ink);
  final base = ThemeData(
    fontFamily: font.family,
    fontFamilyFallback: [font.suits],
    colorScheme: ColorScheme(
      brightness: light ? Brightness.light : Brightness.dark,
      primary: ink,
      onPrimary: paper,
      secondary: ink,
      onSecondary: paper,
      error: ink,
      onError: paper,
      surface: paper,
      onSurface: ink,
    ),
  );

  return base.copyWith(
    // `bodyMedium` to styl tekstu bez stylu - bez tego zostałby przy 14 px Materiala.
    textTheme: base.textTheme.copyWith(bodyMedium: base.textTheme.bodyMedium?.copyWith(fontSize: AppText.small)).apply(bodyColor: ink, displayColor: ink),
    pageTransitionsTheme: PageTransitionsTheme(builders: {for (final platform in TargetPlatform.values) platform: const _NoTransition()}),
    dividerTheme: DividerThemeData(color: ink, space: 1, thickness: 1),
    textSelectionTheme: TextSelectionThemeData(cursorColor: ink, selectionColor: ink.withValues(alpha: 0.4), selectionHandleColor: ink),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: paper, elevation: 0, modalElevation: 0, shape: frame),
    dialogTheme: DialogThemeData(backgroundColor: paper, elevation: 0, shape: frame),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(color: paper, border: frame),
      textStyle: TextStyle(color: ink, fontSize: AppText.small, fontFamily: font.family, fontFamilyFallback: [font.suits]),
    ),
    scrollbarTheme: ScrollbarThemeData(thumbColor: WidgetStateProperty.all(ink), radius: Radius.zero),
  );
}

class _NoTransition extends PageTransitionsBuilder {
  const _NoTransition();

  @override
  Duration get transitionDuration => Duration.zero;

  @override
  Duration get reverseTransitionDuration => Duration.zero;

  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) =>
      child;
}

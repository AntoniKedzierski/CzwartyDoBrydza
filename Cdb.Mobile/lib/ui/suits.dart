import 'dart:math' as math;

import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Znaki kolorów rysowane, a nie pisane - `♠ ♥ ♦ ♣` z czcionki systemowej bywają podmieniane na kolorowe emoji.
///
/// Każdy znak ma dokładnie wysokość cyfry, przy której stoi, i leży na tej samej linii pisma. W tekście wszystkie zajmują też tyle
/// samo miejsca w poziomie: rysunek jest dosunięty do lewej, a z prawej zostaje mu tyle powietrza, ile brakuje do najszerszego.

/// Wysokość cyfr i wielkich liter kroju `appFont`, w em (`sCapHeight` z pliku czcionki).
const _capHeight = 0.745;

const _letter = 'fill="none" stroke="currentColor" stroke-width="2.9" stroke-linecap="round" stroke-linejoin="round"';
const _noTrumpLetter = 'fill="none" stroke="currentColor" stroke-width="2.35" stroke-linecap="round" stroke-linejoin="round"';

/// Rysunek przycięty do tuszu, bez żadnego marginesu.
class _Glyph {
  const _Glyph(this.x, this.y, this.width, this.height, this.body);

  final double x;
  final double y;
  final double width;
  final double height;
  final String body;

  double get aspect => width / height;

  String get svg => '<svg xmlns="http://www.w3.org/2000/svg" viewBox="$x $y $width $height">$body</svg>';
}

const _glyphs = <String, _Glyph>{
  'Spades': _Glyph(
    4,
    2.2,
    16,
    19.6,
    '<path fill="currentColor" d="M12 2.2c-1.9 2.3-8 7.1-8 11.5 0 2.7 2 4.6 4.4 4.6 1.2 0 2.2-.5 2.9-1.3-.2 1.9-.9 3.6-2.4 4.8h6.2c-1.5-1.2-2.2-2.9-2.4-4.8.7.8 1.7 1.3 2.9 1.3 2.4 0 4.4-1.9 4.4-4.6 0-4.4-6.1-9.2-8-11.5Z"/>',
  ),
  'Hearts': _Glyph(
    2.6,
    3.9,
    18.8,
    17.7,
    '<path fill="currentColor" d="M12 21.6C9.4 19.4 2.6 14.3 2.6 9.2 2.6 6.1 4.9 3.9 7.6 3.9c1.9 0 3.5 1.1 4.4 2.8.9-1.7 2.5-2.8 4.4-2.8 2.7 0 5 2.2 5 5.3 0 5.1-6.8 10.2-9.4 12.4Z"/>',
  ),
  'Diamonds': _Glyph(3.6, 2.2, 16.8, 19.6, '<path fill="currentColor" d="M12 2.2 20.4 12 12 21.8 3.6 12 12 2.2Z"/>'),
  'Clubs': _Glyph(
    2.7,
    3.3,
    18.6,
    18.5,
    '<circle cx="12" cy="7.6" r="4.3" fill="currentColor"/><circle cx="7" cy="14.2" r="4.3" fill="currentColor"/>'
    '<circle cx="17" cy="14.2" r="4.3" fill="currentColor"/><path fill="currentColor" d="M10.3 10.4c.35 4.7-.45 8.2-2.05 11.4h7.5c-1.6-3.2-2.4-6.7-2.05-11.4z"/>',
  ),
  'NoTrump': _Glyph(2.025, 3.825, 18.75, 16.35, '<path d="M3.2 19V5l6.6 14V5" $_noTrumpLetter/><path d="M12.4 5.4h7.2M16 5.4V19" $_noTrumpLetter/>'),
};

final _widest = _glyphs.values.map((glyph) => glyph.aspect).reduce(math.max);

const _doubleSvg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path d="M6.4 5.4 17.6 18.6M17.6 5.4 6.4 18.6" $_letter/></svg>';
const _redoubleSvg =
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 30 24"><path d="M2.6 5.4 12.4 18.6M12.4 5.4 2.6 18.6" $_letter/><path d="M17.6 5.4 27.4 18.6M27.4 5.4 17.6 18.6" $_letter/></svg>';

const suitNames = {'Clubs': 'trefl', 'Diamonds': 'karo', 'Hearts': 'kier', 'Spades': 'pik', 'NoTrump': 'bez atu', 'NoColor': ''};

Color suitColor(String? color) => switch (color) {
  'Clubs' => AppColors.clubs,
  'Diamonds' => AppColors.diamonds,
  'Hearts' => AppColors.hearts,
  'Spades' => AppColors.spades,
  'NoTrump' => AppColors.noTrump,
  _ => AppColors.textPrimary,
};

/// Jeden znak koloru przy piśmie wielkości [size]. Bez [inText] ma szerokość samego rysunku, więc daje się wyśrodkować.
class SuitMark extends StatelessWidget {
  const SuitMark(this.suit, {super.key, required this.size, this.color, this.inText = false});

  final String suit;
  final double size;
  final Color? color;
  final bool inText;

  @override
  Widget build(BuildContext context) {
    final glyph = _glyphs[suit];
    if (glyph == null) {
      return const SizedBox.shrink();
    }
    final height = size * _capHeight;

    return Semantics(
      label: suitNames[suit],
      child: SizedBox(
        width: height * (inText ? _widest : glyph.aspect),
        height: height,
        child: SvgPicture.string(
          glyph.svg,
          alignment: Alignment.centerLeft,
          theme: SvgTheme(currentColor: color ?? suitColor(suit)),
        ),
      ),
    );
  }
}

class CallMark extends StatelessWidget {
  const CallMark({super.key, required this.redouble, required this.size, this.color});

  final bool redouble;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final tint = color ?? DefaultTextStyle.of(context).style.color ?? AppColors.textPrimary;
    return Semantics(
      label: redouble ? 'rekontra' : 'kontra',
      child: SvgPicture.string(
        redouble ? _redoubleSvg : _doubleSvg,
        width: redouble ? size * 30 / 24 : size,
        height: size,
        theme: SvgTheme(currentColor: tint),
      ),
    );
  }
}

/// Znak koloru jako kawałek wiersza tekstu: stoi na linii pisma jak litera.
InlineSpan suitSpan(String suit, double fontSize, {Color? color}) => WidgetSpan(
  alignment: PlaceholderAlignment.aboveBaseline,
  baseline: TextBaseline.alphabetic,
  child: SuitMark(suit, size: fontSize, color: color, inText: true),
);

/// Kontra i rekontra: wyśrodkowane na wierszu, bo to napis, a nie pip.
InlineSpan callSpan(bool redouble, double fontSize, {Color? color}) => WidgetSpan(
  alignment: PlaceholderAlignment.middle,
  child: CallMark(redouble: redouble, size: fontSize, color: color),
);

import 'dart:math' as math;

import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import 'settings.dart';
import 'theme.dart';

/// Znaki kolorów to litery czcionki złożonej z naszych rysunków (`assets/suits`, `tool/suits_font.py`), po jednej na każde pismo.
/// Stoją więc na linii pisma i mają wysokość wersalików tak samo jak tekst dookoła. Kody są prywatne, bo pod `♠ ♥ ♦ ♣` pismo albo
/// telefon mają własne znaki, także kolorowe emoji.
const _suits = <String, ({String letter, double width, Color color})>{
  'Clubs': (letter: '\uE001', width: 1.06, color: AppColors.clubs),
  'Diamonds': (letter: '\uE002', width: 0.84, color: AppColors.diamonds),
  'Hearts': (letter: '\uE003', width: 1.04, color: AppColors.hearts),
  'Spades': (letter: '\uE004', width: 1, color: AppColors.spades),
  'NoTrump': (letter: '\uE005', width: 1.14, color: AppColors.noTrump),
};

final _widest = _suits.values.map((suit) => suit.width).reduce(math.max);

/// Czcionka ma jeden krój, więc pogrubienie i kursywa byłyby domalowane. Wiersza nie podnosi: znak nie jest wyższy od wersalika.
TextStyle _markStyle(String suit, double size, double height) =>
    TextStyle(fontSize: size, height: height, color: _suits[suit]!.color, fontWeight: FontWeight.normal, fontStyle: FontStyle.normal, letterSpacing: 0);

const _letter = 'fill="none" stroke="currentColor" stroke-width="2.9" stroke-linecap="round" stroke-linejoin="round"';

const _doubleSvg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path d="M6.4 5.4 17.6 18.6M17.6 5.4 6.4 18.6" $_letter/></svg>';
const _redoubleSvg =
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 30 24"><path d="M2.6 5.4 12.4 18.6M12.4 5.4 2.6 18.6" $_letter/><path d="M17.6 5.4 27.4 18.6M27.4 5.4 17.6 18.6" $_letter/></svg>';

const suitNames = {'Clubs': 'trefl', 'Diamonds': 'karo', 'Hearts': 'kier', 'Spades': 'pik', 'NoTrump': 'bez atu', 'NoColor': ''};

/// Jeden znak koloru poza tekstem: zajmuje tyle, co sam rysunek, więc daje się wyśrodkować.
class SuitMark extends StatelessWidget {
  const SuitMark(this.suit, {super.key, required this.size});

  final String suit;
  final double size;

  @override
  Widget build(BuildContext context) =>
      Text(_suits[suit]!.letter, semanticsLabel: suitNames[suit], style: _markStyle(suit, size, AppFont.of(context).capHeight));
}

class CallMark extends StatelessWidget {
  const CallMark({super.key, required this.redouble, required this.size});

  final bool redouble;
  final double size;

  @override
  Widget build(BuildContext context) {
    final tint = DefaultTextStyle.of(context).style.color ?? AppColors.ink(context);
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

/// Znak koloru jako litera w wierszu tekstu.
InlineSpan suitSpan(String suit, double fontSize) =>
    _suits.containsKey(suit) ? TextSpan(text: _suits[suit]!.letter, semanticsLabel: suitNames[suit], style: _markStyle(suit, fontSize, 0.8)) : const TextSpan();

/// Znak na początku wiersza w kolumnie: to, co za nim, zaczyna się wszędzie w tym samym miejscu, choć znaki mają różną szerokość.
List<InlineSpan> suitColumnSpans(BuildContext context, String suit, double fontSize) => [
  suitSpan(suit, fontSize),
  WidgetSpan(child: SizedBox(width: fontSize * (0.4 + AppFont.of(context).capHeight * (_widest - _suits[suit]!.width)))),
];

/// Kontra i rekontra: wyśrodkowane na wierszu, bo to napis, a nie pip.
InlineSpan callSpan(bool redouble, double fontSize) => WidgetSpan(
  alignment: PlaceholderAlignment.middle,
  child: CallMark(redouble: redouble, size: fontSize),
);

const _suitsByCharacter = {
  '♣': 'Clubs', '♧': 'Clubs', '♦': 'Diamonds', '♢': 'Diamonds', '♥': 'Hearts', '♡': 'Hearts', '♠': 'Spades', '♤': 'Spades', //
};
final _character = RegExp('[${_suitsByCharacter.keys.join()}]');

/// Znak z ewentualnym dopiskiem „jako emoji" albo `NT` tuż za wysokością odzywki.
final _inText = RegExp('${_character.pattern}\uFE0F?|(?<=(?<!\\d)[1-7])NT\\b');

/// Tekst z naszymi znakami zamiast tych z czcionki: etykieta z serwera (`4♥ N`) albo coś, co wpisał człowiek. W polu do pisania
/// ([editable]) zamiana musi być znak za znak, inaczej kursor stanąłby nie tam, gdzie trzeba.
List<InlineSpan> labelSpans(String label, double fontSize, {bool editable = false}) {
  final spans = <InlineSpan>[];
  label.splitMapJoin(
    editable ? _character : _inText,
    onMatch: (match) {
      spans.add(suitSpan(_suitsByCharacter[match[0]![0]] ?? 'NoTrump', fontSize));
      return '';
    },
    onNonMatch: (text) {
      if (text.isNotEmpty) {
        spans.add(TextSpan(text: text));
      }
      return '';
    },
  );
  return spans;
}

/// `Text` dla wszystkiego, w czym mogą stać znaki kolorów: nazw, opisów, komunikatów z serwera.
class SuitedText extends StatelessWidget {
  const SuitedText(this.text, {super.key, this.style, this.maxLines, this.overflow, this.softWrap, this.textAlign});

  final String text;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;
  final bool? softWrap;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    if (!_inText.hasMatch(text)) {
      return Text(text, style: style, maxLines: maxLines, overflow: overflow, softWrap: softWrap, textAlign: textAlign);
    }
    final size = style?.fontSize ?? DefaultTextStyle.of(context).style.fontSize ?? AppText.small;
    return Text.rich(
      TextSpan(children: labelSpans(text, size)),
      style: style,
      maxLines: maxLines,
      overflow: overflow,
      softWrap: softWrap,
      textAlign: textAlign,
    );
  }
}

/// Treść pola tekstowego z naszymi znakami kolorów.
class SuitedController extends TextEditingController {
  SuitedController({super.text});

  @override
  TextSpan buildTextSpan({required BuildContext context, TextStyle? style, required bool withComposing}) {
    final composing = withComposing && value.isComposingRangeValid && !value.composing.isCollapsed;
    return composing || !_character.hasMatch(text)
        ? super.buildTextSpan(context: context, style: style, withComposing: withComposing)
        : TextSpan(style: style, children: labelSpans(text, style?.fontSize ?? AppText.small, editable: true));
  }
}

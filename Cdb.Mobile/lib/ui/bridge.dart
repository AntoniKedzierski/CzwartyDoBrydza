import 'package:material_ui/material_ui.dart';

import '../core/models.dart';
import 'controls.dart';
import 'suits.dart';
import 'theme.dart';

/// Jedna odzywka jako kawałki wiersza: wysokość i znak, kontra, rekontra albo pas. Jedyne miejsce, w którym odzywka jest
/// rysowana - drzewko, licytacja, bidding box i listy pokazują dokładnie ten sam rysunek.
List<InlineSpan> bidSpans({String? type, String? color, int? value, String? label, required double fontSize, Color? textColor}) {
  final style = TextStyle(fontSize: fontSize, color: textColor, fontFeatures: const [FontFeature.tabularFigures()]);

  if (type == 'Double' || type == 'Redouble') {
    return [callSpan(type == 'Redouble', fontSize, color: textColor)];
  }
  if (type != null && type != 'Submit') {
    return [TextSpan(text: label ?? 'Pas', style: style)];
  }

  return [
    TextSpan(text: value?.toString() ?? '', style: style),
    if (value != null) WidgetSpan(child: SizedBox(width: fontSize * 0.14)),
    suitSpan(color ?? 'NoColor', fontSize),
  ];
}

/// Gotowa etykieta z serwera (`4♥ N`) z naszymi znakami zamiast tych z czcionki systemu.
List<InlineSpan> labelSpans(String label, double fontSize) {
  final spans = <InlineSpan>[];
  label.splitMapJoin(
    _suitCharacter,
    onMatch: (match) {
      spans.add(suitSpan(_suitsByCharacter[match[0]]!, fontSize));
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

const _suitsByCharacter = {'♣': 'Clubs', '♦': 'Diamonds', '♥': 'Hearts', '♠': 'Spades'};
final _suitCharacter = RegExp('[♣♦♥♠]');

/// Tekst wpisany przez człowieka, w którym mogą stać znaki kolorów.
class SuitedText extends StatelessWidget {
  const SuitedText(this.text, {super.key, required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) =>
      _suitCharacter.hasMatch(text) ? Text.rich(TextSpan(style: style, children: labelSpans(text, style.fontSize!))) : Text(text, style: style);
}

/// Odzywka jako samodzielny kawałek tekstu.
class BidText extends StatelessWidget {
  const BidText({super.key, this.type, this.color, this.value, this.label, this.fontSize, this.textColor, this.bold = false});

  final String? type;
  final String? color;
  final int? value;
  final String? label;
  final double? fontSize;
  final Color? textColor;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final style = DefaultTextStyle.of(context).style;
    final size = fontSize ?? style.fontSize ?? AppText.base;
    return Text.rich(
      TextSpan(
        style: bold ? const TextStyle(fontWeight: FontWeight.w700) : null,
        children: bidSpans(type: type, color: color, value: value, label: label, fontSize: size, textColor: textColor),
      ),
      maxLines: 1,
      softWrap: false,
    );
  }
}

/// Kontrakt, w którym rozdanie stanęło - rysowany jak odzywka, z kontrą albo rekontrą.
List<InlineSpan> contractSpans(SimulationContract contract, double fontSize, {Color? textColor}) {
  if (contract.passed) {
    return [TextSpan(text: contract.label)];
  }
  return [
    ...bidSpans(color: contract.color, value: contract.value, fontSize: fontSize, textColor: textColor),
    if (contract.isRedoubled) callSpan(true, fontSize, color: textColor) else if (contract.isDoubled) callSpan(false, fontSize, color: textColor),
  ];
}

/// Płytka kontraktu: rysunek kontraktu i miejsce, które go gra.
class ContractChip extends StatelessWidget {
  const ContractChip({super.key, required this.contract, this.declarer});

  final SimulationContract contract;
  final String? declarer;

  @override
  Widget build(BuildContext context) {
    final color = contract.passed ? AppColors.textMuted : AppColors.accent;
    return Pill(
      passed: contract.passed,
      child: Text.rich(
        TextSpan(
          style: TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w700, color: color),
          children: [
            ...contractSpans(contract, AppText.sm, textColor: color),
            if (declarer != null) TextSpan(text: ' $declarer'),
          ],
        ),
        maxLines: 1,
        softWrap: false,
      ),
    );
  }
}

/// Pigułka w kolorze akcentu - kontrakt i wszystko, co ma wyglądać jak on (DESIGN.md: „identyczne z kontraktem").
class Pill extends StatelessWidget {
  const Pill({super.key, required this.child, this.passed = false, this.onTap, this.failed = false});

  final Widget child;
  final bool passed;
  final bool failed;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final background = failed ? AppColors.dangerSoft : (passed ? AppColors.surfaceHover : AppColors.accentSoft);
    return Material(
      color: background,
      shape: squircle(Radii.md),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: BoxConstraints(minHeight: onTap == null ? 32 : 44),
          padding: const EdgeInsets.symmetric(horizontal: Space.s3),
          alignment: Alignment.center,
          child: DefaultTextStyle.merge(
            style: TextStyle(
              fontSize: AppText.sm,
              fontWeight: FontWeight.w700,
              color: failed ? AppColors.danger : (passed ? AppColors.textMuted : AppColors.accent),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

const _vulnerabilityLabels = {'None': 'nikt', 'NorthSouth': 'NS', 'EastWest': 'EW', 'Both': 'NS i EW'};

/// Kto jest po partii, krótko - czytane obok rozdającego.
String vulnerabilityLabel(String vulnerability) => _vulnerabilityLabels[vulnerability] ?? vulnerability;

/// Jedna ręka: cztery wiersze kolorów, punkty i rozkład.
class HandView extends StatelessWidget {
  const HandView({super.key, required this.hand, this.large = false});

  final SimulationHand hand;

  /// Ręka gracza przy stole - większa, bo to ją się czyta przy każdej odzywce.
  final bool large;

  @override
  Widget build(BuildContext context) {
    final cardSize = large ? AppText.lg : AppText.sm;
    final cards = hand.cards;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          spacing: Space.s2,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              positionLabels[hand.position] ?? hand.position,
              style: TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w900, color: AppColors.accent),
            ),
            Tooltip(
              message: 'Punkty honorowe / punkty w grze bezatutowej',
              child: Text(
                '${hand.points} PC · ${hand.pointsNt} NT',
                style: TextStyle(fontSize: AppText.xs, color: AppColors.textMuted),
              ),
            ),
            Text(
              '${hand.spades}-${hand.hearts}-${hand.diamonds}-${hand.clubs}',
              style: TextStyle(fontSize: AppText.xs, color: AppColors.textMuted),
            ),
          ],
        ),
        const SizedBox(height: Space.s1),
        for (final color in cardColors.reversed)
          Text.rich(
            TextSpan(
              style: TextStyle(fontSize: cardSize, color: AppColors.textPrimary, height: 1.45, fontFeatures: const [FontFeature.tabularFigures()]),
              children: [
                suitSpan(color, cardSize),
                const TextSpan(text: '  '),
                TextSpan(text: _cardsOf(cards, color)),
              ],
            ),
          ),
      ],
    );
  }

  static String _cardsOf(List<SimulationCard> cards, String color) {
    final inSuit = cards.where((card) => card.color == color).toList()
      ..sort((left, right) => cardValues.indexOf(right.value).compareTo(cardValues.indexOf(left.value)));
    return inSuit.isEmpty ? '—' : inSuit.map((card) => cardValueLabel(card.value)).join(' ');
  }
}

/// Cztery ręce dwa na dwa, na każdej szerokości: to, jak karty leżą naprzeciw siebie, jest tym, po co się na rozdanie patrzy.
class DealHands extends StatelessWidget {
  const DealHands({super.key, required this.hands});

  final List<SimulationHand> hands;

  @override
  Widget build(BuildContext context) {
    final bySeat = {for (final hand in hands) hand.position: hand};
    Widget cell(String position) => bySeat[position] == null ? const SizedBox.shrink() : HandView(hand: bySeat[position]!);

    return Column(
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: cell('North')),
            const SizedBox(width: Space.s3),
            Expanded(child: cell('East')),
          ],
        ),
        const SizedBox(height: Space.s3),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: cell('South')),
            const SizedBox(width: Space.s3),
            Expanded(child: cell('West')),
          ],
        ),
      ],
    );
  }
}

/// Licytacja jako tabela czterech kolumn, zaczynając pod rozdającym.
class AuctionTable extends StatelessWidget {
  const AuctionTable({super.key, required this.bidding, required this.dealer, this.explain = true, this.flagOffSystem = true, this.awaiting});

  final List<SimulationBid> bidding;
  final String dealer;

  /// Czy odzywkę można stuknąć, żeby zobaczyć, co znaczyła. Wyłączone, dopóki licytacja toczy się w ciemno.
  final bool explain;

  /// Czy odzywki spoza systemu są oznaczane. Wyłączone na żywo, gdzie zdradzałoby to odpowiedź.
  final bool flagOffSystem;

  /// Miejsce, które jeszcze nie odezwało się - pusta komórka pokazuje, na kogo czekamy.
  final String? awaiting;

  @override
  Widget build(BuildContext context) {
    if (bidding.isEmpty && awaiting == null) {
      return Text(
        'Brak licytacji.',
        style: TextStyle(fontSize: AppText.sm, color: AppColors.textMuted),
      );
    }

    final offset = playerPositions.indexOf(dealer).clamp(0, 3);
    final cells = <SimulationBid?>[for (var index = 0; index < offset; index++) null, ...bidding];
    final turn = awaiting == null ? -1 : cells.length;
    while (cells.length <= turn || cells.length % 4 != 0 || cells.isEmpty) {
      cells.add(null);
    }

    return Table(
      columnWidths: const {0: FlexColumnWidth(), 1: FlexColumnWidth(), 2: FlexColumnWidth(), 3: FlexColumnWidth()},
      children: [
        TableRow(
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: AppColors.borderSubtle)),
          ),
          children: [
            for (final position in playerPositions)
              Padding(
                padding: const EdgeInsets.only(bottom: Space.s1),
                child: Text(
                  position,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: AppText.xs, color: AppColors.textMuted, fontWeight: FontWeight.w700),
                ),
              ),
          ],
        ),
        for (var row = 0; row < cells.length / 4; row++)
          TableRow(
            children: [
              for (var column = 0; column < 4; column++)
                _AuctionCell(bid: cells[row * 4 + column], awaited: row * 4 + column == turn, explain: explain, flagOffSystem: flagOffSystem),
            ],
          ),
      ],
    );
  }
}

class _AuctionCell extends StatelessWidget {
  const _AuctionCell({required this.bid, required this.awaited, required this.explain, required this.flagOffSystem});

  final SimulationBid? bid;
  final bool awaited;
  final bool explain;
  final bool flagOffSystem;

  @override
  Widget build(BuildContext context) {
    final call = bid;
    if (call == null) {
      return Container(
        height: 40,
        margin: const EdgeInsets.all(2),
        decoration: awaited
            ? squircleBox(
                side: BorderSide(color: AppColors.accent, width: 1.5),
                radius: Radii.sm,
                color: AppColors.accentSoft,
              )
            : null,
      );
    }

    // Pas nigdy nie jest naprawdę „spoza systemu", więc oznaczanie go dokładałoby tylko szumu.
    final offSystem = flagOffSystem && !call.isFromSystem && call.type != 'Pass';
    final pass = call.type == 'Pass';

    return Builder(
      builder: (anchorContext) => Padding(
        padding: const EdgeInsets.all(2),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            customBorder: squircle(Radii.sm),
            onTap: !explain
                ? null
                : () => showBubble(
                    anchorContext,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${call.bidder}${flagOffSystem ? ' · ${call.isFromSystem ? 'z systemu' : 'spoza systemu'}' : ''}',
                          style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.textMuted),
                        ),
                        const SizedBox(height: Space.s1),
                        Text(call.explanation ?? 'Brak wyjaśnienia.'),
                      ],
                    ),
                  ),
            child: SizedBox(
              height: 40,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  BidText(
                    type: call.type,
                    color: call.color,
                    value: call.value,
                    label: call.label.isEmpty ? null : call.label,
                    fontSize: AppText.base,
                    textColor: pass ? AppColors.textMuted : AppColors.textPrimary,
                  ),
                  if (offSystem)
                    Positioned(
                      top: 6,
                      right: 6,
                      child: Semantics(
                        label: 'Odzywka spoza systemu',
                        child: Container(
                          width: 6,
                          height: 6,
                          decoration: const BoxDecoration(color: AppColors.amberFlame, shape: BoxShape.circle),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Jedno rozdanie na ekranie: nagłówek, kontrakt, ręce, licytacja. Ta sama karta w symulacji, ćwiczeniach i analizie; komendy
/// przychodzą z zewnątrz (`footnote`), bo to jedyne, czym te widoki się różnią.
class DealCard extends StatelessWidget {
  const DealCard({
    super.key,
    required this.title,
    required this.meta,
    required this.contract,
    required this.hands,
    required this.bidding,
    required this.dealer,
    this.declarer,
    this.game = false,
    this.error,
    this.footnote,
    this.explain = true,
    this.flagOffSystem = true,
    this.awaiting,
  });

  final String title;
  final String meta;
  final SimulationContract contract;
  final String? declarer;

  /// Kontrakt na wysokości końcówki albo wyżej dostaje akcentowaną ramkę.
  final bool game;
  final String? error;
  final Widget? footnote;
  final List<SimulationHand> hands;
  final List<SimulationBid> bidding;
  final String dealer;
  final bool explain;
  final bool flagOffSystem;
  final String? awaiting;

  @override
  Widget build(BuildContext context) => AppCard(
    borderColor: game ? AppColors.amberFlame : null,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Wrap(
                spacing: Space.s3,
                runSpacing: 2,
                crossAxisAlignment: WrapCrossAlignment.end,
                children: [
                  Text(
                    title,
                    style: const TextStyle(fontSize: AppText.base, fontWeight: FontWeight.w700),
                  ),
                  Text(
                    meta,
                    style: TextStyle(fontSize: AppText.xs, color: AppColors.textMuted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: Space.s3),
            ContractChip(contract: contract, declarer: declarer),
          ],
        ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(top: Space.s2),
            child: Text(
              error!,
              style: const TextStyle(fontSize: AppText.xs, color: AppColors.danger),
            ),
          ),
        if (footnote != null)
          Padding(
            padding: const EdgeInsets.only(top: Space.s2),
            child: footnote,
          ),
        const SizedBox(height: Space.s4),
        DealHands(hands: hands),
        const SizedBox(height: Space.s4),
        AuctionTable(bidding: bidding, dealer: dealer, explain: explain, flagOffSystem: flagOffSystem, awaiting: awaiting),
      ],
    ),
  );
}

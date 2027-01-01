import 'package:material_ui/material_ui.dart';

import '../core/models.dart';
import 'box.dart';
import 'controls.dart';
import 'suits.dart';
import 'theme.dart';

/// Jedna odzywka jako kawałki wiersza: wysokość i znak, kontra, rekontra albo pas. Jedyne miejsce, w którym odzywka jest
/// rysowana - drzewko, licytacja, bidding box i listy pokazują dokładnie ten sam rysunek.
List<InlineSpan> bidSpans({String? type, String? color, int? value, String? label, required double fontSize}) {
  final style = TextStyle(fontSize: fontSize, fontFeatures: const [FontFeature.tabularFigures()]);

  if (type == 'Double' || type == 'Redouble') {
    return [callSpan(type == 'Redouble', fontSize)];
  }
  if (type != null && type != 'Submit') {
    return [TextSpan(text: label ?? 'Pas', style: style)];
  }

  return [TextSpan(text: value?.toString() ?? '', style: style), suitSpan(color ?? 'NoColor', fontSize)];
}

/// Odzywka jako samodzielny kawałek tekstu.
class BidText extends StatelessWidget {
  const BidText({super.key, this.type, this.color, this.value, this.label, this.fontSize, this.bold = false});

  final String? type;
  final String? color;
  final int? value;
  final String? label;
  final double? fontSize;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final style = DefaultTextStyle.of(context).style;
    final size = fontSize ?? style.fontSize ?? AppText.base;
    return Text.rich(
      TextSpan(
        style: bold ? AppText.strong : null,
        children: bidSpans(type: type, color: color, value: value, label: label, fontSize: size),
      ),
      maxLines: 1,
      softWrap: false,
    );
  }
}

/// Kontrakt, w którym rozdanie stanęło - rysowany jak odzywka, z kontrą albo rekontrą.
List<InlineSpan> contractSpans(SimulationContract contract, double fontSize) {
  if (contract.passed) {
    return [TextSpan(text: contract.label)];
  }
  return [
    ...bidSpans(color: contract.color, value: contract.value, fontSize: fontSize),
    if (contract.isRedoubled) callSpan(true, fontSize) else if (contract.isDoubled) callSpan(false, fontSize),
  ];
}

/// Naklejka kontraktu: rysunek kontraktu i miejsce, które go gra.
class ContractChip extends StatelessWidget {
  const ContractChip({super.key, required this.contract, this.declarer});

  final SimulationContract contract;
  final String? declarer;

  @override
  Widget build(BuildContext context) => Tag(
    child: Text.rich(
      TextSpan(
        style: AppText.strong,
        children: [
          ...contractSpans(contract, AppText.small),
          if (declarer != null) TextSpan(text: ' $declarer'),
        ],
      ),
      maxLines: 1,
      softWrap: false,
    ),
  );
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
    final cardSize = large ? AppText.base : AppText.small;
    final cards = hand.cards;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          spacing: Space.s2,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(positionLabels[hand.position] ?? hand.position, style: AppText.strong),
            Tooltip(message: 'Punkty honorowe / punkty w grze bezatutowej', child: Text('${hand.points} PC · ${hand.pointsNt} NT')),
            Text('${hand.spades}-${hand.hearts}-${hand.diamonds}-${hand.clubs}'),
          ],
        ),
        const SizedBox(height: Space.s1),
        for (final color in cardColors.reversed)
          Text.rich(
            TextSpan(
              style: TextStyle(fontSize: cardSize, fontFeatures: const [FontFeature.tabularFigures()]),
              children: [
                ...suitColumnSpans(context, color, cardSize),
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
      return const Text('Brak licytacji.');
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
          decoration: BoxDecoration(border: Border(bottom: appLine(context))),
          children: [
            for (final position in playerPositions)
              Padding(
                padding: const EdgeInsets.only(bottom: Space.s1),
                child: Text(position, textAlign: TextAlign.center, style: AppText.strong),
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
      return Box(framed: false, selected: awaited, child: const SizedBox(height: 44));
    }

    // Pas nigdy nie jest naprawdę „spoza systemu", więc oznaczanie go dokładałoby tylko szumu.
    final offSystem = flagOffSystem && !call.isFromSystem && call.type != 'Pass';

    return Builder(
      builder: (anchorContext) => Box(
        framed: false,
        onTap: !explain
            ? null
            : () => showBubble(
                anchorContext,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('${call.bidder}${flagOffSystem ? ' · ${call.isFromSystem ? 'z systemu' : 'spoza systemu'}' : ''}', style: AppText.strong),
                    SuitedText(call.explanation ?? 'Brak wyjaśnienia.'),
                  ],
                ),
              ),
        child: SizedBox(
          height: 44,
          child: Stack(
            alignment: Alignment.center,
            children: [
              BidText(type: call.type, color: call.color, value: call.value, label: call.label.isEmpty ? null : call.label, fontSize: AppText.base),
              if (offSystem)
                Positioned(
                  top: 6,
                  right: 6,
                  child: Semantics(
                    label: 'Odzywka spoza systemu',
                    child: ColoredBox(color: AppColors.ink(context), child: const SizedBox.square(dimension: 6)),
                  ),
                ),
            ],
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

  /// Kontrakt na wysokości końcówki albo wyżej dostaje grubą ramkę.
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
    emphasis: game,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Wrap(spacing: Space.s3, runSpacing: 2, crossAxisAlignment: WrapCrossAlignment.end, children: [SectionTitle(title), Text(meta)]),
            ),
            const SizedBox(width: Space.s3),
            ContractChip(contract: contract, declarer: declarer),
          ],
        ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(top: Space.s2),
            child: PanelNote(error!, error: true),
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

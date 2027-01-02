import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../../ui/bridge.dart';
import '../../ui/controls.dart';
import '../../ui/icons.dart';
import '../../ui/suits.dart';
import '../../ui/theme.dart';

class BoxBid {
  const BoxBid(this.type, this.color, this.value);

  final String type;
  final String color;
  final int? value;
}

const _denominations = ['Clubs', 'Diamonds', 'Hearts', 'Spades', 'NoTrump'];

/// Bidding box: pas, kontra i rekontra w pierwszym rzędzie, potem siedem rzędów wysokości na pięć kolorów. Odzywki, które
/// licytacja już przeskoczyła, zostają na miejscu, tylko przygaszone - pudełko czyta się tak samo od pierwszej do ostatniej.
class BiddingBox extends StatelessWidget {
  const BiddingBox({super.key, required this.legal, required this.disabled, required this.onBid});

  final PracticeLegalBids legal;
  final bool disabled;
  final ValueChanged<BoxBid> onBid;

  @override
  Widget build(BuildContext context) {
    Widget cell({required Widget label, required String name, required bool available, required BoxBid bid}) =>
        CellBox(name: name, enabled: !disabled && available, onTap: () => onBid(bid), child: label);

    final rows = <List<Widget>>[
      [
        cell(
          label: const Text('Pas', style: AppText.strong),
          name: 'Pas',
          available: true,
          bid: const BoxBid('Pass', 'NoColor', null),
        ),
        cell(
          label: const CallMark(redouble: false, size: AppText.base),
          name: 'Kontra',
          available: legal.canDouble,
          bid: const BoxBid('Double', 'NoColor', null),
        ),
        cell(
          label: const CallMark(redouble: true, size: AppText.base),
          name: 'Rekontra',
          available: legal.canRedouble,
          bid: const BoxBid('Redouble', 'NoColor', null),
        ),
        const SizedBox.shrink(),
        const SizedBox.shrink(),
      ],
      for (var level = 1; level <= 7; level++)
        [
          for (final color in _denominations)
            cell(
              label: BidText(color: color, value: level, fontSize: AppText.base),
              name: '$level ${suitNames[color]}',
              available: level >= legal.minimumLevel(color),
              bid: BoxBid('Submit', color, level),
            ),
        ],
    ];

    return Semantics(
      label: 'Wybór odzywki',
      child: Column(
        children: [
          for (final row in rows)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                children: [
                  for (var index = 0; index < row.length; index++) ...[if (index > 0) const SizedBox(width: 4), Expanded(child: row[index])],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Co gracz powiedział partnerowi, zestawione z ręką, którą naprawdę trzyma.
class BidWarnings extends StatelessWidget {
  const BidWarnings({super.key, required this.warnings});

  final List<PracticeWarning> warnings;

  @override
  Widget build(BuildContext context) {
    if (warnings.isEmpty) {
      return const SizedBox.shrink();
    }

    Widget line(String label, PracticeBidLabel bid, String rest) => Padding(
      padding: const EdgeInsets.only(top: Space.s2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  style: AppText.strong,
                  children: bidSpans(type: bid.type, color: bid.color, value: bid.value, label: bid.label, fontSize: AppText.small),
                ),
                TextSpan(children: labelSpans(rest, AppText.small)),
              ],
            ),
          ),
        ],
      ),
    );

    return Semantics(
      liveRegion: true,
      child: AppCard(
        emphasis: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionTitle(warnings.length == 1 ? 'Odzywka nie pasuje do ręki' : 'Odzywki nie pasujące do ręki'),
            for (final warning in warnings) ...[
              line(
                'Twoja odzywka',
                warning.bid,
                warning.promised == null ? ' — tej odzywki system nie przewiduje w tym miejscu licytacji.' : ' — ${warning.promised}',
              ),
              if (warning.suggested != null) line('Silnik', warning.suggested!, warning.suggestedMeaning == null ? '' : ' — ${warning.suggestedMeaning}'),
            ],
          ],
        ),
      ),
    );
  }
}

/// Licytacja w toku: ręka gracza, bidding box i tabela licytacji - ten sam układ w ćwiczeniu, we dwoje i w powtórce.
class LiveTable extends StatelessWidget {
  const LiveTable({
    super.key,
    required this.title,
    required this.meta,
    required this.hand,
    required this.legal,
    required this.boxDisabled,
    required this.onBid,
    required this.bidding,
    required this.dealer,
    required this.explain,
    this.awaiting,
    this.error,
    this.hintAllowed = false,
    this.onHint,
    this.hint,
    this.boxFooter,
  });

  final String title;
  final String meta;
  final SimulationHand hand;
  final PracticeLegalBids legal;
  final bool boxDisabled;
  final ValueChanged<BoxBid> onBid;
  final List<SimulationBid> bidding;
  final String dealer;
  final bool explain;
  final String? awaiting;
  final String? error;

  /// Czy wolno pytać „co zalicytowałby silnik?". Przycisk stoi zawsze, wyłączony, kiedy nie twoja kolej (`onHint` null).
  final bool hintAllowed;
  final VoidCallback? onHint;
  final PracticeHint? hint;
  final Widget? boxFooter;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Wrap(
                    spacing: Space.s3,
                    crossAxisAlignment: WrapCrossAlignment.end,
                    children: [
                      SuitedText(title, style: AppText.heading),
                      Text(meta),
                    ],
                  ),
                ),
                if (hintAllowed) HintButton(onPressed: onHint),
              ],
            ),
            const SizedBox(height: Space.s3),
            HandView(hand: hand, large: true),
            if (hint != null) ...[const SizedBox(height: Space.s3), HintText(hint: hint!)],
          ],
        ),
      ),
      const SizedBox(height: Space.s3),
      AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SectionTitle('Twoja odzywka'),
            const SizedBox(height: Space.s3),
            BiddingBox(legal: legal, disabled: boxDisabled, onBid: onBid),
            ?boxFooter,
          ],
        ),
      ),
      const SizedBox(height: Space.s3),
      AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SectionTitle('Licytacja'),
            const SizedBox(height: Space.s3),
            // W toku licytacji nic nie mówi, które odzywki są z systemu - to byłaby odpowiedź na ćwiczenie.
            AuctionTable(bidding: bidding, dealer: dealer, explain: explain, flagOffSystem: false, awaiting: awaiting),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: Space.s2),
                child: PanelNote(error!, error: true),
              ),
          ],
        ),
      ),
    ],
  );
}

class HintButton extends StatelessWidget {
  const HintButton({super.key, required this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => AppButton(label: 'Co zalicytowałby silnik?', icon: AppIcon.help, iconOnly: true, onPressed: onPressed);
}

class HintText extends StatelessWidget {
  const HintText({super.key, required this.hint});

  final PracticeHint hint;

  @override
  Widget build(BuildContext context) {
    final bid = hint.bid;
    return AppCard(
      padding: const EdgeInsets.all(Space.s3),
      child: bid == null
          ? const Text('Silnik nie znajduje tu dla ciebie odzywki w systemie.')
          : Text.rich(
              TextSpan(
                children: [
                  const TextSpan(text: 'Silnik zalicytowałby '),
                  TextSpan(
                    style: AppText.strong,
                    children: bidSpans(type: bid.type, color: bid.color, value: bid.value, label: bid.label, fontSize: AppText.small),
                  ),
                  if (hint.meaning != null) TextSpan(children: labelSpans(' — ${hint.meaning}', AppText.small)),
                ],
              ),
            ),
    );
  }
}

/// Karta ustawień ćwiczenia: tytuł i pola pod sobą.
class SetupCard extends StatelessWidget {
  const SetupCard({super.key, required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => AppCard(
    padding: const EdgeInsets.all(Space.s4),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SuitedText(title, style: AppText.title),
        const SizedBox(height: Space.s4),
        ...spaced(children, Space.s4),
      ],
    ),
  );
}

const meaningLabels = {'immediate': 'Od razu w licytacji', 'summary': 'Dopiero w podsumowaniu'};

/// Że stół czeka na kogoś innego.
class Waiting extends StatelessWidget {
  const Waiting(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(liveRegion: true, child: Text('$text…'));
}

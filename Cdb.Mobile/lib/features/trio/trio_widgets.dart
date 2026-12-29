import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../../ui/bridge.dart';
import '../../ui/controls.dart';
import '../../ui/icons.dart';
import '../../ui/suits.dart';
import '../../ui/theme.dart';
import '../practice/table_widgets.dart';

/// IMP-y ze znakiem, bo głównie o to chodzi, kto zyskał.
String signed(int points) => points > 0 ? '+$points' : (points < 0 ? '−${-points}' : '0');

/// Karta przy stole: tytuł i treść pod nim.
class TablePanel extends StatelessWidget {
  const TablePanel({super.key, this.title, this.hint, required this.children});

  final String? title;
  final String? hint;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => AppCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.s3,
      children: [
        if (title != null)
          Row(
            children: [
              Expanded(child: SectionTitle(title!)),
              if (hint != null) HelpTip(hint!),
            ],
          ),
        ...children,
      ],
    ),
  );
}

/// Które to rozdanie i kto gdzie siedzi; podczas rozgrywki - na miejscach, na które się przesiedli.
class TrioDealHead extends StatelessWidget {
  const TrioDealHead({super.key, required this.trio, required this.deal});

  final TrioState trio;
  final TrioDeal deal;

  String _role(String seat) {
    final play = deal.play;
    if (play == null) {
      return seat == deal.dealer ? 'rozdaje' : '';
    }
    return seat == play.declarer ? 'rozgrywa' : (seat == play.dummy ? 'dziadek' : (seat == play.leader ? 'wistuje' : ''));
  }

  @override
  Widget build(BuildContext context) {
    final players = deal.play?.players ?? deal.players;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.s2,
      children: [
        Wrap(
          spacing: Space.s3,
          crossAxisAlignment: WrapCrossAlignment.end,
          children: [
            SectionTitle('Rozdanie ${deal.number}'),
            Text(
              'Rozdaje ${positionLabels[deal.dealer]} · po partii ${vulnerabilityLabel(deal.vulnerability)}',
              style: TextStyle(fontSize: AppText.xs, color: AppColors.textMuted),
            ),
          ],
        ),
        for (final (index, seat) in playerPositions.indexed)
          Row(
            children: [
              SizedBox(
                width: 24,
                child: Text(
                  positionLabels[seat]!,
                  style: TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w900, color: AppColors.accent),
                ),
              ),
              Expanded(
                child: Text(
                  trio.players[players[index]].name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: AppText.sm, fontWeight: players[index] == trio.you ? FontWeight.w700 : FontWeight.w400),
                ),
              ),
              Text(
                _role(seat),
                style: TextStyle(fontSize: AppText.xs, color: AppColors.textMuted),
              ),
            ],
          ),
      ],
    );
  }
}

/// Tabela punktów: pierwsza kolumna mówi, o czym wiersz, pozostałe to liczby.
class PointsTable extends StatelessWidget {
  const PointsTable({super.key, required this.head, required this.rows, this.total});

  final List<String> head;
  final List<(Widget label, List<String> values)> rows;
  final List<String>? total;

  @override
  Widget build(BuildContext context) {
    TableRow row(Widget label, List<String> values, {TextStyle? style, bool ruled = false}) => TableRow(
      decoration: ruled
          ? BoxDecoration(
              border: Border(top: BorderSide(color: AppColors.borderSubtle)),
            )
          : null,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: Space.s2),
          child: label,
        ),
        for (final value in values)
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.s2, Space.s2, 0, Space.s2),
            child: Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.right, style: style),
          ),
      ],
    );

    final muted = TextStyle(fontSize: AppText.xs, color: AppColors.textMuted);
    const bold = TextStyle(fontWeight: FontWeight.w700);

    return DefaultTextStyle.merge(
      style: const TextStyle(fontSize: AppText.sm, fontFeatures: [FontFeature.tabularFigures()]),
      child: Table(
        columnWidths: const {0: FlexColumnWidth(1.5)},
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        children: [
          row(Text(head.first, style: muted), head.skip(1).toList(), style: muted),
          for (final (label, values) in rows) row(label, values, ruled: true),
          if (total != null) row(const Text('Razem', style: bold), total!, style: bold, ruled: true),
        ],
      ),
    );
  }
}

/// Cała gra do tej pory: wiersz na rozdanie, kolumna na gracza, razem z botem.
class Standings extends StatelessWidget {
  const Standings({super.key, required this.trio});

  final TrioState trio;

  @override
  Widget build(BuildContext context) => TablePanel(
    title: 'Punkty w grze (IMP)',
    children: [
      PointsTable(
        head: ['Rozdanie', for (final player in trio.players) player.name],
        rows: [
          for (final round in trio.history)
            (
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: '${round.number}. '),
                    ...contractSpans(round.contract, AppText.sm),
                    if (round.contract.declarer != null) TextSpan(text: ' ${positionLabels[round.contract.declarer]}'),
                  ],
                ),
              ),
              [for (final points in round.points) signed(points)],
            ),
        ],
        total: [for (final player in trio.players) signed(player.points)],
      ),
    ],
  );
}

/// Rozgrywający zapisuje, ile wziął lew, i może to poprawić do następnego rozdania.
class TricksForm extends StatefulWidget {
  const TricksForm({super.key, required this.play, required this.tricks, required this.onSave});

  final TrioPlay play;
  final int? tricks;

  /// `null`, gdy stół jest zajęty.
  final ValueChanged<int>? onSave;

  @override
  State<TricksForm> createState() => _TricksFormState();
}

class _TricksFormState extends State<TricksForm> {
  late int? _chosen = widget.tricks;

  @override
  Widget build(BuildContext context) {
    final target = (widget.play.contract.value ?? 0) + 6;
    final chosen = _chosen;
    final save = widget.onSave;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.s3,
      children: [
        Field(
          label: 'Lewy rozgrywającego',
          child: ComboBox<int?>(
            title: 'Lewy rozgrywającego',
            value: chosen,
            placeholder: 'Wybierz',
            enabled: save != null,
            options: [
              for (var taken = 13; taken >= 0; taken--)
                ComboOption(value: taken, label: '$taken · ${taken == target ? 'swoje' : (taken > target ? '+${taken - target}' : 'bez ${target - taken}')}'),
            ],
            onChanged: (value) => setState(() => _chosen = value),
          ),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: AppButton(
            label: 'Zapisz wynik',
            icon: AppIcon.check,
            onPressed: save == null || chosen == null || chosen == widget.tricks ? null : () => save(chosen),
          ),
        ),
      ],
    );
  }
}

/// Zapis karty, jakiego oczekuje hub: `As`, `Th`.
String cardCode(String value, String color) => '${'23456789TJQKA'[cardValues.indexOf(value)]}${'cdhs'[cardColors.indexOf(color)]}';

/// Cała talia do zaznaczenia tych trzynastu kart, które się dostało.
class CardPicker extends StatelessWidget {
  const CardPicker({super.key, required this.selected, required this.onToggle});

  final Set<String> selected;
  final ValueChanged<String> onToggle;

  static const _perRow = 7;

  @override
  Widget build(BuildContext context) {
    final values = cardValues.reversed.toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.s3,
      children: [
        for (final color in cardColors.reversed)
          Row(
            children: [
              SizedBox(
                width: 28,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: SuitMark(color, size: AppText.lg),
                ),
              ),
              Expanded(
                child: Column(
                  spacing: 4,
                  children: [
                    for (var start = 0; start < values.length; start += _perRow)
                      Row(
                        spacing: 4,
                        children: [
                          for (var index = start; index < start + _perRow; index++)
                            Expanded(child: index < values.length ? _card(values[index], color) : const SizedBox.shrink()),
                        ],
                      ),
                  ],
                ),
              ),
            ],
          ),
      ],
    );
  }

  Widget _card(String value, String color) {
    final code = cardCode(value, color);
    final chosen = selected.contains(code);
    return BoxCell(
      label: Text(cardValueLabel(value), style: const TextStyle(fontWeight: FontWeight.w700)),
      name: '${cardValueLabel(value)} ${suitNames[color]}',
      available: chosen || selected.length < 13,
      selected: chosen,
      onTap: () => onToggle(code),
    );
  }
}

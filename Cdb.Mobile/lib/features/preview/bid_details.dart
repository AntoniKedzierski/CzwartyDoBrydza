import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../../ui/controls.dart';
import '../../ui/icons.dart';
import '../../ui/suits.dart';
import '../../ui/theme.dart';
import '../bidding/model.dart';
import '../bidding/rules.dart';
import 'auction_tree.dart';

/// Zakresy w kolejności, w jakiej czyta się rękę: punkty, potem kolory od najstarszego. Liczba to miejsce w [rangeFields].
const handColumns = [(0, null), (4, 'Spades'), (3, 'Hearts'), (2, 'Diamonds'), (1, 'Clubs')];

/// Odzywki, które mówią coś o dalszej licytacji - te widać już pod kartą.
const _forcing = [('signOff', 'wyprzęgająca'), ('oneRoundForcing', 'forsuje na jedno kółko'), ('gameForcing', 'forsuje do końcówki')];
const _flags = [
  ..._forcing,
  ('automaticResponse', 'automatyczna'),
  ('tryPremiumContract', 'aspiracje szlemikowe'),
  ('isPreferred', 'preferowana'),
  ('alert', 'alert'),
];

const _stops = [('clubsStops', 'trefle'), ('diamondsStops', 'kara'), ('heartsStops', 'kiery'), ('spadesStops', 'piki')];
const _figures = {'Ace': 'as', 'King': 'król', 'Queen': 'dama', 'Jack': 'walet'};
const _figureSuits = {'Clubs': '♣', 'Diamonds': '♦', 'Hearts': '♥', 'Spades': '♠'};

String forcingOf(AuctionNode node) => {
  for (final bid in node.meanings)
    for (final (field, label) in _forcing)
      if (bid.flag(field)) label,
}.join(', ');

/// Wszystko, co system mówi o odzywce - to samo co w edytorze, tylko do czytania.
Future<void> showBidDetails(BuildContext context, AuctionNode node, {required String speaker, VoidCallback? onEnter}) => showPanelSheet<void>(
  context,
  title: '${node.label} · $speaker',
  builder: (_) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [for (final (index, bid) in node.meanings.indexed) PanelSection(first: index == 0, title: _text(bid.convention), children: _meaning(bid))],
  ),
  footer: onEnter == null
      ? null
      : (sheetContext) => [
          AppButton(
            label: 'Przejdź tutaj',
            icon: AppIcon.arrowRight,
            variant: ButtonVariant.primary,
            onPressed: () {
              Navigator.of(sheetContext).pop();
              onEnter();
            },
          ),
        ],
);

String? _text(String? text) => text == null || text.trim().isEmpty ? null : text.trim();

List<Widget> _meaning(BidNode bid) {
  final figures = bid.fields['figures'] is Map ? Map<String, dynamic>.from(bid.fields['figures'] as Map) : const <String, dynamic>{};
  String named(bool required) => [
    for (final MapEntry(:key, :value) in figures.entries)
      if (value == required) '${_figures[key.split('.').first]} ${_figureSuits[key.split('.').last]}',
  ].join(', ');

  final facts = [
    [
      for (final (field, label) in _flags)
        if (bid.flag(field)) label,
    ].join(', '),
    for (final (label, value) in [
      (
        'Zatrzymania',
        [
          for (final (field, label) in _stops)
            if (bid.fields[field] != null) label,
        ].join(', '),
      ),
      ('Asy', asStr(bid.fields['aces'])),
      ('Króle', asStr(bid.fields['kings'])),
      ('Figury', named(true)),
      ('Bez figur', named(false)),
      ('Rozkład', _text(asStr(bid.fields['colorDistribution']))),
    ])
      if (value != null && value.isNotEmpty) '$label: $value',
  ].where((fact) => fact.isNotEmpty);

  return [
    SuitedText(_text(bid.condition) ?? 'Bez opisu.'),
    for (final fact in facts) SuitedText(fact),
    _RangeTable(bid),
    if (_text(bid.description) case final String description) SuitedText(description),
  ];
}

/// Zakresy jednego znaczenia: kolumna na punkty i każdy kolor, wiersz na granicę.
class _RangeTable extends StatelessWidget {
  const _RangeTable(this.bid);

  final BidNode bid;

  String _bound(int index, String bound) {
    final range = bid.fields[rangeFields[index]];
    return (range is Map ? asStr(range[bound]) : null) ?? '–';
  }

  @override
  Widget build(BuildContext context) => Column(
    spacing: Space.s1,
    children: [
      Row(
        children: [
          const SizedBox(width: 28),
          for (final (_, suit) in handColumns) Expanded(child: Center(child: HandColumnMark(suit))),
        ],
      ),
      for (final (bound, label) in [('lower', 'od'), ('upper', 'do')])
        Row(
          children: [
            SizedBox(width: 28, child: Text(label)),
            for (final (index, _) in handColumns)
              Expanded(
                child: Text(_bound(index, bound), textAlign: TextAlign.center, style: AppText.strong),
              ),
          ],
        ),
    ],
  );
}

/// Nazwa kolumny ręki: znak koloru albo PC.
class HandColumnMark extends StatelessWidget {
  const HandColumnMark(this.suit, {super.key});

  final String? suit;

  @override
  Widget build(BuildContext context) => suit == null ? const Text('PC') : Text.rich(TextSpan(children: [suitSpan(suit!, AppText.small)]));
}

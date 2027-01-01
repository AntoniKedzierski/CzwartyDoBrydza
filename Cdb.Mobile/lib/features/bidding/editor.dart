import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../../shell/app_shell.dart';
import '../../ui/box.dart';
import '../../ui/bridge.dart';
import '../../ui/controls.dart';
import '../../ui/icons.dart';
import '../../ui/suits.dart';
import '../../ui/theme.dart';
import 'model.dart';
import 'rules.dart';
import 'tree_view.dart';

const _rangeColumns = [
  ('pointsRange', 'Punkty'),
  ('clubsCardRange', 'Trefle'),
  ('diamondsCardRange', 'Karo'),
  ('heartsCardRange', 'Kiery'),
  ('spadesCardRange', 'Piki'),
];

const _flagFields = [
  ('openerBid', 'Jako otwierający'),
  ('signOff', 'Odzywka wyprzęgająca'),
  ('automaticResponse', 'Odzywka automatyczna'),
  ('oneRoundForcing', 'Forsująca na jedno kółko'),
  ('gameForcing', 'Forsująca do końcówki'),
  ('tryPremiumContract', 'Aspiracje szlemikowe'),
  ('goToOpenings', 'Przejdź do otwarć'),
  ('isPreferred', 'Odzywka preferowana'),
  ('alert', 'Alert'),
  ('isDisabled', 'Wyłączona z symulacji'),
];

const _stopsFields = [('clubsStops', 'Trefle'), ('diamondsStops', 'Karo'), ('heartsStops', 'Kiery'), ('spadesStops', 'Piki')];

String _numberText(dynamic value) {
  final number = asDouble(value);
  if (number == null) {
    return '';
  }
  return number == number.truncateToDouble() ? number.toInt().toString() : number.toString();
}

/// Edytor jednej odzywki: co to za odzywka, co znaczy, dokąd przechodzi, jakie zakresy obiecuje i z jakimi figurami.
class BidEditorPanel extends StatefulWidget {
  const BidEditorPanel({
    super.key,
    required this.node,
    required this.rootName,
    required this.focusConditionKey,
    required this.inherited,
    required this.ancestors,
    required this.system,
    required this.onGoTo,
    required this.onChange,
    this.scrollController,
  });

  final BidNode? node;
  final String? rootName;

  /// Podbijany zaraz po dodaniu odzywki - wtedy kursor ma stanąć w „Znaczeniu", które wypełnia się jako następne.
  final int focusConditionKey;

  /// Zakresy obiecane wcześniej przez tego samego gracza - tylko jako podpowiedzi, nigdy nie zapisywane w odzywce.
  final InheritedRanges inherited;
  final List<BidNode> ancestors;
  final EditableSystem system;
  final ValueChanged<NodePath> onGoTo;

  /// Łatka pól odzywki. Klucz `interjections` niesie listę [InterjectionBid].
  final ValueChanged<Json> onChange;
  final ScrollController? scrollController;

  @override
  State<BidEditorPanel> createState() => _BidEditorPanelState();
}

class _BidEditorPanelState extends State<BidEditorPanel> {
  final _conditionFocus = FocusNode();
  bool _optionsOpen = true;

  @override
  void initState() {
    super.initState();
    if (widget.focusConditionKey > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _conditionFocus.requestFocus());
    }
  }

  @override
  void didUpdateWidget(BidEditorPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Na renderze po nowej odzywce, więc pole, po które sięga, należy już do niej.
    if (widget.focusConditionKey != oldWidget.focusConditionKey && widget.focusConditionKey > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _conditionFocus.requestFocus());
    }
  }

  @override
  void dispose() {
    _conditionFocus.dispose();
    super.dispose();
  }

  /// Punkty i długości kolorów odczytane z opisu, żeby nie wpisywać ich dwa razy. Nic nie odczytane - nic nie zapisane.
  void _readFromCondition(BidNode node) {
    final patch = readCondition(node.condition ?? '', widget.inherited);
    if (patch.isNotEmpty) {
      widget.onChange(patch);
    }
  }

  @override
  Widget build(BuildContext context) {
    final node = widget.node;
    if (node == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(Space.s5),
          child: Text('Wybierz odzywkę, aby edytować jej szczegóły.', textAlign: TextAlign.center),
        ),
      );
    }

    void change(Json patch) => widget.onChange(patch);
    int? parseInt(String text) => int.tryParse(text.trim());
    double? parseDouble(String text) => double.tryParse(text.trim().replaceAll(',', '.'));
    final key = node.nodeId ?? '';

    return ListView(
      controller: widget.scrollController,
      padding: const EdgeInsets.all(Space.s4),
      children: [
        BidPath(rootName: widget.rootName, ancestors: widget.ancestors),
        // Co to za odzywka, dwa na dwa: wąska kolumna na rzeczy, które trzymają odzywkę, szeroka na te, które trzymają słowo.
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 2,
              child: Field(
                label: 'Wartość',
                child: TextBox(
                  key: ValueKey('value$key'),
                  value: _numberText(node.fields['value']),
                  number: true,
                  onChanged: (text) => change({'value': parseInt(text)}),
                ),
              ),
            ),
            const SizedBox(width: Space.s3),
            Expanded(
              flex: 3,
              child: Field(
                label: 'Kolor',
                child: BidColorPicker(value: node.color, onChanged: (color) => change({'color': color})),
              ),
            ),
          ],
        ),
        const SizedBox(height: Space.s3),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 2,
              child: Field(
                label: 'Wtrącenie',
                child: InterjectionPicker(
                  value: node.interjections,
                  ancestors: widget.ancestors,
                  call: InterjectedCall.of(node),
                  onChanged: (list) => change({'interjections': list}),
                ),
              ),
            ),
            const SizedBox(width: Space.s3),
            Expanded(
              flex: 3,
              child: Field(
                label: 'Typ',
                child: ComboBox<String>(
                  title: 'Typ',
                  value: node.type ?? 'Submit',
                  options: [for (final type in bidTypes) ComboOption(value: type, label: bidTypeLabels[type]!)],
                  // Pas, kontra i rekontra to całe odzywki: nie mają wysokości ani koloru, więc te pola są czyszczone.
                  onChanged: (type) => change(type == 'Submit' ? {'type': type} : {'type': type, 'value': null, 'color': 'NoColor'}),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: Space.s3),
        Field(
          label: 'Znaczenie',
          hint: 'Przycisk obok (albo Shift+Enter na klawiaturze) odczytuje z treści punkty i długości kolorów.',
          trailing: AppButton(
            label: 'Odczytaj zakresy z opisu',
            icon: AppIcon.text,
            iconOnly: true,
            size: ButtonSize.small,
            onPressed: () => _readFromCondition(node),
          ),
          child: CallbackShortcuts(
            bindings: {const SingleActivator(LogicalKeyboardKey.enter, shift: true): () => _readFromCondition(node)},
            child: TextBox(
              key: ValueKey('condition$key'),
              value: node.condition ?? '',
              focusNode: _conditionFocus,
              onChanged: (text) => change({'condition': text}),
            ),
          ),
        ),
        const SizedBox(height: Space.s3),
        Field(
          label: 'Dodatkowy opis',
          child: TextBox(key: ValueKey('description$key'), value: node.description ?? '', onChanged: (text) => change({'description': text})),
        ),
        const SizedBox(height: Space.s3),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Field(
                label: 'Konwencja',
                hint: 'Puste = naturalna. „Sztuczne" = sztuczna bez konwencji. Nazwa z dużej litery.',
                child: TextBox(key: ValueKey('convention$key'), value: node.convention ?? '', onChanged: (text) => change({'convention': text})),
              ),
            ),
            const SizedBox(width: Space.s3),
            Expanded(
              child: Field(
                label: 'Indeks szlemowy',
                child: TextBox(
                  key: ValueKey('slam$key'),
                  value: _numberText(node.fields['slamConventionIndex']),
                  number: true,
                  onChanged: (text) => change({'slamConventionIndex': parseInt(text)}),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: Space.s3),
        Field(
          label: 'Przejście',
          child: ContinuationPicker(system: widget.system, node: node, onChanged: (id) => change({'continuationNodeId': id}), onGoTo: widget.onGoTo),
        ),
        const SizedBox(height: Space.s3),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Field(
                label: 'Kolor końcówki',
                child: BidColorPicker(
                  value: asStr(node.fields['outputGameColor']),
                  onChanged: (color) => change({'outputGameColor': color == 'NoColor' ? null : color}),
                ),
              ),
            ),
            const SizedBox(width: Space.s3),
            Expanded(
              child: Field(
                label: 'Kolor wejściowy',
                child: BidColorPicker(
                  value: asStr(node.fields['inputBidColor']),
                  onChanged: (color) => change({'inputBidColor': color == 'NoColor' ? null : color}),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: Space.s4),
        RangeMatrix(
          node: node,
          inherited: widget.inherited,
          onBound: (field, bound, value) {
            final current = node.fields[field] is Map ? Map<String, dynamic>.from(node.fields[field] as Map) : <String, dynamic>{};
            change({
              field: {...current, bound: value},
            });
          },
        ),
        const SizedBox(height: Space.s4),
        Box(
          framed: false,
          onTap: () => setState(() => _optionsOpen = !_optionsOpen),
          child: SizedBox(
            height: 44,
            child: Row(
              children: [
                const Expanded(child: SectionTitle('Opcje')),
                Disclosure(open: _optionsOpen),
              ],
            ),
          ),
        ),
        if (_optionsOpen)
          for (final (field, label) in _flagFields) CheckRow(value: node.flag(field), label: label, onChanged: (on) => change({field: on})),
        const SizedBox(height: Space.s3),
        Field(
          label: 'Rozkład kolorów',
          child: TextBox(
            key: ValueKey('distribution$key'),
            value: asStr(node.fields['colorDistribution']) ?? '',
            onChanged: (text) => change({'colorDistribution': text}),
          ),
        ),
        const SizedBox(height: Space.s4),
        const Row(children: [SectionTitle('Liczba zatrzymań'), HelpTip('As (1), drugi król (1), trzecia dama (1). Król singiel (0.5), druga dama (0.5).')]),
        const SizedBox(height: Space.s2),
        Row(
          children: [
            for (var index = 0; index < _stopsFields.length; index++) ...[
              if (index > 0) const SizedBox(width: Space.s2),
              Expanded(
                child: Field(
                  label: _stopsFields[index].$2,
                  child: TextBox(
                    key: ValueKey('${_stopsFields[index].$1}$key'),
                    value: _numberText(node.fields[_stopsFields[index].$1]),
                    number: true,
                    decimal: true,
                    dense: true,
                    textAlign: TextAlign.center,
                    onChanged: (text) => change({_stopsFields[index].$1: parseDouble(text)}),
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: Space.s3),
        Row(
          children: [
            Expanded(
              child: Field(
                label: 'Asy',
                child: TextBox(
                  key: ValueKey('aces$key'),
                  value: _numberText(node.fields['aces']),
                  number: true,
                  onChanged: (text) => change({'aces': parseInt(text)}),
                ),
              ),
            ),
            const SizedBox(width: Space.s3),
            Expanded(
              child: Field(
                label: 'Króle',
                child: TextBox(
                  key: ValueKey('kings$key'),
                  value: _numberText(node.fields['kings']),
                  number: true,
                  onChanged: (text) => change({'kings': parseInt(text)}),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: Space.s4),
        FigureMatrix(
          value: node.fields['figures'] is Map ? Map<String, dynamic>.from(node.fields['figures'] as Map) : null,
          onChanged: (figures) => change({'figures': figures}),
        ),
      ],
    );
  }
}

/// Gałąź, w której stoi edytowana odzywka - przypomnienie, gdzie się jest, a nie druga droga nawigacji.
class BidPath extends StatelessWidget {
  const BidPath({super.key, required this.rootName, required this.ancestors});

  final String? rootName;
  final List<BidNode> ancestors;

  @override
  Widget build(BuildContext context) {
    // Jeden wiersz nazwałby tylko korzeń, który drzewo i tak pokazuje.
    if (ancestors.isEmpty) {
      return const SizedBox.shrink();
    }
    final disabledFrom = ancestors.indexWhere((node) => node.isDisabled);

    return ExcludeSemantics(
      child: Padding(
        padding: const EdgeInsets.only(bottom: Space.s4),
        child: Box(
          child: Padding(
            padding: const EdgeInsets.all(Space.s2),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SuitedText(rootName ?? '', style: AppText.strong),
                for (var depth = 0; depth < ancestors.length; depth++)
                  Box(
                    framed: false,
                    crossed: disabledFrom >= 0 && depth >= disabledFrom,
                    child: Padding(
                      padding: EdgeInsets.only(left: (depth + 1) * 12),
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              style: AppText.strong,
                              children: bidSpans(
                                type: ancestors[depth].type,
                                color: ancestors[depth].color,
                                value: ancestors[depth].value,
                                fontSize: AppText.small,
                              ),
                            ),
                            if (ancestors[depth].interjections.isNotEmpty) ...[
                              const TextSpan(text: ' (po. '),
                              ...interjectionSpans(ancestors[depth].interjections, AppText.small),
                              const TextSpan(text: ')'),
                            ],
                            if ((ancestors[depth].condition ?? '').isNotEmpty) TextSpan(children: labelSpans('  ${ancestors[depth].condition}', AppText.small)),
                          ],
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Lista kolorów odzywki - jedna dla wszystkich pól, które pytają o kolor: znak, potem słowo.
class BidColorPicker extends StatelessWidget {
  const BidColorPicker({super.key, required this.value, required this.onChanged});

  final String? value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => ComboBox<String>(
    title: 'Kolor',
    value: value ?? 'NoColor',
    options: [
      for (final color in bidColors)
        ComboOption(
          value: color,
          label: bidColorLabels[color]!,
          labelWidget: color == 'NoColor'
              ? null
              : Builder(
                  builder: (context) {
                    final size = DefaultTextStyle.of(context).style.fontSize ?? AppText.base;
                    return Text.rich(
                      TextSpan(
                        children: [
                          ...suitColumnSpans(context, color, size),
                          TextSpan(text: bidColorLabels[color]),
                        ],
                      ),
                      maxLines: 1,
                    );
                  },
                ),
        ),
    ],
    onChanged: onChanged,
  );
}

/// Pole wtrącenia: wygląda jak lista wyboru, ale otwiera bidding box 7 × 5 z kontrą i koszem. Każda komórka dokłada albo zdejmuje
/// jedną odzywkę, więc arkusz zostaje otwarty. Wybrane wtrącenie, które przestało być legalne, nie znika po cichu: pole robi się
/// czerwone, komórka zostaje zaznaczona, a stuknięcie w nią je zdejmuje.
class InterjectionPicker extends StatelessWidget {
  const InterjectionPicker({super.key, required this.value, required this.ancestors, required this.call, required this.onChanged});

  final List<InterjectionBid> value;
  final List<BidNode> ancestors;
  final InterjectedCall call;
  final ValueChanged<List<InterjectionBid>> onChanged;

  @override
  Widget build(BuildContext context) {
    final conflict = value.any((chosen) => !isInterjectionLegal(ancestors, call, chosen));
    return Semantics(
      button: true,
      label: value.isEmpty ? 'Wtrącenie: brak' : 'Wtrącenia: ${value.map(formatInterjection).join(', ')}',
      excludeSemantics: true,
      child: PickerBox(
        conflict: conflict,
        onTap: () => _open(context),
        child: value.isEmpty
            ? const Text('brak')
            : Text.rich(TextSpan(children: interjectionSpans(value, AppText.small, limit: 3)), maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
    );
  }

  void _open(BuildContext context) {
    var chosen = [...value];
    showPanelSheet<void>(
      context,
      title: 'Wtrącenia przeciwnika',
      builder: (_) => StatefulBuilder(
        builder: (_, setSheet) {
          bool isChosen(InterjectionBid bid) => chosen.any((candidate) => sameInterjection(candidate, bid));

          void toggle(InterjectionOption option) {
            if (option.kind == InterjectionKind.clear) {
              chosen = [];
            } else if (option.bid != null && isChosen(option.bid!)) {
              chosen = chosen.where((candidate) => !sameInterjection(candidate, option.bid!)).toList();
            } else if (option.bid != null && option.available) {
              chosen = sortInterjections([...chosen, option.bid!]);
            } else {
              return;
            }
            onChanged(chosen);
            setSheet(() {});
          }

          final options = interjectionOptions(ancestors, call);
          return Column(
            children: [
              for (var row = 0; row < options.length / 5; row++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(
                    children: [
                      for (var column = 0; column < 5; column++) ...[
                        if (column > 0) const SizedBox(width: 4),
                        Expanded(
                          child: _InterjectionCell(
                            option: options[row * 5 + column],
                            chosen: options[row * 5 + column].bid != null && isChosen(options[row * 5 + column].bid!),
                            onTap: () => toggle(options[row * 5 + column]),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// Rysowana kontrolka bez etykiety słownej (DESIGN.md, rozdz. 2): komórka wyboru wtrącenia.
class _InterjectionCell extends StatelessWidget {
  const _InterjectionCell({required this.option, required this.chosen, required this.onTap});

  final InterjectionOption option;
  final bool chosen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    if (option.kind == InterjectionKind.empty) {
      return const SizedBox(height: 44);
    }
    final clear = option.kind == InterjectionKind.clear;
    // Wybrana zostaje klikalna, nawet gdy przestała być legalna - stuknięcie jest sposobem, żeby ją zdjąć.
    final enabled = clear || option.available || chosen;

    return CellBox(
      name: clear ? 'Wyczyść wtrącenia' : formatInterjection(option.bid!),
      enabled: enabled,
      selected: chosen,
      onTap: onTap,
      child: clear
          ? const AppIconView(AppIcon.trash)
          : BidText(type: option.bid!.type, color: option.bid!.color, value: option.bid!.value, fontSize: AppText.base),
    );
  }
}

/// Pięć zakresów jako jedna tabela: kolumna na zakres, wiersz na granicę. Obiecane wcześniej wartości są podpowiedziami, a
/// wartość, która się z nimi kłóci, dostaje czerwoną ramkę.
class RangeMatrix extends StatelessWidget {
  const RangeMatrix({super.key, required this.node, required this.inherited, required this.onBound});

  final BidNode node;
  final InheritedRanges inherited;
  final void Function(String field, String bound, int? value) onBound;

  @override
  Widget build(BuildContext context) {
    final key = node.nodeId ?? '';
    return Semantics(
      label: 'Zakres punktów i długości kolorów: dolna i górna granica',
      child: Column(
        children: [
          Row(
            children: [
              const SizedBox(width: 28),
              for (final (_, label) in _rangeColumns)
                Expanded(
                  child: Text(label, textAlign: TextAlign.center, style: AppText.strong),
                ),
            ],
          ),
          const SizedBox(height: Space.s1),
          for (final (bound, label) in [('lower', 'od'), ('upper', 'do')])
            Padding(
              padding: const EdgeInsets.only(bottom: Space.s1),
              child: Row(
                children: [
                  SizedBox(width: 28, child: Text(label)),
                  for (final (field, _) in _rangeColumns)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: () {
                          final range = node.fields[field] is Map ? Map<String, dynamic>.from(node.fields[field] as Map) : null;
                          return TextBox(
                            key: ValueKey('$field$bound$key'),
                            value: _numberText(range?[bound]),
                            number: true,
                            dense: true,
                            textAlign: TextAlign.center,
                            placeholder: placeholderFor(inherited[field], bound),
                            conflict: conflicts(inherited[field], range, bound),
                            onChanged: (text) => onBound(field, bound, int.tryParse(text.trim())),
                          );
                        }(),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

const _figures = [('Ace', 'A', 'As'), ('King', 'K', 'Król'), ('Queen', 'Q', 'Dama'), ('Jack', 'J', 'Walet')];
const _figureSuits = [('Spades', 'piki'), ('Hearts', 'kiery'), ('Diamonds', 'kara'), ('Clubs', 'trefle')];

/// Figury w kolorach: każda komórka przechodzi brak → wymagana → wykluczona.
class FigureMatrix extends StatelessWidget {
  const FigureMatrix({super.key, required this.value, required this.onChanged});

  final Json? value;
  final ValueChanged<Json?> onChanged;

  String _state(String key) {
    final current = value;
    if (current == null || !current.containsKey(key)) {
      return 'unset';
    }
    return current[key] == true ? 'required' : 'excluded';
  }

  void _change(String key) {
    final state = _state(key);
    final next = {...?value};
    if (state == 'unset') {
      next[key] = true;
    } else if (state == 'required') {
      next[key] = false;
    } else {
      next.remove(key);
    }
    onChanged(next.isEmpty ? null : next);
  }

  static String _label(String state) => switch (state) {
    'required' => 'wymagana',
    'excluded' => 'wykluczona',
    _ => 'bez wymagania',
  };

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SectionTitle('Figury w kolorach'),
      const SizedBox(height: Space.s1),
      Text('Stukaj: brak → wymagana → wykluczona.'),
      const SizedBox(height: Space.s2),
      Row(
        children: [
          const SizedBox(width: 32),
          for (final (color, name) in _figureSuits)
            Expanded(
              child: Semantics(
                label: name,
                child: Center(child: SuitMark(color, size: AppText.base)),
              ),
            ),
        ],
      ),
      for (final (figure, mark, name) in _figures)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Row(
            children: [
              SizedBox(width: 32, child: Text(mark, style: AppText.strong)),
              for (final (color, suitName) in _figureSuits)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: () {
                      final key = '$figure.$color';
                      final state = _state(key);
                      return CellBox(
                        name: '$name, $suitName: ${_label(state)}',
                        onTap: () => _change(key),
                        child: switch (state) {
                          'required' => const AppIconView(AppIcon.check),
                          'excluded' => const AppIconView(AppIcon.close),
                          _ => null,
                        },
                      );
                    }(),
                  ),
                ),
            ],
          ),
        ),
    ],
  );
}

/// Przejście: odzywka, do której przenosi się dalsza licytacja. Pole mówi, dokąd prowadzi (ścieżką i znaczeniem celu), a obok
/// stoją dwie komendy: pójść za nim i je usunąć. Wybiera się w oknie z całym drzewem, bo wybiera się miejsce, a nie wartość.
class ContinuationPicker extends StatelessWidget {
  const ContinuationPicker({super.key, required this.system, required this.node, required this.onChanged, required this.onGoTo});

  final EditableSystem system;
  final BidNode node;
  final ValueChanged<String?> onChanged;
  final ValueChanged<NodePath> onGoTo;

  @override
  Widget build(BuildContext context) {
    final target = findNodeById(system, node.continuationNodeId);
    final found = target == null ? null : getNode(system, target);
    return Row(
      children: [
        Expanded(
          child: Semantics(
            button: true,
            label: 'Wybierz odzywkę, do której przechodzi licytacja',
            child: PickerBox(
              onTap: () => _pick(context, target),
              child: found != null
                  ? ContinuationLabel(system: system, target: target!, node: found)
                  : Text(node.continuationNodeId == null ? 'brak przejścia' : 'przejście do odzywki, której już nie ma'),
            ),
          ),
        ),
        const SizedBox(width: Space.s2),
        AppButton(label: 'Przejdź do wskazanej odzywki', icon: AppIcon.arrowRight, iconOnly: true, onPressed: target == null ? null : () => onGoTo(target)),
        const SizedBox(width: Space.s2),
        AppButton(
          label: 'Usuń przejście',
          icon: AppIcon.trash,
          iconOnly: true,
          variant: ButtonVariant.danger,
          onPressed: node.continuationNodeId == null ? null : () => onChanged(null),
        ),
      ],
    );
  }

  Future<void> _pick(BuildContext context, NodePath? chosen) async {
    final picked = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => _ContinuationDialog(system: system, node: node, chosen: chosen),
      ),
    );
    if (picked != null) {
      onChanged(picked);
    }
  }
}

/// Całe drzewo jako miejsce wyboru. Odzywki, których wybrać nie można, zostają widoczne i tylko przygasają - usunięte zabrałyby
/// kontekst tym, które zostały. Zaznaczenie i zatwierdzenie to dwa ruchy, bo stuknięcie w drzewie służy też do rozglądania się.
class _ContinuationDialog extends StatefulWidget {
  const _ContinuationDialog({required this.system, required this.node, required this.chosen});

  final EditableSystem system;
  final BidNode node;
  final NodePath? chosen;

  @override
  State<_ContinuationDialog> createState() => _ContinuationDialogState();
}

class _ContinuationDialogState extends State<_ContinuationDialog> {
  late NodePath? _selection = widget.chosen;

  @override
  Widget build(BuildContext context) {
    final picked = _selection == null ? null : getNode(widget.system, _selection);
    final eligible = picked != null && canContinueTo(widget.node, picked);

    return AppScaffold(
      title: 'Wybierz przejście',
      leaveLabel: 'Odrzuć',
      leaveIcon: AppIcon.close,
      actions: [
        AppButton(
          label: 'Zaakceptuj',
          icon: AppIcon.check,
          variant: ButtonVariant.primary,
          onPressed: eligible ? () => Navigator.of(context).pop(picked.nodeId) : null,
        ),
      ],
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(Space.s3),
            child: picked == null
                ? const Text('Zaznacz w drzewie odzywkę, do której ma przejść licytacja.')
                : eligible
                ? ContinuationLabel(system: widget.system, target: _selection!, node: picked)
                : const PanelNote('Ta odzywka ma inną wartość albo należy do drugiego gracza.', error: true),
          ),
          const Divider(),
          // Bez edycji: to drzewo do czytania i wskazywania, a nie drugie miejsce, z którego edytuje się system.
          Expanded(
            child: BidTreeView(
              system: widget.system,
              selection: _selection,
              revealKey: 0,
              onSelect: (target) => setState(() => _selection = target),
              fade: (candidate) => !canContinueTo(widget.node, candidate),
            ),
          ),
        ],
      ),
    );
  }
}

/// Dokąd prowadzi przejście: ścieżka od korzenia do wskazanej odzywki i to, co ta odzywka znaczy.
class ContinuationLabel extends StatelessWidget {
  const ContinuationLabel({super.key, required this.system, required this.target, required this.node});

  final EditableSystem system;
  final NodePath target;
  final BidNode node;

  @override
  Widget build(BuildContext context) {
    final steps = [...ancestorNodes(system, target), node];
    final rootName = target.rootIndex < system.roots.length ? (system.roots[target.rootIndex].name ?? '') : '';

    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: rootName.length > 3 ? rootName.substring(0, 3) : rootName, style: AppText.strong),
          for (final step in steps) ...[TextSpan(text: ' › '), ...bidSpans(type: step.type, color: step.color, value: step.value, fontSize: AppText.small)],
          if ((node.condition ?? '').isNotEmpty) TextSpan(children: labelSpans('  ${node.condition}', AppText.small)),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }
}

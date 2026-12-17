import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../../ui/bridge.dart';
import '../../ui/controls.dart';
import '../../ui/icons.dart';
import '../../ui/theme.dart';
import 'choices.dart';

/// Listy wyboru wspólne dla ćwiczenia z botami, ćwiczenia we dwoje i filtrów symulacji - jedna lista czyta się i zachowuje
/// wszędzie tak samo.

Widget _bidThen(String? type, String? color, int? level, String rest) => Builder(
  builder: (context) => Text.rich(
    TextSpan(
      children: [
        ...bidSpans(type: type, color: color, value: level, fontSize: _size(context)),
        TextSpan(text: rest),
      ],
    ),
    maxLines: 2,
    overflow: TextOverflow.ellipsis,
  ),
);

/// Stopień pisma miejsca, w którym etykieta stoi - pozycja listy w arkuszu albo zamknięte pole na stronie.
double _size(BuildContext context) => DefaultTextStyle.of(context).style.fontSize ?? InPanel.fontSize;

class SystemPicker extends StatelessWidget {
  const SystemPicker({
    super.key,
    required this.systems,
    required this.systemId,
    required this.onChanged,
    this.enabled = true,
    this.placeholder = 'System',
    this.note,
  });

  final List<BiddingSystemSummary> systems;
  final String systemId;
  final ValueChanged<String> onChanged;
  final bool enabled;
  final String placeholder;

  /// Słowo o systemie, dopisywane za jego nazwą na liście (liczba odzywek w edytorze).
  final String Function(BiddingSystemSummary system)? note;

  @override
  Widget build(BuildContext context) => ComboBox<String>(
    title: 'System licytacyjny',
    value: systemId,
    enabled: enabled && systems.isNotEmpty,
    placeholder: systems.isEmpty ? 'Brak zapisanych systemów' : placeholder,
    options: [
      for (final system in systems)
        ComboOption(
          value: system.id,
          label: system.name,
          labelWidget: note == null
              ? null
              : Row(
                  children: [
                    Expanded(child: Text(system.name)),
                    Text(note!(system), style: const TextStyle(color: AppColors.textMuted)),
                  ],
                ),
          valueWidget: Text(system.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
    ],
    onChanged: onChanged,
  );
}

class OpeningPicker extends StatelessWidget {
  const OpeningPicker({super.key, required this.value, required this.openings, required this.onChanged, this.noneLabel = 'Wszystkie - karty bez warunków'});

  final String value;
  final List<OpeningChoice> openings;
  final ValueChanged<String> onChanged;
  final String noneLabel;

  @override
  Widget build(BuildContext context) => ComboBox<String>(
    title: 'Otwarcie',
    value: value,
    enabled: openings.isNotEmpty,
    options: [
      ComboOption(value: '', label: noneLabel),
      for (final choice in openings)
        ComboOption(
          value: choice.nodeId,
          label: '${choice.label} · ${choice.meaning}',
          labelWidget: _bidThen(choice.type, choice.color, choice.level, ' · ${choice.meaning}'),
        ),
    ],
    onChanged: onChanged,
  );
}

/// Obrona narysowana jak odzywka, za nią odzywki przeciwników, po których się ją robi, i znaczenie.
class DefencePicker extends StatelessWidget {
  const DefencePicker({super.key, required this.value, required this.defences, required this.onChanged, this.noneLabel = 'Bez obrony'});

  final String value;
  final List<DefenceChoice> defences;
  final ValueChanged<String> onChanged;
  final String noneLabel;

  @override
  Widget build(BuildContext context) => ComboBox<String>(
    title: 'Obrona',
    value: value,
    enabled: defences.isNotEmpty,
    options: [
      ComboOption(value: '', label: noneLabel),
      for (final choice in defences)
        ComboOption(
          value: choice.nodeId,
          label: '${choice.label} po ${choice.after.map((bid) => bid.label).join(', ')} · ${choice.meaning}',
          labelWidget: _DefenceLabel(choice: choice),
        ),
    ],
    onChanged: onChanged,
  );
}

class _DefenceLabel extends StatelessWidget {
  const _DefenceLabel({required this.choice});

  final DefenceChoice choice;

  /// 3NT potrafi odpowiadać na dziewięć odzywek - po trzech reszta jest tylko liczona.
  static const shownAfter = 3;

  @override
  Widget build(BuildContext context) {
    final shown = choice.after.take(shownAfter).toList();
    final hidden = choice.after.length - shown.length;
    final size = _size(context);

    return Text.rich(
      TextSpan(
        children: [
          ...bidSpans(type: choice.type, color: choice.color, value: choice.level, fontSize: size),
          const TextSpan(text: ' po '),
          for (var index = 0; index < shown.length; index++) ...[
            if (index > 0) const TextSpan(text: ', '),
            ...bidSpans(type: shown[index].type, color: shown[index].color, value: shown[index].level, fontSize: size),
          ],
          if (hidden > 0) TextSpan(text: ' +$hidden'),
          TextSpan(text: ' · ${choice.meaning}'),
        ],
      ),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    );
  }
}

/// Lista konwencji. Za każdą nazwą - gdzie się pojawia. Przytrzymanie pozycji (albo stuknięcie w liczbę) pokazuje pełną listę
/// otwarć. Konwencja, do której nie prowadzi żadna gałąź, jest czerwona i nie da się jej wybrać.
class ConventionPicker extends StatelessWidget {
  const ConventionPicker({super.key, required this.value, required this.conventions, required this.onChanged, this.noneLabel = 'Bez konwencji'});

  final String value;
  final List<ConventionChoice> conventions;
  final ValueChanged<String> onChanged;
  final String noneLabel;

  @override
  Widget build(BuildContext context) {
    void details(ConventionChoice choice) => _showOpenings(context, choice);

    return ComboBox<String>(
      title: 'Konwencja',
      value: value,
      enabled: conventions.isNotEmpty,
      options: [
        ComboOption(value: '', label: noneLabel),
        for (final choice in conventions)
          () {
            final place = placeOf(choice);
            return ComboOption(
              value: choice.key,
              label: '${choice.label} · ${placeText(place)}',
              labelWidget: _ConventionLabel(choice: choice, place: place, onDetails: choice.openings.isEmpty ? null : () => details(choice)),
              valueWidget: _ConventionLabel(choice: choice, place: place),
              disabled: place.kind == PlaceKind.unreachable,
              onLongPress: choice.openings.isEmpty ? null : () => details(choice),
            );
          }(),
      ],
      onChanged: onChanged,
    );
  }

  static void _showOpenings(BuildContext context, ConventionChoice choice) {
    showAppDialog<void>(
      context,
      title: choice.label,
      builder: (_) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('Konwencja pojawia się w licytacji po tych otwarciach:'),
          const SizedBox(height: Space.s2),
          for (final opening in choice.openings)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Text.rich(
                TextSpan(
                  children: [
                    const TextSpan(text: '•  '),
                    ...bidSpans(type: opening.type, color: opening.color, value: opening.level, fontSize: AppText.sm),
                    TextSpan(text: ' · ${opening.meaning}'),
                  ],
                ),
              ),
            ),
          if (choice.defence) const Padding(padding: EdgeInsets.only(top: 2), child: Text('•  oraz w obronie, po otwarciu przeciwników')),
        ],
      ),
      actions: (dialogContext) => [AppButton(label: 'Zamknij', icon: AppIcon.close, onPressed: () => Navigator.of(dialogContext).pop())],
    );
  }
}

class _ConventionLabel extends StatelessWidget {
  const _ConventionLabel({required this.choice, required this.place, this.onDetails});

  final ConventionChoice choice;
  final ConventionPlace place;
  final VoidCallback? onDetails;

  @override
  Widget build(BuildContext context) {
    final size = _size(context);
    final unreachable = place.kind == PlaceKind.unreachable;
    final muted = TextStyle(color: unreachable ? AppColors.danger : AppColors.textMuted);

    InlineSpan more(String text) => onDetails == null
        ? TextSpan(text: text)
        : WidgetSpan(
            alignment: PlaceholderAlignment.baseline,
            baseline: TextBaseline.alphabetic,
            child: GestureDetector(
              onTap: onDetails,
              child: Text(
                text,
                style: TextStyle(fontSize: size, color: AppColors.accent, decoration: TextDecoration.underline, decorationColor: AppColors.accent),
              ),
            ),
          );

    final rest = <InlineSpan>[
      const TextSpan(text: ' · '),
      ...switch (place.kind) {
        PlaceKind.single => [
          ...bidSpans(type: place.opening!.type, color: place.opening!.color, value: place.opening!.level, fontSize: size),
          TextSpan(text: ' · ${place.opening!.meaning}${place.defence ? ' · także w obronie' : ''}'),
        ],
        PlaceKind.variants => [
          ...bidSpans(type: place.opening!.type, color: place.opening!.color, value: place.opening!.level, fontSize: size),
          const TextSpan(text: ' · '),
          more(place.text),
          if (place.defence) const TextSpan(text: ' i obrona'),
        ],
        PlaceKind.several => [more(place.text), if (place.defence) const TextSpan(text: ' i obrona')],
        PlaceKind.defence || PlaceKind.unreachable => [TextSpan(text: placeText(place))],
      },
    ];

    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: choice.label),
          TextSpan(style: muted, children: rest),
        ],
      ),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    );
  }
}

import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/models.dart';
import '../../ui/choice.dart';
import '../../ui/controls.dart';
import '../../ui/icons.dart';
import '../../ui/motion.dart';
import '../../ui/suits.dart';
import '../../ui/theme.dart';
import '../../ui/tiles.dart';
import 'openings_flow.dart';
import 'systems_controller.dart';

/// Skrót systemu w karcie, którą wyciąga się jak z bidding boxa. Zwinięta pokazuje opis i otwarcia na wysokości jednego, a na jej
/// dolnej krawędzi leżą przyciski ekranu. Pociągnięta w górę rośnie za palcem w obie strony, odsłania resztę systemu i wypycha
/// przyciski dołem; pociągnięta w dół - wraca.
///
/// Zwinięta ma tyle wysokości, ile potrzebuje treść, ale nie więcej, niż zostawia `above`. Dół stoi w miejscu, zmienia się góra.
class SystemCard extends StatelessWidget {
  const SystemCard(this.system, {super.key, required this.above, required this.below, required this.actionsHeight, required this.actions});

  final SystemDigest system;

  /// Najmniejsza pusta przestrzeń nad zwiniętą kartą i ta pod przyciskami.
  final double above;
  final double below;
  final double actionsHeight;
  final Widget actions;

  static const _gap = Space.s3;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final BoxConstraints(maxWidth: outer, maxHeight: height) = constraints;
      final width = outer - 2 * Space.s4;
      final column = (width - _gap) / 2;

      // Wszystko, co w zwiniętej karcie nie jest opisem ani otwarciami: uchwyt, marginesy i dół zasłonięty przez przyciski.
      final frame = BidBoxCard.handleHeight(context) + 2 * Space.s4 + actionsHeight / 2;
      final room = height - above - below - actionsHeight / 2 - frame;

      double summaryHeight(int? maxLines) =>
          system.summary.isEmpty ? 0 : measureHeight(context, TextSpan(children: labelSpans(system.summary, AppText.small)), width, maxLines: maxLines) + _gap;

      final flow = OpeningsFlow.fit(
        system.openings,
        room: room - summaryHeight(null),
        tightRoom: room - summaryHeight(1),
        gap: _gap,
        heightOf: (card, {required wide, most}) => FactCard(card, most: most).measure(context, wide ? width : column),
      );
      final content = summaryHeight(flow.tight ? 1 : null) + flow.height;
      final collapsed = (1 - (above + max(0, room - content)) / height).clamp(0.0, 1.0);

      return _PulledCard(card: this, flow: flow, collapsed: collapsed, height: height);
    },
  );
}

class _PulledCard extends StatefulWidget {
  const _PulledCard({required this.card, required this.flow, required this.collapsed, required this.height});

  final SystemCard card;
  final OpeningsFlow flow;

  /// Jaką część widoku zajmuje zwinięta karta i jak wysoki jest widok.
  final double collapsed;
  final double height;

  /// Dół karty wyciągniętej w danym stopniu, od dołu widoku.
  double bottom(double pulled) => (1 - pulled) * (card.below + card.actionsHeight / 2);

  /// Góra karty wyciągniętej w danym stopniu, od góry widoku.
  double top(double pulled) => (1 - pulled) * (1 - collapsed) * height;

  @override
  State<_PulledCard> createState() => _PulledCardState();
}

class _PulledCardState extends State<_PulledCard> with SingleTickerProviderStateMixin {
  /// Jak daleko karta jest wyciągnięta: od 0 (zwinięta) do 1.
  final _pulled = ValueNotifier(0.0);

  /// Przejście z karty poprzedniego systemu: krawędzie dojeżdżają z miejsca, w którym stały.
  late final _change = AnimationController(vsync: this, duration: Motion.shape, value: 1);
  ({String title, double top, double bottom, double pulled})? _from;

  late final _moving = Listenable.merge([_pulled, _change]);

  /// Karta właśnie zmieniła system. Tylko wtedy tekst się pisze - po powrocie na zakładkę i przy rozwijaniu po prostu jest.
  bool _switched = false;

  double get _left => 1 - Curves.easeInOutCubic.transform(_change.value);

  @override
  void didUpdateWidget(_PulledCard old) {
    super.didUpdateWidget(old);
    final pulled = _pulled.value;
    if (old.card.system.systemId != widget.card.system.systemId) {
      _from = (title: old.card.system.name, top: old.top(pulled), bottom: old.bottom(pulled), pulled: pulled);
      _pulled.value = 0;
      _switched = true;
      if (!MediaQuery.disableAnimationsOf(context)) {
        _change.forward(from: 0);
      }
    } else if (old.collapsed != widget.collapsed) {
      _pulled.value = 0;
      _switched = false;
    }
  }

  @override
  void dispose() {
    _change.dispose();
    _pulled.dispose();
    super.dispose();
  }

  bool _onDrag(DraggableScrollableNotification drag) {
    final way = drag.maxExtent - drag.minExtent;
    _pulled.value = way <= 0 ? 0 : ((drag.extent - drag.minExtent) / way).clamp(0.0, 1.0);
    return true;
  }

  static Future<void> _choose(BuildContext context) async {
    final controller = context.read<SystemsController>();
    final id = await showChoice<String>(
      context,
      label: 'Twój system',
      choices: [
        for (final system in controller.systems)
          (value: system.id, label: system.name, child: null, current: system.id == controller.chosen?.id, enabled: true, onLongPress: null),
      ],
    );
    if (id != null && id != controller.chosen?.id) {
      await controller.choose(id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final SystemCard(:below, :actionsHeight, :actions, :system) = widget.card;

    return Stack(
      fit: StackFit.expand,
      children: [
        NotificationListener<DraggableScrollableNotification>(
          onNotification: _onDrag,
          child: DraggableScrollableSheet(
            key: ValueKey((system.systemId, widget.collapsed)),
            initialChildSize: widget.collapsed,
            minChildSize: widget.collapsed,
            snap: true,
            builder: (context, controller) => AnimatedBuilder(animation: _moving, builder: (context, _) => _card(context, controller, _pulled.value, _left)),
          ),
        ),
        AnimatedBuilder(
          animation: _moving,
          builder: (context, child) => Positioned(
            left: 0,
            right: 0,
            bottom: below - max(_pulled.value, _left * (_from?.pulled ?? 0)) * (below + actionsHeight),
            height: actionsHeight,
            child: child!,
          ),
          child: actions,
        ),
      ],
    );
  }

  Widget _column(List<Widget> children) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: SystemCard._gap, children: children);

  Widget _card(BuildContext context, ScrollController controller, double pulled, double left) {
    final SystemCard(:system, :actionsHeight) = widget.card;
    final covered = (1 - pulled) * actionsHeight / 2;
    final cut = pulled == 0 && widget.flow.tight;

    final openings = _column([
      if (system.summary.isNotEmpty) SuitedText(system.summary, maxLines: cut ? 1 : null, overflow: cut ? TextOverflow.ellipsis : null),
      OpeningsView(widget.flow, cut: cut),
    ]);

    final from = left > 0 ? _from : null;
    final (top, bottom) = (widget.top(pulled), widget.bottom(pulled));
    final rise = from == null ? 0.0 : left * (top - from.top);
    final tall = from == null ? null : widget.height - top + rise;

    // Panel stoi już w nowym miejscu, a karta w trakcie przejścia wystaje ponad niego albo jeszcze go nie wypełnia.
    return OverflowBox(
      alignment: Alignment.bottomCenter,
      minHeight: tall,
      maxHeight: tall,
      child: Padding(
        padding: EdgeInsets.only(bottom: from == null ? bottom : bottom + left * (from.bottom - bottom)),
        child: BidBoxCard(
          from: from == null ? null : (from.title, left),
          title: system.name,
          typed: _switched,
          corner: AppButton(label: 'Zmień system', icon: AppIcon.swap, iconOnly: true, framed: false, onPressed: () => _choose(context)),
          controller: controller,
          // Ostatni wiersz musi dać się wysunąć nad przyciski, dopóki leżą na karcie.
          padding: EdgeInsets.fromLTRB(Space.s4, Space.s4, Space.s4, Space.s4 + covered),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: SystemCard._gap,
            children: [
              if (_switched) TypedText(child: openings) else openings,
              if (pulled > 0)
                _column([
                  for (final section in system.sections) ...[
                    SectionTitle(section.title),
                    for (final card in section.cards) FactCard(card),
                    if (section.tags.isNotEmpty) SuitedText(section.tags.join(', ')),
                  ],
                ]),
            ],
          ),
        ),
      ),
    );
  }
}

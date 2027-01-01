import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../core/models.dart';
import 'box.dart';
import 'bridge.dart';
import 'controls.dart';
import 'icons.dart';
import 'motion.dart';
import 'suits.dart';
import 'theme.dart';

/// Wiersz listy: coś z lewej, nazwa z dopiskiem, coś z prawej.
class ListCard extends StatelessWidget {
  const ListCard({super.key, required this.title, required this.onTap, this.leading, this.subtitle, this.trailing});

  final String title;
  final String? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      button: true,
      child: Box(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(Space.s3),
          child: Row(
            spacing: Space.s3,
            children: [
              ?leading,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SuitedText(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.heading),
                    if (subtitle != null) SuitedText(subtitle!, maxLines: 1, overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
              ?trailing,
            ],
          ),
        ),
      ),
    ),
  );
}

/// Ustalenie: odzywki z nazwą konwencji albo sama nazwa, a pod spodem jak jest. Kilka znaczeń to kilka możliwości, każda w
/// swoim wierszu.
class FactCard extends StatelessWidget {
  const FactCard(this.card, {super.key, this.most});

  final DigestCard card;

  /// Ucięta: najwyżej tyle znaczeń, każde w jednym wierszu.
  final int? most;

  /// Wysokość przy podanej szerokości - zanim karta stanie na ekranie.
  double measure(BuildContext context, double width) {
    final lines = most == null ? null : 1;
    return [
      TextSpan(style: AppText.strong, children: _title),
      for (final meaning in _meanings) TextSpan(children: labelSpans(meaning, AppText.small)),
    ].fold(0.0, (height, text) => height + measureHeight(context, text, width, maxLines: lines));
  }

  List<String> get _meanings {
    final all = card.meanings;
    return most == null || all.length <= most! ? all : [...all.take(most! - 1), '${all[most! - 1]} …'];
  }

  /// Jeden tekst, a nie kilka obok siebie - tylko wtedy wszystkie znaki stoją na wspólnej linii pisma. Kolory z tej samej
  /// wysokości dzielą jedną cyfrę.
  List<InlineSpan> get _title => [
    for (final (index, call) in card.calls.indexed) ...[
      if (index > 0 && !_sharesLevel(index)) const TextSpan(text: ' '),
      ...bidSpans(type: call.type, color: call.color, value: _sharesLevel(index) ? null : call.value, fontSize: AppText.small),
    ],
    if (card.title != null) ...[if (card.calls.isNotEmpty) const TextSpan(text: ' '), ...labelSpans(card.title!, AppText.small)],
  ];

  bool _sharesLevel(int index) => index > 0 && card.calls[index].value != null && card.calls[index].value == card.calls[index - 1].value;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text.rich(
        TextSpan(style: AppText.strong, children: _title),
        maxLines: most == null ? null : 1,
        overflow: most == null ? null : TextOverflow.ellipsis,
      ),
      for (final meaning in _meanings) SuitedText(meaning, maxLines: most == null ? null : 1, overflow: most == null ? null : TextOverflow.ellipsis),
    ],
  );
}

/// Karta o kształcie tej z bidding boxa: w lewym górnym rogu uchwyt z nazwą, za nim krawędź opada pod kątem 60 stopni. Nad niższą,
/// prawą stroną, już poza kartą, stoi `corner`. Uchwyt należy do przewijanej treści, więc ciągnąć można i za niego.
class BidBoxCard extends StatelessWidget {
  const BidBoxCard({super.key, required this.title, required this.corner, required this.controller, required this.padding, required this.child, this.from});

  final String title;
  final Widget corner;
  final ScrollController controller;
  final EdgeInsets padding;
  final Widget child;

  /// Nazwa poprzedniej karty i ile jeszcze zostało do przejścia z niej (od 1 do 0) - uchwyt zmienia szerokość płynnie.
  final (String, double)? from;

  static const _handle = 56.0;
  static const _shortest = 120.0;

  static double handleHeight(BuildContext context) => max(_handle, MediaQuery.textScalerOf(context).scale(AppText.title.fontSize!) * 1.5 + Space.s4);

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final scaler = MediaQuery.textScalerOf(context);
      final height = handleHeight(context);
      final slope = height / tan(pi / 3);
      final style = DefaultTextStyle.of(context).style.merge(AppText.title);
      final longest = constraints.maxWidth - slope - ButtonSize.normal.height;
      (String, double) fit(String title) {
        final name = shortenName(title, (text) => measureText(text, style, scaler) + 2 * Space.s4 <= longest);
        return (name, min(max(_shortest, measureText(name, style, scaler) + 2 * Space.s4), longest));
      }

      final (name, width) = fit(title);
      final drawn = switch (from) {
        (final old, final left) when left > 0 => width + left * (fit(old).$2 - width),
        _ => width,
      };

      return CustomPaint(
        foregroundPainter: _BidBoxOutline(handle: Size(drawn, height), slope: slope, color: AppColors.ink(context)),
        child: CustomScrollView(
          controller: controller,
          slivers: [
            PinnedHeaderSliver(
              child: Container(
                height: height,
                color: AppColors.paper(context),
                child: Row(
                  children: [
                    // Dłuższa nazwa odsłania się razem z uchwytem, który dopiero się do niej rozszerza.
                    ClipPath(
                      clipper: _HandleClip(width: drawn, slope: slope),
                      child: SizedBox(
                        width: width,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: Space.s4),
                          child: LinesIn(
                            key: ValueKey(title),
                            child: Semantics(
                              label: title,
                              excludeSemantics: true,
                              child: SuitedText(name, maxLines: 1, overflow: TextOverflow.clip, style: AppText.title),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const Spacer(),
                    corner,
                  ],
                ),
              ),
            ),
            SliverPadding(
              padding: padding,
              sliver: SliverToBoxAdapter(child: child),
            ),
          ],
        ),
      );
    },
  );
}

class _HandleClip extends CustomClipper<Path> {
  const _HandleClip({required this.width, required this.slope});

  final double width;
  final double slope;

  @override
  Path getClip(Size size) => Path()..addPolygon([Offset.zero, Offset(width, 0), Offset(width + slope, size.height), Offset(0, size.height)], true);

  @override
  bool shouldReclip(_HandleClip old) => old.width != width || old.slope != slope;
}

class _BidBoxOutline extends CustomPainter {
  const _BidBoxOutline({required this.handle, required this.slope, required this.color});

  final Size handle;
  final double slope;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const half = 0.5;
    final (right, bottom) = (size.width - half, size.height - half);
    canvas.drawPath(
      Path()..addPolygon([
        const Offset(half, half),
        Offset(handle.width, half),
        Offset(handle.width + slope, handle.height),
        Offset(right, handle.height),
        Offset(right, bottom),
        Offset(half, bottom),
      ], true),
      Paint()
        ..color = color
        ..strokeWidth = 1
        ..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(_BidBoxOutline old) => old.handle != handle || old.slope != slope || old.color != color;
}

/// Widok, który nie ma czego pokazać: nie dostał odpowiedzi albo jest pusty.
class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.text, this.action});

  final AppIcon icon;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(Space.s5),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: Space.s4,
        children: [
          AppIconView(icon),
          SuitedText(text, textAlign: TextAlign.center),
          ?action,
        ],
      ),
    ),
  );
}

/// Naklejki jedna za drugą, łamane do kolejnych wierszy.
class TagWrap extends StatelessWidget {
  const TagWrap(this.tags, {super.key});

  final List<String> tags;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: Space.s1,
    runSpacing: Space.s1,
    children: [for (final tag in tags) Tag(child: SuitedText(tag))],
  );
}

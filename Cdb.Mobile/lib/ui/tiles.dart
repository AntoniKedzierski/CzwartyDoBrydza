import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/models.dart';
import 'bridge.dart';
import 'glass.dart';
import 'icons.dart';
import 'motion.dart';
import 'theme.dart';

/// Kolor kafla. `primary` jest jeden na widok - to on ma przyciągnąć wzrok.
enum TileTone {
  primary,
  strong,
  soft,
  glass;

  /// `null` - kafel ze szkła.
  List<Color>? get colors => switch (this) {
    TileTone.primary => [AppColors.primary, AppColors.primaryEnd],
    TileTone.strong => [AppColors.strong, AppColors.deepen(AppColors.strong)],
    TileTone.soft => [AppColors.soft, AppColors.deepen(AppColors.soft)],
    TileTone.glass => null,
  };

  /// Napis stoi w połowie gradientu, więc do niego dobiera się jego kolor.
  Color get foreground => switch (colors) {
    [final from, final to] => AppColors.on(Color.lerp(from, to, 0.5)!),
    _ => AppColors.textPrimary,
  };
}

/// Duży kafel akcji: medalion z ikonką, nazwa na dole i ta sama ikonka jako ogromny znak wodny ucięty krawędzią. Wypełnia
/// miejsce, które dostanie - kwadrat w siatce albo szeroki pas.
class ActionTile extends StatelessWidget {
  const ActionTile({super.key, required this.icon, required this.title, required this.onTap, this.subtitle, this.tone = TileTone.glass});

  final AppIcon icon;
  final String title;
  final String? subtitle;

  /// Bez akcji kafel jest zapowiedzią i sam to mówi.
  final VoidCallback? onTap;
  final TileTone tone;

  static const _radius = Radii.xl;

  @override
  Widget build(BuildContext context) {
    final colors = tone.colors;
    final foreground = tone.foreground;

    final subtitle = onTap == null ? 'Wkrótce' : this.subtitle;

    return Semantics(
      button: true,
      enabled: onTap != null,
      label: subtitle == null ? title : '$title. $subtitle',
      onTap: onTap,
      excludeSemantics: true,
      child: Pressable(
        onTap: onTap,
        shape: squircle(_radius),
        haptic: HapticFeedback.lightImpact,
        surface: (child) => colors == null
            ? GlassSurface(radius: _radius, blur: false, child: child)
            : DecoratedBox(
                decoration: squircleBox(
                  radius: _radius,
                  gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: colors),
                ),
                child: child,
              ),
        child: ClipRSuperellipse(
          borderRadius: BorderRadius.circular(_radius),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final mark = constraints.biggest.shortestSide * 0.95;
              return Stack(
                children: [
                  Positioned(
                    right: -mark * 0.22,
                    bottom: -mark * 0.16,
                    child: Transform.rotate(
                      angle: -0.2,
                      // Przezroczystość całości, nie koloru - kreski ikonki nachodzą na siebie.
                      child: Opacity(
                        opacity: 0.1,
                        child: AppIconView(icon, size: mark, color: foreground),
                      ),
                    ),
                  ),
                  Positioned.fill(
                    child: Padding(
                      padding: const EdgeInsets.all(Space.s4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          IconMedallion(icon, color: foreground),
                          const Spacer(),
                          Text(
                            title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: AppText.lg, fontWeight: FontWeight.w800, height: 1.2, color: foreground),
                          ),
                          if (subtitle != null)
                            Text(
                              subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: AppText.sm, height: 1.4, color: foreground.withValues(alpha: 0.85)),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Ikonka na małej płytce.
class IconMedallion extends StatelessWidget {
  const IconMedallion(this.icon, {super.key, this.color, this.size = 44});

  final AppIcon icon;
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final tint = color ?? AppColors.highlight;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: squircleBox(radius: size * 0.34, color: tint.withValues(alpha: 0.13)),
      child: AppIconView(icon, size: size * 0.52, color: tint),
    );
  }
}

/// Wiersz listy jako mocno zaokrąglona karta: coś z lewej, nazwa z dopiskiem, coś z prawej.
class ListCard extends StatelessWidget {
  const ListCard({super.key, required this.title, required this.onTap, this.leading, this.subtitle, this.trailing});

  final String title;
  final String? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;

  static const height = 76.0;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      button: true,
      child: Pressable(
        onTap: onTap,
        shape: squircle(Radii.xl),
        scale: 0.97,
        surface: (child) => GlassSurface(radius: Radii.xl, blur: false, child: child),
        child: Container(
          constraints: const BoxConstraints(minHeight: height),
          padding: const EdgeInsets.symmetric(horizontal: Space.s4, vertical: Space.s3),
          child: Row(
            children: [
              if (leading != null) ...[leading!, const SizedBox(width: Space.s3)],
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: AppText.base, fontWeight: FontWeight.w700),
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: AppText.sm, color: AppColors.textSoft),
                      ),
                  ],
                ),
              ),
              if (trailing != null) ...[const SizedBox(width: Space.s3), trailing!],
            ],
          ),
        ),
      ),
    ),
  );
}

/// Puste miejsce na końcu listy, w którym powstanie następna pozycja.
class DashedCard extends StatelessWidget {
  const DashedCard({super.key, required this.label, required this.onTap, this.icon = AppIcon.plus});

  final String label;
  final AppIcon icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      button: true,
      child: Pressable(
        onTap: onTap,
        shape: squircle(Radii.xl),
        scale: 0.97,
        surface: (child) => DecoratedBox(
          decoration: ShapeDecoration(
            shape: DashedSquircleBorder(
              borderRadius: BorderRadius.circular(Radii.xl),
              side: BorderSide(color: AppColors.accent, width: 1.5),
            ),
          ),
          child: child,
        ),
        child: SizedBox(
          height: ListCard.height,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AppIconView(icon, size: 20, color: AppColors.accentBright),
              const SizedBox(width: Space.s2),
              Text(
                label,
                style: TextStyle(fontSize: AppText.base, fontWeight: FontWeight.w700, color: AppColors.accentBright),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Kto to jest: pierwsza litera na płytce i kropka obecności, kiedy jest co pokazać.
class Avatar extends StatelessWidget {
  const Avatar({super.key, required this.name, this.size = 48, this.status, this.dimmed = false, this.radius});

  final String name;
  final double size;
  final Color? status;
  final bool dimmed;

  /// Kiedy awatar stoi w rogu czegoś zaokrąglonego i ma iść równo z nim.
  final double? radius;

  @override
  Widget build(BuildContext context) {
    final initial = name.isEmpty ? '?' : name.characters.first.toUpperCase();
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              alignment: Alignment.center,
              decoration: squircleBox(
                radius: radius ?? size * 0.36,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: dimmed ? [AppColors.borderStrong, AppColors.surfaceHover] : [AppColors.highlight, AppColors.strong],
                ),
              ),
              child: Text(
                initial,
                textScaler: TextScaler.noScaling,
                style: TextStyle(
                  fontSize: size * 0.44,
                  fontWeight: FontWeight.w800,
                  height: 1,
                  color: dimmed ? AppColors.textSoft : AppColors.on(Color.lerp(AppColors.highlight, AppColors.strong, 0.5)!),
                ),
              ),
            ),
            if (status != null)
              Positioned(
                right: -2,
                bottom: -2,
                child: Container(
                  width: size * 0.3,
                  height: size * 0.3,
                  decoration: BoxDecoration(
                    color: status,
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.surfaceBase, width: 2.5),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Zalogowany w rogu ekranu: awatar z nazwą na szkle.
class ProfileChip extends StatelessWidget {
  const ProfileChip({super.key, required this.name, required this.onTap});

  final String name;
  final VoidCallback? onTap;

  static const _size = ButtonSize.normal;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Użytkownik: $name',
    onTap: onTap,
    excludeSemantics: true,
    child: Pressable(
      onTap: onTap,
      shape: squircle(_size.height / 2),
      surface: (child) => GlassSurface(radius: _size.height / 2, child: child),
      child: SizedBox(
        height: _size.height,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(width: 5),
            Avatar(name: name, size: _size.height - 10, radius: _size.height / 2 - 5),
            const SizedBox(width: Space.s2),
            Flexible(
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: _size.fontSize, fontWeight: FontWeight.w700),
              ),
            ),
            SizedBox(width: _size.padding),
          ],
        ),
      ),
    ),
  );
}

/// Próbki kolorów obok siebie.
class Swatches extends StatelessWidget {
  const Swatches(this.colors, {super.key});

  final List<Color> colors;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: Space.s1,
    children: [
      for (final color in colors)
        Container(
          width: 24,
          height: 24,
          decoration: squircleBox(
            radius: Radii.xs,
            color: color,
            side: const BorderSide(color: Color(0x33FFFFFF)),
          ),
        ),
    ],
  );
}

/// Układ na całą wysokość, który zaczyna się przewijać dopiero wtedy, gdy ekran jest niższy niż `minHeight` (rosnące razem
/// z czcionką systemu).
class FillOrScroll extends StatelessWidget {
  const FillOrScroll({super.key, required this.minHeight, required this.child});

  final double minHeight;
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => SingleChildScrollView(
      child: SizedBox(height: math.max(constraints.maxHeight, MediaQuery.textScalerOf(context).scale(minHeight)), child: child),
    ),
  );
}

/// Ustalenie: odzywki z nazwą konwencji albo sama nazwa, a pod spodem jak jest. Kilka znaczeń to kilka możliwości, każda w
/// swoim wierszu; jedno może się złamać, ale tylko między warunkami.
class FactCard extends StatelessWidget {
  const FactCard(this.card, {super.key});

  final DigestCard card;

  static const _titleSize = AppText.sm;

  static final _insideCondition = RegExp(r'(?<!,) (?!(i|lub) )');

  /// Spacja twarda wszędzie poza miejscami, w których wolno złamać opis odzywki.
  static String unbroken(String meaning) => meaning.replaceAll(_insideCondition, '\u00a0');

  /// Jeden tekst, a nie kilka obok siebie - tylko wtedy wszystkie znaki stoją na wspólnej linii pisma. Kolory z tej samej
  /// wysokości dzielą jedną cyfrę.
  List<InlineSpan> get _title => [
    for (final (index, call) in card.calls.indexed) ...[
      if (index > 0) WidgetSpan(child: SizedBox(width: _sharesLevel(index) ? _titleSize * 0.14 : Space.s2)),
      ...bidSpans(type: call.type, color: call.color, value: _sharesLevel(index) ? null : call.value, fontSize: _titleSize),
    ],
    if (card.title != null) ...[if (card.calls.isNotEmpty) const WidgetSpan(child: SizedBox(width: Space.s2)), ...labelSpans(card.title!, _titleSize)],
  ];

  bool _sharesLevel(int index) => index > 0 && card.calls[index].value != null && card.calls[index].value == card.calls[index - 1].value;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(fontSize: AppText.xs - 1, color: AppColors.textSoft);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Space.s3, vertical: Space.s2),
      decoration: squircleBox(radius: Radii.md, color: AppColors.surfaceBase.withValues(alpha: 0.6)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: Space.s1,
        children: [
          // `IntrinsicWidth` nie pozwala zwęzić karty poniżej jednej linijki tego, co w nim stoi.
          IntrinsicWidth(
            child: Text.rich(
              TextSpan(
                style: const TextStyle(fontSize: _titleSize, fontWeight: FontWeight.w700),
                children: _title,
              ),
            ),
          ),
          if (card.meanings.length == 1)
            SuitedText(card.calls.isEmpty ? card.meanings.single : unbroken(card.meanings.single), style: style)
          else
            for (final meaning in card.meanings) IntrinsicWidth(child: SuitedText(meaning, style: style)),
        ],
      ),
    );
  }
}

/// Sama nazwa, bez opisu.
class TagChip extends StatelessWidget {
  const TagChip(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: Space.s2, vertical: 4),
    decoration: squircleBox(radius: Radii.sm, color: const Color(0x24F3F3F3)),
    child: SuitedText(
      text,
      style: const TextStyle(fontSize: AppText.xs, fontWeight: FontWeight.w400, height: 1.2),
    ),
  );
}

/// Chipy jeden za drugim, łamane do kolejnych wierszy.
class TagWrap extends StatelessWidget {
  const TagWrap(this.tags, {super.key});

  final List<String> tags;

  @override
  Widget build(BuildContext context) => Wrap(spacing: Space.s2, runSpacing: Space.s2, children: [for (final tag in tags) TagChip(tag)]);
}

/// Widok, który nie ma czego pokazać: jeszcze wczytuje, nie dostał odpowiedzi albo jest pusty.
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
        children: [
          IconMedallion(icon),
          const SizedBox(height: Space.s4),
          Text(
            text,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: AppText.base, height: 1.45, color: AppColors.textSoft),
          ),
          if (action != null)
            Padding(
              padding: const EdgeInsets.only(top: Space.s4),
              child: action,
            ),
        ],
      ),
    ),
  );
}

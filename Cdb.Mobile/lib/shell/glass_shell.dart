import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../ui/background.dart';
import '../ui/glass.dart';
import '../ui/icons.dart';
import '../ui/theme.dart';

/// Jeden widok shella: zakładka, treść i ewentualna komenda, która na czas tego widoku staje w nagłówku.
class ShellView {
  const ShellView({required this.icon, required this.label, required this.body, this.action});

  final AppIcon icon;
  final String label;
  final Widget body;
  final Widget? action;
}

/// Shell: szklany nagłówek i szklany pasek zakładek nad widokami, które przesuwa się palcem albo wybiera z paska.
///
/// Shell jest jedną trasą nawigatora, więc wszystko, co otwiera się z widoku, przykrywa go w całości. Miejsce zajęte przez
/// nagłówek i pasek widoki dostają jako `MediaQuery.padding` - wystarczy im `SafeArea`, a lista może przewijać się pod szkłem.
class GlassShell extends StatefulWidget {
  const GlassShell({super.key, required this.views, required this.leading, required this.trailing, this.initial = 0});

  final List<ShellView> views;
  final Widget leading;
  final Widget trailing;
  final int initial;

  @override
  State<GlassShell> createState() => _GlassShellState();
}

class _GlassShellState extends State<GlassShell> with SingleTickerProviderStateMixin {
  late final _pages = PageController(initialPage: widget.initial);
  late final _position = AnimationController.unbounded(vsync: this, value: widget.initial.toDouble());
  late int _index = widget.initial;

  /// Przejazd z paska mija widoki po drodze - nie są wyborem, więc nie mają ani drgnąć, ani zmieniać nagłówka.
  bool _travelling = false;
  int _trip = 0;

  static const _headerHeight = 44.0;

  @override
  void initState() {
    super.initState();
    _pages.addListener(() => _position.value = _pages.page ?? _index.toDouble());
  }

  @override
  void dispose() {
    _pages.dispose();
    _position.dispose();
    super.dispose();
  }

  void _settle(int index) {
    if (index == _index) {
      return;
    }
    HapticFeedback.selectionClick();
    setState(() => _index = index);
  }

  Future<void> _go(int index) async {
    _settle(index);
    if (MediaQuery.disableAnimationsOf(context)) {
      _pages.jumpToPage(index);
      return;
    }
    final trip = ++_trip;
    _travelling = true;
    await _pages.animateToPage(index, duration: const Duration(milliseconds: 380), curve: Motion.easeOut);
    // Palec mógł przerwać przejazd w połowie, a następne stuknięcie - zacząć nowy.
    if (mounted && trip == _trip) {
      _travelling = false;
      _settle(_pages.page?.round() ?? index);
    }
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final top = media.padding.top + Space.s2;
    final bottom = math.max(media.padding.bottom, Space.s3);
    final padding = media.padding.copyWith(top: top + _headerHeight + Space.s4, bottom: bottom + GlassTabBar.height + Space.s4);
    final action = widget.views[_index].action;

    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          const AmbientBackground(),
          MediaQuery(
            data: media.copyWith(padding: padding),
            child: PageView(
              controller: _pages,
              physics: const PageScrollPhysics(parent: BouncingScrollPhysics()),
              onPageChanged: (index) => _travelling ? null : _settle(index),
              children: [for (final view in widget.views) view.body],
            ),
          ),
          _EdgeFade(height: top + _headerHeight + Space.s3, top: true),
          _EdgeFade(height: bottom + GlassTabBar.height, top: false),
          BackdropGroup(
            child: Padding(
              padding: EdgeInsets.fromLTRB(Space.s4 + media.padding.left, top, Space.s4 + media.padding.right, bottom),
              child: Column(
                children: [
                  SizedBox(
                    height: _headerHeight,
                    child: Row(
                      children: [
                        Expanded(
                          child: Align(alignment: Alignment.centerLeft, child: widget.leading),
                        ),
                        // Skala zamiast przenikania: przezroczystość odcina szkłu to, co ma pod spodem.
                        AnimatedSwitcher(
                          duration: Motion.normal,
                          switchInCurve: Motion.spring,
                          switchOutCurve: Motion.easeOut,
                          transitionBuilder: (child, animation) => ScaleTransition(scale: animation, alignment: Alignment.centerRight, child: child),
                          child: action == null
                              ? const SizedBox.shrink()
                              : Padding(
                                  key: ValueKey(_index),
                                  padding: const EdgeInsets.symmetric(horizontal: Space.s2),
                                  child: action,
                                ),
                        ),
                        widget.trailing,
                      ],
                    ),
                  ),
                  const Spacer(),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: MediaQuery.withClampedTextScaling(
                      maxScaleFactor: 1.2,
                      child: GlassTabBar(
                        tabs: [for (final view in widget.views) GlassTab(icon: _TabIcon(view.icon), label: view.label)],
                        position: _position,
                        onSelect: _go,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Bierze rozmiar i kolor z paska.
class _TabIcon extends StatelessWidget {
  const _TabIcon(this.icon);

  final AppIcon icon;

  @override
  Widget build(BuildContext context) => AppIconView(icon, size: IconTheme.of(context).size ?? 22);
}

/// Przewijana treść gaśnie przy krawędzi, zamiast wjeżdżać między przyciski nagłówka.
class _EdgeFade extends StatelessWidget {
  const _EdgeFade({required this.height, required this.top});

  final double height;
  final bool top;

  @override
  Widget build(BuildContext context) => Align(
    alignment: top ? Alignment.topCenter : Alignment.bottomCenter,
    child: IgnorePointer(
      child: Container(
        height: height,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: top ? Alignment.topCenter : Alignment.bottomCenter,
            end: top ? Alignment.bottomCenter : Alignment.topCenter,
            colors: [AppColors.surfaceBase.withValues(alpha: 0.8), AppColors.surfaceBase.withValues(alpha: 0)],
          ),
        ),
      ),
    ),
  );
}

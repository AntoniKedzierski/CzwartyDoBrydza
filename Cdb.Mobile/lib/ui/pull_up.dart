import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Widok, który pociągnięty w górę rozwija się w inny układ, a następnym ruchem przewija jego treść.
///
/// Pierwsze `travel` pikseli przewijania to rozwijanie, dalsze `overflow` to treść. Ekran stoi przy tym w miejscu, a `builder`
/// dostaje postęp rozwinięcia (0-1) i przewinięcie treści. Puszczony w połowie dochodzi do bliższego końca. Ruch, który rozwija,
/// na rozwinięciu się kończy - inaczej szybkie pociągnięcie przeskakiwałoby początek treści.
class PullUp extends StatefulWidget {
  const PullUp({super.key, required this.travel, required this.overflow, required this.builder});

  final double travel;
  final double overflow;
  final Widget Function(double progress, double scrolled) builder;

  @override
  State<PullUp> createState() => _PullUpState();
}

class _PullUpState extends State<PullUp> {
  final _controller = ScrollController(keepScrollOffset: false);
  late final _physics = _SnapPhysics(() => widget.travel, () => _opening);

  /// Czy trwający ruch zaczął się przed pełnym rozwinięciem.
  bool _opening = false;

  bool _track(ScrollStartNotification notification) {
    _opening = notification.metrics.pixels < widget.travel - 1;
    return false;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => ScrollConfiguration(
      behavior: ScrollConfiguration.of(context).copyWith(overscroll: false, scrollbars: false),
      child: NotificationListener<ScrollStartNotification>(
        onNotification: _track,
        child: SingleChildScrollView(
          controller: _controller,
          physics: _physics,
          clipBehavior: Clip.none,
          child: SizedBox(
            height: constraints.maxHeight + widget.travel + widget.overflow,
            child: AnimatedBuilder(
              animation: _controller,
              builder: (context, _) {
                final offset = _controller.hasClients ? _controller.offset.clamp(0.0, widget.travel + widget.overflow) : 0.0;
                return PopScope(
                  canPop: offset == 0,
                  onPopInvokedWithResult: (popped, _) {
                    if (!popped) {
                      _controller.animateTo(0, duration: Motion.slow, curve: Motion.easeOut);
                    }
                  },
                  child: Transform.translate(
                    offset: Offset(0, offset),
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: SizedBox(
                        height: constraints.maxHeight,
                        child: widget.builder((offset / widget.travel).clamp(0.0, 1.0), (offset - widget.travel).clamp(0.0, double.infinity)),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    ),
  );
}

/// Nie zostawia widoku w pół drogi: poniżej `edge` sprężyna dociąga go do jednego z końców, a rozpędzona treść staje na `edge`,
/// zamiast od razu zwinąć całość.
class _SnapPhysics extends ClampingScrollPhysics {
  const _SnapPhysics(this.edge, this.opening, {super.parent});

  /// Funkcja, bo `Scrollable` nie podmienia fizyki tego samego typu, a droga zmienia się razem z ekranem.
  final double Function() edge;
  final bool Function() opening;

  static const _flick = 200.0;
  static final _spring = SpringDescription.withDampingRatio(mass: 0.5, stiffness: 160);

  @override
  _SnapPhysics applyTo(ScrollPhysics? ancestor) => _SnapPhysics(edge, opening, parent: buildParent(ancestor));

  @override
  double applyBoundaryConditions(ScrollMetrics position, double value) {
    final limit = edge();
    if (opening() && value > limit && position.pixels <= limit) {
      return value - limit;
    }
    return super.applyBoundaryConditions(position, value);
  }

  @override
  Simulation? createBallisticSimulation(ScrollMetrics position, double velocity) {
    final limit = edge();
    final pixels = position.pixels;
    final natural = super.createBallisticSimulation(position, velocity);
    if (pixels <= 0 || position.outOfRange) {
      return natural;
    }
    if (pixels < limit) {
      final open = velocity.abs() > _flick ? velocity > 0 : pixels > limit / 2;
      return ScrollSpringSimulation(_spring, pixels, open ? limit : 0, velocity, tolerance: toleranceFor(position));
    }
    if (natural != null && velocity < 0 && natural.x(double.infinity) < limit) {
      return ScrollSpringSimulation(_spring, pixels, limit, velocity, tolerance: toleranceFor(position));
    }
    return natural;
  }
}

/// Mówi, ile miejsca zajęło dziecko - dla układów, które muszą to wiedzieć, zanim zaczną się ruszać.
class Measured extends SingleChildRenderObjectWidget {
  const Measured({super.key, required this.onHeight, super.child});

  final ValueChanged<double> onHeight;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderMeasured(onHeight);

  @override
  void updateRenderObject(BuildContext context, covariant RenderObject renderObject) {
    (renderObject as _RenderMeasured).onHeight = onHeight;
  }
}

class _RenderMeasured extends RenderProxyBox {
  _RenderMeasured(this.onHeight);

  ValueChanged<double> onHeight;
  double? _reported;

  @override
  void performLayout() {
    super.performLayout();
    if (size.height != _reported) {
      _reported = size.height;
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (attached) {
          onHeight(size.height);
        }
      });
    }
  }
}

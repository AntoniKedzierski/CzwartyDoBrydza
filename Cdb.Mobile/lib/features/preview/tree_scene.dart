import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';

import '../../ui/motion.dart';
import '../../ui/theme.dart';
import 'auction_tree.dart';
import 'bid_legend.dart';
import 'tree_layout.dart';
import 'tree_painter.dart';

/// Drzewo odzywek w perspektywie i palec, który po nim chodzi. W dół - głębiej, do odzywki na wprost albo tej, którą wskaże ruch w bok
/// w tym samym geście. W górę - poprzednia odzywka, w bok - ten sam poziom. Stuknięcie w następną odzywkę przechodzi
/// do niej, a w wybraną i jej poziom - otwiera szczegóły. Przytrzymanie wybranej pokazuje na całym ekranie, co znaczą wszystkie następne - dopóki palec jej nie puści.
class TreeScene extends StatefulWidget {
  const TreeScene({super.key, required this.start, required this.onFocus, required this.onOpen, required this.note, required this.reveal, required this.room});

  final AuctionNode start;
  final ValueChanged<AuctionNode> onFocus;
  final ValueChanged<AuctionNode> onOpen;

  /// Opis wybranej odzywki. Stoi pod jej kartą i gaśnie, kiedy drzewo się przesuwa.
  final Widget note;

  /// Odsłanianie spisu znaczeń: widok chowa według niego wszystko, co stoi poza sceną.
  final AnimationController reveal;

  /// Ile miejsca nad i pod sceną może wtedy zająć spis.
  final EdgeInsets room;

  @override
  State<TreeScene> createState() => TreeSceneState();
}

class TreeSceneState extends State<TreeScene> with SingleTickerProviderStateMixin {
  static const _inward = 190.0;

  /// Po tylu px ruchu w górę mija się kolejną odzywkę: długim da się wrócić przez całą licytację, zwykły cofa o jedną.
  static const _backward = 160.0;
  static const _aiming = 34.0;

  /// Od tej prędkości ruch toczy się dalej, o jedną odzywkę na każde tyle samo px/s.
  static const _rolling = 1300.0;

  late AuctionNode _focus = widget.start;
  late TreeLayout _base = layoutOf(_focus);

  /// Odzywka, do której idzie ruch, jej układ i jak daleko już zaszedł - od 0 do 1.
  AuctionNode? _target;
  TreeLayout _goal = const {};
  double _step = 0;

  /// To, co naprawdę jest na ekranie. Każda karta goni swoje miejsce, więc zmiana celu w trakcie ruchu niczym nie szarpie.
  final TreeLayout _shown = {};

  /// Następna odzywka, na której ktoś już był - do niej wraca ruch w dół.
  final _remembered = <AuctionNode, AuctionNode>{};

  final _frame = _Frame();
  late final Ticker _ticker = createTicker(_tick);
  Duration _last = Duration.zero;
  ({double from, double to, Duration? start, Duration time})? _glide;

  /// Dokąd iść, gdy skończy się ruch, który właśnie trwa.
  AuctionNode? _queued;

  Axis? _axis;
  Offset _drag = Offset.zero;
  int _aim = 0;
  bool _dragging = false;

  /// Ten gest minął już jakąś odzywkę: następna wymaga wtedy większości drogi.
  bool _passed = false;

  TreeCards? _cards;
  BidLegend? _legend;
  double _scrolled = 0;

  bool get _still => MediaQuery.disableAnimationsOf(context);

  /// Dokąd prowadzi ruch w dół: tam, gdzie już się było, a za pierwszym razem na wprost.
  AuctionNode? get _ahead => _remembered[_focus] ?? straightAhead(_focus);

  @override
  void initState() {
    super.initState();
    // Wejście: drzewo wyłania się z mgły.
    for (final MapEntry(key: node, value: spot) in _base.entries) {
      _shown[node] = spot.moved(depth: 0.8).faded(0);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _cards?.dispose();
    _cards = TreeCards(style: DefaultTextStyle.of(context).style, paper: AppColors.paper(context), ink: AppColors.ink(context));
    _wake();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _cards?.dispose();
    _legend?.dispose();
    _frame.dispose();
    super.dispose();
  }

  /// Przechodzi do dowolnej odzywki jednym ruchem, także o kilka poziomów naraz.
  void go(AuctionNode node) {
    if (_glide != null) {
      _queued = node;
    } else if (node != _focus) {
      _aimAt(node);
      _step = 0;
      _glideTo(1);
    }
  }

  /// Nowa licytacja: wraca na początek i zapomina, którędy się szło.
  void restart() {
    _remembered.clear();
    go(widget.start);
  }

  void _aimAt(AuctionNode? node) {
    if (node != _target) {
      _target = node;
      _goal = node == null ? const {} : layoutOf(node);
    }
  }

  void _arrive(AuctionNode node) {
    for (final bid in node.auction) {
      _remembered[bid.parent!] = bid;
    }
    _focus = node;
    _target = null;
    _goal = const {};
    _step = 0;
    _base = layoutOf(node);
    _aim = node.next.indexOf(_ahead ?? node);
    widget.onFocus(node);
  }

  void _glideTo(double end) {
    _glide = (from: _step, to: end, start: null, time: _still ? Duration.zero : Motion.page * max(0.4, (end - _step).abs()));
    _wake();
  }

  void _wake() {
    if (!_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  void _tick(Duration now) {
    final passed = now - _last;
    _last = now;

    if (_glide case (:final from, :final to, :final start, :final time)) {
      final begun = start ?? now;
      _glide = (from: from, to: to, start: begun, time: time);
      final done = time == Duration.zero ? 1.0 : min(1.0, (now - begun).inMicroseconds / time.inMicroseconds);
      _step = from + (to - from) * Curves.easeOutCubic.transform(done);
      if (done == 1) {
        _glide = null;
        final target = _target;
        if (to == 1 && target != null) {
          _arrive(target);
        } else {
          _step = 0;
          _aimAt(null);
        }
        if (_queued case final AuctionNode queued) {
          _queued = null;
          go(queued);
        }
      }
    }

    final settled = _follow(_still ? 1 : 1 - exp(-passed.inMicroseconds / Motion.follow.inMicroseconds));
    _frame.next();
    if (settled && _glide == null && !_dragging) {
      _ticker.stop();
    }
  }

  /// Przesuwa karty w stronę ich miejsc; `true`, gdy wszystkie już na nich stoją.
  bool _follow(double pull) {
    final target = _target;
    final wanted = target == null ? _base : layoutBetween(_focus, target, _base, _goal, _step);
    var settled = true;
    for (final node in {...wanted.keys, ..._shown.keys}) {
      final shown = _shown[node];
      final place = wanted[node] ?? shown!.faded(0);
      // Niewidoczna karta nie leci przez ekran, tylko od razu staje tam, gdzie ma się pojawić.
      final from = shown == null || shown.opacity < 0.02 ? place.faded(0) : shown;
      final next = from.toward(place, pull);
      if (!next.near(place)) {
        settled = false;
        _shown[node] = next;
      } else if (wanted.containsKey(node)) {
        _shown[node] = place;
      } else {
        _shown.remove(node);
      }
    }
    return settled;
  }

  // --- palec ---

  void _onStart(DragStartDetails details) {
    if (_glide != null || widget.reveal.value > 0) {
      return;
    }
    _dragging = true;
    _passed = false;
    _axis = null;
    _drag = Offset.zero;
    _aim = _focus.next.indexOf(_ahead ?? _focus);
    _wake();
  }

  void _onUpdate(TreeView view, DragUpdateDetails details) {
    if (!_dragging) {
      return;
    }
    _drag += details.delta;
    _axis ??= _drag.dx.abs() > _drag.dy.abs() ? Axis.horizontal : Axis.vertical;

    if (_axis == Axis.horizontal) {
      final mates = _focus.parent?.next ?? const <AuctionNode>[];
      final index = _focus.index - _drag.dx.sign.toInt();
      _move(index < 0 || index == _focus.index ? null : mates.elementAtOrNull(index), _drag.dx.abs() / (levelStep * view.unit));
      _pass(Offset(_drag.dx.sign * levelStep * view.unit, 0));
    } else if (_drag.dy > 0) {
      // W lewo - wyższa odzywka, tak samo jak przy chodzeniu po jednym poziomie.
      final next = _focus.next;
      _move(next.isEmpty ? null : next[(_aim - (_drag.dx / _aiming).round()).clamp(0, next.length - 1)], min(0.92, _drag.dy / _inward));
    } else {
      _move(_focus.parent, -_drag.dy / _backward);
      _pass(const Offset(0, -_backward));
    }
  }

  /// Długi ruch mija kilka odzywek po kolei, każdą po przebyciu `way`.
  void _pass(Offset way) {
    if (_target case final AuctionNode target when _step == 1) {
      _arrive(target);
      _drag -= way;
      _passed = true;
    }
  }

  /// Dokąd potoczy się szybko puszczony ruch: kilka odzywek dalej na tym samym poziomie. W głąb nie, bo tam trzeba wybrać, a wstecz zbyt
  /// łatwo byłoby zgubić całą licytację.
  (AuctionNode, int) _rollFrom(AuctionNode target, int more) {
    if (target.parent != _focus.parent) {
      return (target, 1);
    }
    final mates = target.parent!.next;
    final far = mates[(target.index + more * (target.index - _focus.index)).clamp(0, mates.length - 1)];
    return (far, (far.index - _focus.index).abs());
  }

  void _move(AuctionNode? target, double step) {
    _aimAt(target);
    _step = target == null ? 0 : min(1, step);
  }

  void _onEnd(double speed) {
    if (!_dragging) {
      return;
    }
    _dragging = false;
    final target = _target;
    if (target != null) {
      final (far, steps) = _rollFrom(target, max(0, speed / _rolling).floor());
      if (steps > 1) {
        // Rusza z miejsca, w którym puścił palec.
        _step /= steps;
        _aimAt(far);
        _glideTo(1);
        return;
      }
      _glideTo(_step > (_passed ? 0.7 : 0.34) || (!_passed && _step > 0.05 && speed > 350) ? 1 : 0);
    }
  }

  double _speedOf(Velocity velocity) => switch (_axis) {
    Axis.horizontal => velocity.pixelsPerSecond.dx * _drag.dx.sign,
    Axis.vertical => velocity.pixelsPerSecond.dy * _drag.dy.sign,
    null => 0,
  };

  void _onHold(TreeView view, Offset point) {
    if (_glide != null || _focus.next.isEmpty || view.hit(_shown, point) != _focus) {
      return;
    }
    _scrolled = 0;
    _legend?.dispose();
    _legend = BidLegend(
      _focus.next,
      area: const EdgeInsets.all(Space.s4).deflateRect(widget.room.inflateRect(Offset.zero & view.size)),
      above: view.window.top - Space.s3,
      style: DefaultTextStyle.of(context).style,
      scaler: MediaQuery.textScalerOf(context),
    );
    if (_still) {
      widget.reveal.value = 1;
    } else {
      widget.reveal.forward();
    }
  }

  /// Palec, który przytrzymuje odzywkę, przewija też spis.
  void _onScroll(double way) {
    if (widget.reveal.status.isForwardOrCompleted) {
      _legend?.scrollBy(way - _scrolled);
      _scrolled = way;
      _frame.next();
    }
  }

  void _onRelease() {
    if (_still) {
      widget.reveal.value = 0;
    } else {
      widget.reveal.reverse();
    }
  }

  void _onTap(TreeView view, Offset point) {
    final node = point.dy > view.noteTop ? _focus : view.hit(_shown, point);
    if (node == null) {
      return;
    }
    if (_base[node] case final Spot spot when spot.depth > 0) {
      go(node);
    } else if (!node.isStart) {
      widget.onOpen(node);
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final view = TreeView(constraints.biggest);
      final mates = _focus.parent?.next ?? const <AuctionNode>[];

      CustomSemanticsAction named(String label) => CustomSemanticsAction(label: label);
      void reach(AuctionNode? node) {
        if (node != null) {
          go(node);
        }
      }

      return Semantics(
        label: 'Drzewo odzywek, wybrana: ${_focus.label}',
        onTap: _focus.isStart ? null : () => widget.onOpen(_focus),
        customSemanticsActions: {
          if (_ahead case final AuctionNode node) named('Głębiej: ${node.label}'): () => reach(node),
          if (_focus.parent case final AuctionNode node) named('Poprzednia odzywka'): () => reach(node),
          if (mates.elementAtOrNull(_focus.index + 1) case final AuctionNode node) named('Obok: ${node.label}'): () => reach(node),
          if (_focus.index > 0) named('Obok: ${mates[_focus.index - 1].label}'): () => reach(mates[_focus.index - 1]),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (details) => _onTap(view, details.localPosition),
          onPanStart: _onStart,
          onPanUpdate: (details) => _onUpdate(view, details),
          onPanEnd: (details) => _onEnd(_speedOf(details.velocity)),
          onPanCancel: () => _onEnd(0),
          // `GestureDetector` czeka na przytrzymanie zawsze pół sekundy.
          child: RawGestureDetector(
            gestures: {
              LongPressGestureRecognizer: GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
                () => LongPressGestureRecognizer(duration: Motion.hold),
                (press) => press
                  ..onLongPressStart = ((details) => _onHold(view, details.localPosition))
                  ..onLongPressMoveUpdate = ((details) => _onScroll(details.localOffsetFromOrigin.dy))
                  ..onLongPressEnd = ((_) => _onRelease())
                  ..onLongPressCancel = _onRelease,
              ),
            },
            child: Stack(
              fit: StackFit.expand,
              children: [
                RepaintBoundary(
                  child: CustomPaint(
                    painter: TreePainter(
                      layout: _shown,
                      chosen: () => _step > 0.5 ? _target ?? _focus : _focus,
                      cards: _cards!,
                      legend: () => _legend,
                      reveal: widget.reveal,
                      room: widget.room,
                      repaint: _frame,
                    ),
                  ),
                ),
                Positioned(
                  left: Space.s4,
                  right: Space.s4,
                  top: view.noteTop,
                  bottom: 0,
                  child: IgnorePointer(
                    child: ListenableBuilder(
                      listenable: Listenable.merge([_frame, widget.reveal]),
                      builder: (context, note) => Opacity(opacity: (1 - max<double>(_step * 3, widget.reveal.value * 2)).clamp(0, 1), child: note),
                      child: ClipRect(
                        child: OverflowBox(alignment: Alignment.topCenter, maxHeight: double.infinity, child: widget.note),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

class _Frame extends ChangeNotifier {
  void next() => notifyListeners();
}

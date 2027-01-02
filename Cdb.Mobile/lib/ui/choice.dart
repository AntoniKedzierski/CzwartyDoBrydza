import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'box.dart';
import 'icons.dart';
import 'mosaic.dart';
import 'motion.dart';
import 'suits.dart';
import 'theme.dart';

/// `child` rysuje pozycję inaczej niż samą nazwą; nazwę czyta wtedy czytnik ekranu.
typedef Choice<T> = ({T value, String label, Widget? child, bool current, bool enabled, VoidCallback? onLongPress});

/// Popup na środku ekranu z prostą listą do wyboru: okno w ramce na tle rozmytym na kafelki. Wybór albo stuknięcie obok zamyka go, a wynik
/// przychodzi dopiero, gdy zniknie - to, co po nim nastąpi, ma grać na odsłoniętym ekranie.
Future<T?> showChoice<T>(BuildContext context, {required String label, required List<Choice<T>> choices}) {
  final route = _ChoiceRoute<T>(label: label, choices: choices);
  Navigator.of(context, rootNavigator: true).push(route);
  return route.completed;
}

class _ChoiceRoute<T> extends PopupRoute<T> with MosaicRoute<T> {
  _ChoiceRoute({required this.label, required this.choices});

  final String label;
  final List<Choice<T>> choices;

  /// Połowa wysokości Pixela 7: do najwyższej pozycji ma sięgać kciuk. Na niższym ekranie to większa jego część.
  static const _tallest = 457.0;

  /// Długa lista otwiera się na tym, co jest wybrane.
  final _current = GlobalKey();

  @override
  TickerFuture didPush() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_current.currentContext case final BuildContext tile) {
        Scrollable.ensureVisible(tile, alignment: 0.5);
      }
    });
    return super.didPush();
  }

  @override
  Color? get barrierColor => null;

  @override
  bool get barrierDismissible => true;

  @override
  String get barrierLabel => 'Zamknij';

  @override
  Duration get transitionDuration => Motion.popup.duration!;

  @override
  Duration get reverseTransitionDuration => Motion.popup.reverseDuration!;

  @override
  Widget buildPage(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation) {
    final screen = MediaQuery.sizeOf(context);
    final open = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);

    /// Kolejne pozycje błyskają jedna po drugiej, kiedy okno się rozkłada; długa lista robi to gęściej.
    final step = min(Motion.flashStep.inMilliseconds, Motion.flashQueue.inMilliseconds ~/ max(1, choices.length));
    return Material(
      type: MaterialType.transparency,
      child: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: min(340, screen.width * 0.8), maxHeight: min(_tallest, screen.height * 0.8)),
            child: Semantics(
              scopesRoute: true,
              namesRoute: true,
              label: label,
              explicitChildNodes: true,
              child: Box(
                child: SizeTransition(
                  sizeFactor: animation.status == AnimationStatus.reverse ? kAlwaysCompleteAnimation : open,
                  alignment: Alignment.center,
                  child: Padding(
                    padding: const EdgeInsets.all(Space.s4),
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: Space.s2,
                        children: [
                          for (final (index, choice) in choices.indexed)
                            ChoiceTile(
                              choice.label,
                              key: choice.current ? _current : null,
                              current: choice.current,
                              delay: Motion.flashStart + Duration(milliseconds: index * step),
                              onTap: choice.enabled ? () => Navigator.of(context).pop(choice.value) : null,
                              onLongPress: choice.onLongPress,
                              child: choice.child,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget buildTransitions(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) => AnimatedBuilder(
    animation: animation,
    builder: (context, child) => Opacity(opacity: animation.status == AnimationStatus.reverse ? animation.value : 1, child: child),
    child: child,
  );
}

/// Pozycja listy do wyboru: pełny prostokąt w kolorze tuszu z napisem w kolorze tła. Pojawia się błyskiem, a potem wypełnia się
/// tekstem, który pisze się litera po literze.
class ChoiceTile extends StatefulWidget {
  const ChoiceTile(this.label, {super.key, required this.onTap, this.onLongPress, this.child, this.current = false, this.delay = Duration.zero});

  final String label;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Widget? child;
  final bool current;
  final Duration delay;

  @override
  State<ChoiceTile> createState() => _ChoiceTileState();
}

class _ChoiceTileState extends State<ChoiceTile> with SingleTickerProviderStateMixin {
  static const _height = 52.0;

  late final _controller = AnimationController(vsync: this, duration: widget.delay + Motion.flash);

  /// Błysk bezpieczny dla oczu: rozbłyska do połowy, ledwie przygasa i łagodnie dochodzi do pełni. Liczą się spadki jasności powyżej
  /// 10% (WCAG 2.3.1), a ten ma około 8% na białym tle i 7% na czarnym - nie pogłębiać go, bo długa lista mrugałaby za często.
  late final _light = TweenSequence([
    TweenSequenceItem(tween: Tween(begin: 0.0, end: 0.5), weight: 1),
    TweenSequenceItem(tween: Tween(begin: 0.5, end: 0.42), weight: 1),
    TweenSequenceItem(tween: Tween(begin: 0.42, end: 1.0).chain(CurveTween(curve: Curves.easeInOut)), weight: 3),
  ]).animate(CurvedAnimation(parent: _controller, curve: Interval(widget.delay.inMilliseconds / (widget.delay + Motion.flash).inMilliseconds, 1)));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
    } else if (_controller.isDismissed) {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: widget.onTap != null,
    selected: widget.current,
    label: widget.label,
    onTap: widget.onTap,
    excludeSemantics: true,
    child: FadeTransition(
      opacity: _light,
      child: Box(
        filled: true,
        crossed: widget.onTap == null,
        onTap: widget.onTap,
        onLongPress: widget.onLongPress,
        child: ClipRect(
          child: Container(
            constraints: const BoxConstraints(minHeight: _height),
            padding: const EdgeInsets.symmetric(horizontal: Space.s4, vertical: Space.s2),
            alignment: Alignment.centerLeft,
            child: AnimatedBuilder(
              animation: _controller,
              builder: (context, _) => Row(
                spacing: Space.s3,
                children: [
                  // Tekst powstaje dopiero po błysku, więc dopiero wtedy zaczyna się pisać.
                  Expanded(
                    child: _controller.isCompleted ? TypedText(child: widget.child ?? SuitedText(widget.label, style: AppText.heading)) : const SizedBox(),
                  ),
                  if (widget.current && _controller.isCompleted) const AppIconView(AppIcon.check),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

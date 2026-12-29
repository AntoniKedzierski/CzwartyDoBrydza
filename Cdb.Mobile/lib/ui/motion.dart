import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Dotyk, który czuć: rzecz ugina się natychmiast, a wraca sprężyście. Każda klikalna rzecz w aplikacji stoi na tym.
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.child,
    required this.onTap,
    required this.shape,
    this.surface,
    this.highlight = const Color(0x1FF3F3F3),
    this.haptic,
    this.scale = 0.95,
  });

  final Widget child;
  final VoidCallback? onTap;
  final ShapeBorder shape;

  /// Powierzchnia pod treścią; ugina się razem z nią.
  final Widget Function(Widget child)? surface;
  final Color highlight;

  /// Wibracja tylko dla decyzji - przy każdym stuknięciu byłaby szumem.
  final Future<void> Function()? haptic;

  /// Im większa rzecz, tym mniej ma się ugiąć.
  final double scale;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final onTap = widget.onTap;
    final still = MediaQuery.disableAnimationsOf(context);
    final touchable = Material(
      type: MaterialType.transparency,
      child: InkWell(
        customBorder: widget.shape,
        splashFactory: NoSplash.splashFactory,
        highlightColor: widget.highlight,
        onHighlightChanged: (down) => setState(() => _down = down),
        onTap: onTap == null
            ? null
            : () {
                widget.haptic?.call();
                onTap();
              },
        child: widget.child,
      ),
    );

    return AnimatedScale(
      scale: _down && !still ? widget.scale : 1,
      duration: _down ? const Duration(milliseconds: 70) : Motion.slow,
      curve: _down ? Curves.easeOut : Motion.spring,
      child: widget.surface?.call(touchable) ?? touchable,
    );
  }
}

/// Wejście na scenę: rzeczy wskakują jedna po drugiej w kolejności `order`.
class Reveal extends StatefulWidget {
  const Reveal({super.key, required this.child, this.order = 0});

  final Widget child;
  final int order;

  @override
  State<Reveal> createState() => _RevealState();
}

class _RevealState extends State<Reveal> with SingleTickerProviderStateMixin {
  static const _step = Duration(milliseconds: 45);

  late final Duration _total = Motion.slow + _step * widget.order;
  late final _controller = AnimationController(vsync: this, duration: _total);
  late final _shown = CurvedAnimation(
    parent: _controller,
    curve: Interval((_step * widget.order).inMilliseconds / _total.inMilliseconds, 1, curve: Motion.easeOut),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
    } else {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _shown.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: _shown,
    child: AnimatedBuilder(
      animation: _shown,
      builder: (context, child) => Transform.translate(offset: Offset(0, 28 * (1 - _shown.value)), child: child),
      child: widget.child,
    ),
  );
}

/// Powtarzana w kółko animacja, która staje, kiedy użytkownik wyłączył ruch w systemie.
mixin LoopingMotion<T extends StatefulWidget> on State<T>, SingleTickerProviderStateMixin<T> {
  Duration get loop;

  late final AnimationController motion = AnimationController(vsync: this, duration: loop);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      motion.reset();
    } else if (!motion.isAnimating) {
      motion.repeat();
    }
  }

  @override
  void dispose() {
    motion.dispose();
    super.dispose();
  }
}

/// Błysk przebiegający co kilka sekund po powierzchni o danym kształcie.
class Shine extends StatefulWidget {
  const Shine({super.key, required this.shape});

  final ShapeBorder shape;

  @override
  State<Shine> createState() => _ShineState();
}

class _ShineState extends State<Shine> with SingleTickerProviderStateMixin, LoopingMotion {
  @override
  Duration get loop => const Duration(milliseconds: 3800);

  @override
  Widget build(BuildContext context) => IgnorePointer(child: CustomPaint(painter: _ShinePainter(motion, widget.shape)));
}

class _ShinePainter extends CustomPainter {
  _ShinePainter(this.motion, this.shape) : super(repaint: motion);

  final Animation<double> motion;
  final ShapeBorder shape;

  /// Część pętli zajęta błyskiem; reszta to przerwa.
  static const _active = 0.24;

  @override
  void paint(Canvas canvas, Size size) {
    if (motion.value == 0 || motion.value > _active) {
      return;
    }
    final band = size.width * 0.35;
    final left = -band + (size.width + 2 * band) * Curves.easeInOut.transform(motion.value / _active) - band / 2;
    canvas
      ..clipPath(shape.getOuterPath(Offset.zero & size))
      ..skew(-0.35, 0)
      ..drawRect(
        Rect.fromLTWH(left, 0, band, size.height),
        Paint()
          ..shader = const LinearGradient(colors: [Color(0x00FFFFFF), Color(0xE6FFFFFF), Color(0x00FFFFFF)])
              .createShader(Rect.fromLTWH(left, 0, band, size.height)),
      );
  }

  @override
  bool shouldRepaint(_ShinePainter oldDelegate) => oldDelegate.shape != shape;
}

/// Rzecz, która oddycha: rozciąga się w górę od nieruchomej dolnej krawędzi, a pod palcem przechyla się w jego stronę.
class Floating extends StatefulWidget {
  const Floating({super.key, required this.child, this.amount = 1});

  final Widget child;

  /// Siła ruchu: 0 zatrzymuje, wartości pośrednie wygaszają go płynnie.
  final double amount;

  @override
  State<Floating> createState() => _FloatingState();
}

class _FloatingState extends State<Floating> with SingleTickerProviderStateMixin, LoopingMotion {
  static const _maxTilt = 0.16;
  static const _stretch = 0.01;

  Offset _tilt = Offset.zero;

  @override
  Duration get loop => const Duration(seconds: 5);

  void _follow(PointerEvent event) {
    final size = context.size;
    if (size == null || MediaQuery.disableAnimationsOf(context)) {
      return;
    }
    final x = (event.localPosition.dx / size.width * 2 - 1).clamp(-1.0, 1.0);
    final y = (event.localPosition.dy / size.height * 2 - 1).clamp(-1.0, 1.0);
    setState(() => _tilt = Offset(x, y));
  }

  void _release(PointerEvent _) => setState(() => _tilt = Offset.zero);

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: _follow,
    onPointerMove: _follow,
    onPointerUp: _release,
    onPointerCancel: _release,
    child: TweenAnimationBuilder<Offset>(
      tween: Tween(end: _tilt),
      duration: Motion.slow,
      curve: Motion.easeOut,
      builder: (context, tilt, child) => AnimatedBuilder(
        animation: motion,
        builder: (context, child) => Transform(
          alignment: Alignment.bottomCenter,
          transform: Matrix4.identity()
            ..setEntry(3, 2, 0.0012)
            ..scaleByDouble(1, 1 + widget.amount * _stretch * (1 - math.cos(motion.value * 2 * math.pi)) / 2, 1, 1)
            ..rotateX(-tilt.dy * _maxTilt * widget.amount)
            ..rotateY(tilt.dx * _maxTilt * widget.amount),
          child: child,
        ),
        child: child,
      ),
      child: widget.child,
    ),
  );
}

import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Prostokąt: jedyna powierzchnia w aplikacji i jedyna rzecz, którą da się stuknąć. Nowy wygląd zaczyna się tutaj.
///
/// Zaznaczenie, dotyk i fokus to gruba ramka, wypełnienie to negatyw otoczenia.
class Box extends StatefulWidget {
  const Box({
    super.key,
    required this.child,
    this.onTap,
    this.onDoubleTap,
    this.onLongPress,
    this.framed = true,
    this.selected = false,
    this.filled = false,
    this.crossed = false,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onDoubleTap;
  final VoidCallback? onLongPress;
  final bool framed;
  final bool selected;
  final bool filled;

  /// Przekreślony tekst - niedostępny wiersz, który i tak nie ma ramki.
  final bool crossed;

  @override
  State<Box> createState() => _BoxState();
}

class _BoxState extends State<Box> {
  bool _pressed = false;
  bool _focused = false;

  void _press(bool pressed) {
    if (mounted && pressed != _pressed) {
      setState(() => _pressed = pressed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final (themeInk, paper) = (AppColors.ink(context), AppColors.paper(context));
    final around = DefaultTextStyle.of(context).style.color ?? themeInk;
    final background = around == themeInk ? paper : themeInk;
    final ink = widget.filled ? background : around;
    final thick = widget.selected || _pressed || _focused;

    final box = Container(
      // Ramka zasłania to, na czym leży, a sama jest nad treścią: przycisk może stać na krawędzi karty, a przewijany wiersz jej nie zakryje.
      color: widget.filled ? around : (widget.framed ? background : null),
      foregroundDecoration: BoxDecoration(
        border: thick || widget.framed ? Border.all(color: thick ? ink : around, width: thick ? 3 : 1) : null,
      ),
      child: DefaultTextStyle.merge(
        style: TextStyle(color: ink, decoration: widget.crossed ? TextDecoration.lineThrough : null),
        child: widget.child,
      ),
    );

    final tap = widget.onTap;
    if (tap == null && widget.onDoubleTap == null && widget.onLongPress == null) {
      return box;
    }
    return FocusableActionDetector(
      mouseCursor: SystemMouseCursors.click,
      onShowFocusHighlight: (focused) => setState(() => _focused = focused),
      actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => tap?.call())},
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _press(true),
        onTapUp: (_) => _press(false),
        onTapCancel: () => _press(false),
        onTap: tap,
        onDoubleTap: widget.onDoubleTap,
        onLongPress: widget.onLongPress,
        child: box,
      ),
    );
  }
}

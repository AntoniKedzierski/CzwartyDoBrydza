import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'box.dart';
import 'icons.dart';
import 'mosaic.dart';
import 'suits.dart';
import 'theme.dart';
import 'motion.dart';
import 'choice.dart';

/// Kontrolki wspólne dla całej aplikacji. Czego używa się drugi raz, to jest kontrolka: widoki nie rysują ramek ani nie
/// ustawiają kolorów, tylko składają się z tego, co jest tutaj (DESIGN.md, rozdz. 6 i 8).

/// Znacznik „to stoi w arkuszu albo oknie": wszystko pod nim jest `small` (DESIGN.md, rozdz. 5).
class InPanel extends InheritedWidget {
  const InPanel({super.key, required super.child});

  static bool of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<InPanel>() != null;

  @override
  bool updateShouldNotify(InPanel oldWidget) => false;
}

ButtonSize sizeOf(BuildContext context) => InPanel.of(context) ? ButtonSize.small : ButtonSize.normal;

enum ButtonVariant {
  standard,

  /// Jedna rzecz na widok - ta, od której się zaczyna.
  primary,

  /// Rzecz nieodwracalna. Na razie wygląda jak każda inna.
  danger,
}

/// Przycisk: rozmiar, styl, ikonka, ewentualnie sama ikonka. Każdy przycisk z tekstem ma ikonkę (DESIGN.md, rozdz. 3).
/// Wyłączony traci ramkę.
class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.size,
    this.variant = ButtonVariant.standard,
    this.iconOnly = false,
    this.framed = true,
    this.badges = const [],
    this.selected = false,
  });

  final String label;
  final AppIcon? icon;
  final VoidCallback? onPressed;
  final ButtonSize? size;
  final ButtonVariant variant;
  final bool iconOnly;
  final bool framed;
  final List<Widget> badges;

  /// Stan, a nie komenda - bieżąca strona pagera.
  final bool selected;

  static const _badge = 28.0;

  /// Szerokość, jaką przycisk zajmie przy danym stylu tekstu. Pasek narzędzi pyta o nią, żeby wiedzieć, kiedy słowa przestają
  /// się mieścić - mierzy, a nie zgaduje progiem szerokości ekranu.
  static double measure(String label, {required TextStyle style, required TextScaler textScaler, bool iconOnly = false, int badges = 0}) =>
      (iconOnly
          ? ButtonSize.normal.height
          : ButtonSize.normal.padding * 2 + ButtonSize.normal.icon + ButtonSize.normal.gap + measureText(label, style.merge(AppText.strong), textScaler)) +
      badges * (_badge + ButtonSize.normal.gap);

  @override
  Widget build(BuildContext context) {
    final dimensions = size ?? sizeOf(context);
    final height = dimensions.height;
    final enabled = onPressed != null;

    final button = Box(
      onTap: onPressed,
      framed: framed && enabled,
      selected: selected,
      filled: enabled && variant == ButtonVariant.primary,
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: height, maxHeight: height, minWidth: height),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: iconOnly ? 0 : dimensions.padding),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: dimensions.gap,
            children: [
              if (icon != null) AppIconView(icon!, size: framed ? dimensions.icon : ButtonSize.bareIcon),
              // Przycisk ściśnięty przez układ traci końcówkę słowa, a nie wystaje poza swoje miejsce.
              if (!iconOnly)
                Flexible(
                  child: SuitedText(
                    label,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.strong.copyWith(fontSize: dimensions.text),
                  ),
                ),
              for (final badge in badges) SizedBox(width: _badge, child: badge),
            ],
          ),
        ),
      ),
    );

    // Sama ikonka nie ma słowa, więc słowo dostaje czytnik ekranu i dymek po przytrzymaniu.
    return Semantics(
      button: true,
      enabled: enabled,
      selected: selected,
      label: label,
      onTap: onPressed,
      excludeSemantics: true,
      child: iconOnly ? Tooltip(message: label, child: button) : button,
    );
  }
}

double measureText(String text, TextStyle style, TextScaler textScaler) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.ltr,
    textScaler: textScaler,
    maxLines: 1,
  )..layout();
  return painter.width.ceilToDouble() + 1;
}

/// Nazwa skrócona tak, żeby się zmieściła. Wielokropek staje zawsze za literą albo cyfrą, a nie za spacją czy znakiem, i nigdy w
/// środku nawiasu - zaczęty nawias znika w całości.
String shortenName(String name, bool Function(String) fits) {
  if (fits(name)) {
    return name;
  }
  final letters = name.characters;
  for (var length = letters.length - 1; length > 0; length--) {
    final start = letters.take(length).string.replaceFirst(RegExp(r'[(\[][^)\]]*$'), '').replaceFirst(RegExp(r'[^\p{L}\p{N}]+$', unicode: true), '');
    if (start.isNotEmpty && fits('$start…')) {
      return '$start…';
    }
  }
  return '…';
}

/// Nazwa w jednym wierszu, a gdy się nie mieści - skrócona przez [shortenName]. Czytnik ekranu czyta całą.
class ShortName extends StatelessWidget {
  const ShortName(this.name, {super.key, this.style});

  final String name;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final measured = DefaultTextStyle.of(context).style.merge(style);
      final scaler = MediaQuery.textScalerOf(context);
      final short = shortenName(name, (text) => measureText(text, measured, scaler) <= constraints.maxWidth);
      return Semantics(
        label: name,
        excludeSemantics: true,
        child: SuitedText(short, maxLines: 1, overflow: TextOverflow.ellipsis, style: style),
      );
    },
  );
}

/// Wysokość, jaką tekst zajmie po złamaniu do podanej szerokości.
double measureHeight(BuildContext context, InlineSpan text, double width, {int? maxLines}) {
  final painter = TextPainter(
    text: TextSpan(style: DefaultTextStyle.of(context).style, children: [text]),
    textDirection: TextDirection.ltr,
    textScaler: MediaQuery.textScalerOf(context),
    maxLines: maxLines,
    ellipsis: maxLines == null ? null : '…',
  )..layout(maxWidth: width);
  final height = painter.height;
  painter.dispose();
  return height;
}

/// Naklejka: kontrakt, słowo kluczowe, licznik.
class Tag extends StatelessWidget {
  const Tag({super.key, required this.child, this.onTap});

  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Box(
    onTap: onTap,
    child: ConstrainedBox(
      constraints: BoxConstraints(minHeight: onTap == null ? 24 : ButtonSize.normal.height, minWidth: 24),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.s1),
        child: Center(widthFactor: 1, heightFactor: 1, child: child),
      ),
    ),
  );
}

/// Licznik na wyzwalaczu: liczba aktywnych filtrów, znajomi w grupie.
class CountBadge extends StatelessWidget {
  const CountBadge(this.count, {super.key});

  final int count;

  @override
  Widget build(BuildContext context) => Tag(child: Text('$count', maxLines: 1));
}

/// Znak rozwinięcia: w prawo - zwinięte, w dół - rozwinięte.
class Disclosure extends StatelessWidget {
  const Disclosure({super.key, this.open = true});

  final bool open;

  @override
  Widget build(BuildContext context) => RotatedBox(quarterTurns: open ? 1 : 0, child: const AppIconView(AppIcon.chevron, size: 16));
}

/// Pole tekstowe trzymające wartość, a nie kontroler - widoki trzymają tekst, kontrolka trzyma kursor.
class TextBox extends StatefulWidget {
  const TextBox({
    super.key,
    required this.value,
    required this.onChanged,
    this.placeholder,
    this.onSubmit,
    this.enabled = true,
    this.obscure = false,
    this.number = false,
    this.decimal = false,
    this.autofocus = false,
    this.maxLines = 1,
    this.conflict = false,
    this.focusNode,
    this.autofillHints,
    this.textAlign = TextAlign.start,
    this.dense = false,
    this.selectAllOnFocus = false,
  });

  final String value;
  final ValueChanged<String> onChanged;
  final String? placeholder;
  final VoidCallback? onSubmit;
  final bool enabled;
  final bool obscure;
  final bool number;
  final bool decimal;
  final bool autofocus;
  final int maxLines;

  /// Czerwona ramka: wartość kłóci się z tym, co już obiecano.
  final bool conflict;
  final FocusNode? focusNode;
  final Iterable<String>? autofillHints;
  final TextAlign textAlign;

  /// Komórka tabeli - bez wcięć bocznych, które w wąskiej kolumnie zjadłyby cyfry.
  final bool dense;
  final bool selectAllOnFocus;

  @override
  State<TextBox> createState() => _TextBoxState();
}

class _TextBoxState extends State<TextBox> {
  late final TextEditingController _controller = SuitedController(text: widget.value);
  FocusNode? _ownFocus;

  FocusNode get _focus => widget.focusNode ?? (_ownFocus ??= FocusNode());

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocus);
  }

  void _onFocus() {
    if (_focus.hasFocus && widget.selectAllOnFocus) {
      _controller.selection = TextSelection(baseOffset: 0, extentOffset: _controller.text.length);
    }
    setState(() {});
  }

  @override
  void didUpdateWidget(TextBox oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusNode != widget.focusNode) {
      (oldWidget.focusNode ?? _ownFocus)?.removeListener(_onFocus);
      _focus.addListener(_onFocus);
    }
    // Liczba w trakcie pisania („0.", „1,") znaczy to samo co wartość z modelu - nie wolno jej wtedy nadpisać.
    final sameNumber = widget.number && num.tryParse(_controller.text.replaceAll(',', '.')) == num.tryParse(widget.value) && widget.value.isNotEmpty;
    if (widget.value != _controller.text && !sameNumber) {
      _controller.value = TextEditingValue(
        text: widget.value,
        selection: TextSelection.collapsed(offset: widget.value.length),
      );
    }
  }

  @override
  void dispose() {
    _focus.removeListener(_onFocus);
    _ownFocus?.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = DefaultTextStyle.of(context).style.copyWith(fontSize: AppText.small);
    final field = TextField(
      controller: _controller,
      focusNode: _focus,
      enabled: widget.enabled,
      obscureText: widget.obscure,
      autofocus: widget.autofocus,
      maxLines: widget.maxLines,
      minLines: widget.maxLines > 1 ? widget.maxLines : null,
      textAlign: widget.textAlign,
      autofillHints: widget.autofillHints,
      keyboardType: widget.number
          ? TextInputType.numberWithOptions(decimal: widget.decimal, signed: false)
          : (widget.maxLines > 1 ? TextInputType.multiline : TextInputType.text),
      inputFormatters: widget.number ? [FilteringTextInputFormatter.allow(RegExp(widget.decimal ? r'[0-9.,]' : r'[0-9]'))] : null,
      textInputAction: widget.maxLines > 1 ? TextInputAction.newline : (widget.onSubmit != null ? TextInputAction.done : TextInputAction.next),
      onChanged: widget.onChanged,
      onSubmitted: widget.onSubmit == null ? null : (_) => widget.onSubmit!(),
      style: style,
      cursorOpacityAnimates: false,
      // Ramkę rysuje `Box`. Podpowiedź odróżnia od wartości kursywa.
      decoration: InputDecoration.collapsed(
        hintText: widget.placeholder,
        hintStyle: style.copyWith(fontStyle: FontStyle.italic),
      ),
    );

    return Box(
      framed: widget.enabled,
      selected: _focus.hasFocus || widget.conflict,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.enabled ? _focus.requestFocus : null,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: widget.dense ? Space.s1 : Space.s3, vertical: widget.maxLines > 1 ? Space.s3 : 0),
          child: widget.maxLines > 1
              ? field
              : SizedBox(
                  height: sizeOf(context).height,
                  child: Center(child: field),
                ),
        ),
      ),
    );
  }
}

/// Etykieta nad kontrolką, z `?` obok, kiedy jest co wyjaśnić (DESIGN.md, rozdz. 7). Nigdy obok kontrolki w jednej linii.
class Field extends StatelessWidget {
  const Field({super.key, required this.label, required this.child, this.hint, this.note, this.trailing});

  final String label;
  final Widget child;
  final String? hint;
  final String? note;

  /// Komenda przy etykiecie - mała, po prawej, jak „odczytaj z opisu" przy znaczeniu odzywki.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    spacing: Space.s1,
    children: [
      Row(
        children: [
          // Tyle ma `HelpTip` - pola obok siebie stoją równo, także gdy tylko jedno go ma.
          const SizedBox(height: HelpTip.size),
          Expanded(
            child: Row(
              children: [
                Flexible(child: Text(label, style: AppText.strong)),
                if (hint != null) HelpTip(hint!),
              ],
            ),
          ),
          ?trailing,
        ],
      ),
      child,
      if (note != null) SuitedText(note!),
    ],
  );
}

/// Wiersz zaznaczenia: celem jest cały wiersz, nie samo pudełko.
class CheckRow extends StatelessWidget {
  const CheckRow({super.key, required this.value, required this.label, required this.onChanged, this.radio = false, this.enabled = true, this.trailing});

  final bool value;
  final String label;
  final ValueChanged<bool> onChanged;
  final bool radio;
  final bool enabled;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Semantics(
    checked: value,
    inMutuallyExclusiveGroup: radio,
    enabled: enabled,
    child: Box(
      framed: false,
      crossed: !enabled,
      onTap: enabled ? () => onChanged(radio ? true : !value) : null,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Row(
          spacing: Space.s3,
          children: [
            Box(
              filled: value,
              child: SizedBox.square(dimension: 20, child: value && !radio ? const Center(child: AppIconView(AppIcon.check, size: 14)) : null),
            ),
            Expanded(child: SuitedText(label)),
            ?trailing,
          ],
        ),
      ),
    ),
  );
}

class ComboOption<T> {
  const ComboOption({required this.value, required this.label, this.labelWidget, this.valueWidget, this.disabled = false, this.onLongPress});

  final T value;

  /// Słowa, którymi pozycję czyta czytnik ekranu i które stoją w polu, kiedy nie ma rysunku.
  final String label;

  /// Jak pozycja wygląda na liście - odzywka narysowana jak wszędzie indziej.
  final Widget? labelWidget;

  /// Jak wybrana wartość wygląda w zamkniętym polu, kiedy różni się od pozycji listy.
  final Widget? valueWidget;
  final bool disabled;

  /// Przytrzymanie pozycji - na telefonie jedyny sposób, żeby zapytać o szczegóły bez wybierania.
  final VoidCallback? onLongPress;
}

/// Lista wyboru. Na telefonie lista wartości otwiera się arkuszem od dołu, a nie rozwija pod polem: tam zawsze się mieści i nic
/// jej nie przytnie.
class ComboBox<T> extends StatelessWidget {
  const ComboBox({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    this.placeholder,
    this.enabled = true,
    this.title,
    this.conflict = false,
  });

  final T value;
  final List<ComboOption<T>> options;
  final ValueChanged<T> onChanged;
  final String? placeholder;
  final bool enabled;

  /// Czym jest lista dla czytnika ekranu - zwykle etykieta pola.
  final String? title;
  final bool conflict;

  @override
  Widget build(BuildContext context) {
    final chosen = options.where((option) => option.value == value).firstOrNull;
    final active = enabled && options.isNotEmpty;

    return Semantics(
      button: true,
      enabled: active,
      label: '${title ?? ''} ${chosen?.label ?? placeholder ?? ''}'.trim(),
      excludeSemantics: true,
      child: PickerBox(
        conflict: conflict,
        onTap: active ? () => _open(context) : null,
        child: chosen?.valueWidget ?? chosen?.labelWidget ?? SuitedText(chosen?.label ?? placeholder ?? '', maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
    );
  }

  Future<void> _open(BuildContext context) async {
    final picked = await showChoice<ComboOption<T>>(
      context,
      label: title ?? 'Wybierz',
      choices: [
        for (final option in options)
          (
            value: option,
            label: option.label,
            child: option.labelWidget,
            current: option.value == value,
            enabled: !option.disabled,
            onLongPress: option.onLongPress,
          ),
      ],
    );
    if (picked != null && picked.value != value) {
      onChanged(picked.value);
    }
  }
}

/// Zamknięte pole wyboru: pokazuje wartość, a stuknięte otwiera to, z czego się wybiera.
class PickerBox extends StatelessWidget {
  const PickerBox({super.key, required this.child, required this.onTap, this.conflict = false});

  final Widget child;
  final VoidCallback? onTap;
  final bool conflict;

  @override
  Widget build(BuildContext context) => Box(
    framed: onTap != null,
    selected: conflict,
    onTap: onTap,
    child: Container(
      constraints: BoxConstraints(minHeight: sizeOf(context).height),
      padding: const EdgeInsets.symmetric(horizontal: Space.s3),
      child: Row(
        children: [
          Expanded(child: child),
          const Disclosure(),
        ],
      ),
    ),
  );
}

/// Komórka siatki, w której się wybiera: odzywka, karta, figura. Niedostępna traci ramkę.
class CellBox extends StatelessWidget {
  const CellBox({super.key, required this.name, required this.onTap, this.child, this.enabled = true, this.selected = false});

  final String name;
  final VoidCallback onTap;
  final Widget? child;
  final bool enabled;
  final bool selected;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: enabled,
    selected: selected,
    label: name,
    onTap: enabled ? onTap : null,
    excludeSemantics: true,
    child: Box(
      framed: enabled,
      selected: selected,
      onTap: enabled ? onTap : null,
      child: SizedBox(height: 44, child: Center(child: child)),
    ),
  );
}

/// Arkusz od dołu bez żadnej treści - rama dla `showPanelSheet` i edytora odzywki.
Future<R?> showSheet<R>(BuildContext context, {required WidgetBuilder builder}) {
  final navigator = Navigator.of(context);
  return navigator.push(
    _SheetRoute<R>(
      builder: builder,
      capturedThemes: InheritedTheme.capture(from: context, to: navigator.context),
      isScrollControlled: true,
      useSafeArea: true,
      barrierLabel: 'Zamknij',
      modalBarrierColor: Colors.transparent,
      sheetAnimationStyle: Motion.popup,
      constraints: const BoxConstraints(maxWidth: 640),
    ),
  );
}

class _SheetRoute<R> extends ModalBottomSheetRoute<R> with MosaicRoute<R> {
  _SheetRoute({
    required super.builder,
    required super.isScrollControlled,
    super.capturedThemes,
    super.useSafeArea,
    super.barrierLabel,
    super.modalBarrierColor,
    super.sheetAnimationStyle,
    super.constraints,
  });
}

/// Arkusz od dołu - jedyny sposób, w jaki coś się w tej aplikacji otwiera (DESIGN.md, rozdz. 5: jeden komponent panelu).
/// Przeciągnięcie w dół albo stuknięcie obok zamyka go; treść przewija się, kiedy jest dłuższa niż ekran.
Future<R?> showPanelSheet<R>(
  BuildContext context, {
  String? title,
  required WidgetBuilder builder,
  List<Widget> Function(BuildContext context)? footer,
  bool scroll = true,
}) => showSheet<R>(
  context,
  builder: (sheetContext) {
    final media = MediaQuery.of(sheetContext);
    final body = Padding(
      padding: const EdgeInsets.all(Space.s4),
      child: Builder(builder: builder),
    );

    return InPanel(
      child: Padding(
        padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: media.size.height * 0.85),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (title != null) Padding(padding: const EdgeInsets.fromLTRB(Space.s4, Space.s4, Space.s4, 0), child: SectionTitle(title)),
              Flexible(child: scroll ? SingleChildScrollView(child: body) : body),
              if (footer != null) ...[
                const Divider(),
                Padding(
                  // Przyciski stoją nad paskiem gestów telefonu.
                  padding: const EdgeInsets.all(Space.s3) + EdgeInsets.only(bottom: media.padding.bottom),
                  child: Builder(
                    builder: (footerContext) => Wrap(alignment: WrapAlignment.end, spacing: Space.s2, runSpacing: Space.s2, children: footer(footerContext)),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  },
);

/// Część arkusza, oddzielona od poprzedniej kreską.
class PanelSection extends StatelessWidget {
  const PanelSection({super.key, required this.children, this.title, this.first = false});

  final List<Widget> children;
  final String? title;
  final bool first;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: Space.s3),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!first)
          const Padding(
            padding: EdgeInsets.only(bottom: Space.s3),
            child: Divider(),
          ),
        ...spaced([if (title != null) SuitedText(title!, style: AppText.strong), ...children], Space.s2),
      ],
    ),
  );
}

/// Uwaga pod kontrolką; błąd jest w negatywie.
class PanelNote extends StatelessWidget {
  const PanelNote(this.text, {super.key, this.error = false});

  final String text;
  final bool error;

  @override
  Widget build(BuildContext context) => error
      ? Box(
          filled: true,
          child: Padding(padding: const EdgeInsets.all(Space.s2), child: SuitedText(text)),
        )
      : SuitedText(text);
}

List<Widget> spaced(List<Widget> children, double gap) => [
  for (var index = 0; index < children.length; index++) ...[if (index > 0) SizedBox(height: gap), children[index]],
];

/// Pozycja listy komend albo miejsc: do lewej, z ikonką (DESIGN.md, rozdz. 3).
class MenuRow extends StatelessWidget {
  const MenuRow({super.key, required this.icon, required this.label, required this.onTap, this.current = false, this.trailing, this.enabled = true});

  final AppIcon icon;
  final String label;
  final VoidCallback onTap;
  final bool current;
  final Widget? trailing;
  final bool enabled;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: current,
    enabled: enabled,
    child: Box(
      framed: false,
      selected: current,
      crossed: !enabled,
      onTap: enabled ? onTap : null,
      child: Container(
        height: sizeOf(context).height,
        padding: const EdgeInsets.symmetric(horizontal: Space.s2),
        child: Row(
          spacing: Space.s3,
          children: [
            AppIconView(icon),
            Expanded(child: SuitedText(label, maxLines: 1, overflow: TextOverflow.ellipsis)),
            ?trailing,
          ],
        ),
      ),
    ),
  );
}

class _DialogRoute<R> extends DialogRoute<R> with MosaicRoute<R> {
  _DialogRoute({required super.context, required super.builder, super.themes, super.barrierDismissible, super.barrierColor, super.animationStyle});
}

/// Okno modalne: tytuł, treść, odpowiedzi - małe, przy prawej krawędzi.
class AppDialog extends StatelessWidget {
  const AppDialog({super.key, required this.title, required this.child, required this.actions});

  final String title;
  final Widget child;
  final List<Widget> actions;

  static Future<R?> open<R>(BuildContext context, {required WidgetBuilder builder, bool dismissible = true}) {
    final navigator = Navigator.of(context, rootNavigator: true);
    return navigator.push(
      _DialogRoute<R>(
        context: context,
        builder: builder,
        themes: InheritedTheme.capture(from: context, to: navigator.context),
        barrierDismissible: dismissible,
        barrierColor: Colors.transparent,
        animationStyle: Motion.popup,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => InPanel(
    child: Dialog(
      insetPadding: const EdgeInsets.all(Space.s4),
      insetAnimationDuration: Duration.zero,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Padding(
          padding: const EdgeInsets.all(Space.s4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: Space.s4,
            children: [
              SectionTitle(title),
              Flexible(child: SingleChildScrollView(child: child)),
              Wrap(alignment: WrapAlignment.end, spacing: Space.s2, runSpacing: Space.s2, children: actions),
            ],
          ),
        ),
      ),
    ),
  );
}

Future<R?> showAppDialog<R>(
  BuildContext context, {
  required String title,
  required WidgetBuilder builder,
  required List<Widget> Function(BuildContext dialogContext) actions,
  bool dismissible = true,
}) => AppDialog.open<R>(
  context,
  dismissible: dismissible,
  builder: (dialogContext) => AppDialog(
    title: title,
    actions: actions(dialogContext),
    child: Builder(builder: builder),
  ),
);

/// Pytanie z dwiema odpowiedziami. Odpowiada `true` tylko na potwierdzenie.
Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String question,
  required String confirmLabel,
  AppIcon confirmIcon = AppIcon.check,
  String cancelLabel = 'Anuluj',
  bool danger = false,
}) async {
  final answer = await showAppDialog<bool>(
    context,
    title: title,
    builder: (_) => SuitedText(question),
    actions: (dialogContext) => [
      AppButton(label: cancelLabel, icon: AppIcon.close, onPressed: () => Navigator.of(dialogContext).pop(false)),
      AppButton(
        label: confirmLabel,
        icon: confirmIcon,
        variant: danger ? ButtonVariant.danger : ButtonVariant.primary,
        onPressed: () => Navigator.of(dialogContext).pop(true),
      ),
    ],
  );
  return answer == true;
}

/// Dymek przy kontrolce, która go otworzyła - mierzony i dosuwany do ekranu, żeby nigdy nie wystawał (DESIGN.md, rozdz. 5).
/// Stuknięcie gdziekolwiek obok go zamyka.
OverlayEntry showBubble(BuildContext anchorContext, {required Widget child, double maxWidth = 280, VoidCallback? onClosed}) {
  final overlay = Overlay.of(anchorContext);
  final box = anchorContext.findRenderObject() as RenderBox;
  final overlayBox = overlay.context.findRenderObject() as RenderBox;
  final anchor = box.localToGlobal(Offset.zero, ancestor: overlayBox) & box.size;

  late OverlayEntry entry;
  var closed = false;
  void close() {
    if (closed) {
      return;
    }
    closed = true;
    entry.remove();
    onClosed?.call();
  }

  entry = OverlayEntry(
    builder: (context) => Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(behavior: HitTestBehavior.translucent, onTap: close),
        ),
        CustomSingleChildLayout(
          delegate: _BubbleLayout(anchor, MediaQuery.of(context).padding),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: Material(
              color: AppColors.paper(context),
              shape: Border.fromBorderSide(appLine(context)),
              child: Padding(padding: const EdgeInsets.all(Space.s3), child: child),
            ),
          ),
        ),
      ],
    ),
  );

  overlay.insert(entry);
  return entry;
}

class _BubbleLayout extends SingleChildLayoutDelegate {
  _BubbleLayout(this.anchor, this.safe);

  final Rect anchor;
  final EdgeInsets safe;

  static const gap = 8.0;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints(maxWidth: constraints.maxWidth - gap * 2, maxHeight: constraints.maxHeight - gap * 2 - safe.vertical);

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    // Nad kontrolką, a gdy tam brakuje miejsca - pod nią. W poziomie wyśrodkowany i dosunięty do ekranu.
    final above = anchor.top - gap - childSize.height;
    final top = above >= safe.top + gap ? above : anchor.bottom + gap;
    final centred = anchor.center.dx - childSize.width / 2;
    final left = centred.clamp(gap, (size.width - gap - childSize.width).clamp(gap, double.infinity));
    return Offset(left, top.clamp(safe.top + gap, (size.height - safe.bottom - gap - childSize.height).clamp(safe.top + gap, double.infinity)));
  }

  @override
  bool shouldRelayout(_BubbleLayout oldDelegate) => oldDelegate.anchor != anchor;
}

/// Znak zapytania przy etykiecie, z wyjaśnieniem, które w przeglądarce stało pod polem. Otwierany stuknięciem.
class HelpTip extends StatelessWidget {
  const HelpTip(this.text, {super.key});

  static const size = 28.0;

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Co to znaczy? $text',
    excludeSemantics: true,
    child: Builder(
      builder: (anchorContext) => Padding(
        padding: const EdgeInsets.only(left: Space.s2),
        child: Box(
          onTap: () => showBubble(anchorContext, child: SuitedText(text)),
          child: const SizedBox.square(
            dimension: size,
            child: Center(child: Text('?')),
          ),
        ),
      ),
    ),
  );
}

/// Pasek stron: strzałka + okno pięciu numerów wokół bieżącej + strzałka (DESIGN.md, rozdz. 9).
class Pager extends StatelessWidget {
  const Pager({super.key, required this.page, required this.pages, required this.busy, required this.onPage});

  final int page;
  final int pages;
  final bool busy;
  final ValueChanged<int> onPage;

  @override
  Widget build(BuildContext context) {
    if (pages < 2) {
      return const SizedBox.shrink();
    }

    final first = (page - 2).clamp(1, (pages - 4).clamp(1, pages));
    final shown = [for (var offset = 0; offset < 5; offset++) first + offset].where((number) => number <= pages).toList();

    Widget arrow(String label, AppIcon icon, int target) => AppButton(
      label: label,
      icon: icon,
      iconOnly: true,
      size: ButtonSize.small,
      onPressed: busy || target < 1 || target > pages ? null : () => onPage(target),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.s3),
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: Space.s2,
        runSpacing: Space.s2,
        children: [
          arrow('Poprzednia strona', AppIcon.back, page - 1),
          for (final number in shown)
            AppButton(label: '$number', size: ButtonSize.small, selected: number == page, onPressed: busy ? null : () => onPage(number)),
          arrow('Następna strona', AppIcon.arrowRight, page + 1),
        ],
      ),
    );
  }
}

/// Komunikat widoku pod paskiem: błąd (w negatywie) albo informacja. Na telefonie nie mieści się obok komend, więc dostaje własny
/// wiersz.
class StatusStrip extends StatelessWidget {
  const StatusStrip({super.key, required this.text, this.error = false, this.onDismiss});

  final String text;
  final bool error;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Box(
      filled: error,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.s4, vertical: Space.s2),
        child: Row(
          children: [
            Expanded(child: SuitedText(text)),
            if (onDismiss != null) AppButton(label: 'Zamknij komunikat', icon: AppIcon.close, iconOnly: true, size: ButtonSize.small, onPressed: onDismiss),
          ],
        ),
      ),
    ),
  );
}

/// Coś trwa.
class Loading extends StatelessWidget {
  const Loading({super.key, this.text = 'Wczytuję…'});

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Center(heightFactor: 1, child: SuitedText(text, textAlign: TextAlign.center)),
  );
}

/// Karta: ramka z marginesem. `emphasis` pogrubia ramkę tej, na którą trzeba spojrzeć.
class AppCard extends StatelessWidget {
  const AppCard({super.key, required this.child, this.padding = const EdgeInsets.all(Space.s4), this.emphasis = false, this.onTap});

  final Widget child;
  final EdgeInsets padding;
  final bool emphasis;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Box(
    selected: emphasis,
    onTap: onTap,
    child: Padding(padding: padding, child: child),
  );
}

/// Nagłówek sekcji w karcie, arkuszu i oknie.
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => SuitedText(text, style: AppText.heading);
}

/// Wykonuje operację z „zajętym" i błędem - wzór, który każdy widok webowy pisał sam jako `run`.
Future<void> guarded(
  Future<void> Function() operation, {
  required void Function(bool busy) setBusy,
  required void Function(String? error) setError,
  required String Function(Object reason) describe,
}) async {
  setBusy(true);
  setError(null);
  try {
    await operation();
  } catch (reason) {
    setError(describe(reason));
  } finally {
    setBusy(false);
  }
}

/// Opóźnia wywołanie, póki użytkownik pisze - wpisane filtry pyta się, kiedy pisanie ustanie.
class Debouncer {
  Debouncer(this.delay);

  final Duration delay;
  Timer? _timer;

  void call(VoidCallback action) {
    _timer?.cancel();
    _timer = Timer(delay, action);
  }

  void dispose() => _timer?.cancel();
}

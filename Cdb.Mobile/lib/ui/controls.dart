import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'glass.dart';
import 'icons.dart';
import 'motion.dart';
import 'theme.dart';

/// Kontrolki wspólne dla całej aplikacji - odpowiednik `src/ui` klienta webowego. Czego używa się drugi raz, to jest kontrolka:
/// widoki nie ustawiają wysokości, wcięć ani stopnia pisma klikalnych rzeczy, tylko biorą je stąd (DESIGN.md, rozdz. 6 i 8).

/// Znacznik „to stoi w arkuszu albo oknie": wszystko pod nim jest `small` i pisane jednym stopniem (DESIGN.md, rozdz. 5).
class InPanel extends InheritedWidget {
  const InPanel({super.key, required super.child});

  static bool of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<InPanel>() != null;

  /// Stopień pisma w panelu - jeden dla etykiet, pozycji, przycisków i komentarzy.
  static const fontSize = AppText.xs;

  @override
  bool updateShouldNotify(InPanel oldWidget) => false;
}

ButtonSize _sizeFor(BuildContext context, ButtonSize? requested) => requested ?? (InPanel.of(context) ? ButtonSize.small : ButtonSize.normal);

enum ButtonVariant {
  standard,
  primary,
  danger,

  /// Przycisk pływający nad treścią - shell i ekran startowy.
  glass,
}

/// Przycisk: rozmiar, styl, ikonka, ewentualnie sama ikonka. Każdy przycisk z tekstem ma ikonkę (DESIGN.md, rozdz. 3).
class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.size,
    this.variant = ButtonVariant.standard,
    this.iconOnly = false,
    this.badges = const [],
    this.selected = false,
    this.shrinkLabel = false,
    this.shine = false,
    this.minWidth = 0,
  });

  final String label;
  final AppIcon? icon;
  final VoidCallback? onPressed;
  final ButtonSize? size;
  final ButtonVariant variant;
  final bool iconOnly;
  final List<Widget> badges;

  /// Stan, a nie komenda - bieżąca strona pagera. Tło akcentu, ale nie `primary`.
  final bool selected;

  /// Etykieta może się skurczyć z wielokropkiem - dla komendy, która nie oddaje słowa, kiedy na pasku brakuje miejsca.
  final bool shrinkLabel;

  /// Przycisk świeci, a co kilka sekund przebiega po nim błysk - dla tej jednej rzeczy, od której zaczyna się zabawa.
  final bool shine;
  final double minWidth;

  /// Szerokość, jaką przycisk zajmie, liczona tymi samymi miarami, którymi jest rysowany. Pasek narzędzi pyta o nią, żeby
  /// wiedzieć, kiedy słowa przestają się mieścić - mierzy, a nie zgaduje progiem szerokości ekranu.
  static double measure({
    required String label,
    AppIcon? icon,
    ButtonSize size = ButtonSize.normal,
    bool iconOnly = false,
    int badges = 0,
    TextScaler textScaler = TextScaler.noScaling,
  }) {
    final iconWidth = icon == null ? 0.0 : size.iconSize;
    final badgeWidth = badges * 26.0;
    if (iconOnly) {
      return size.height + badgeWidth;
    }
    final painter = TextPainter(
      text: TextSpan(
        text: label,
        style: TextStyle(fontSize: size.fontSize, fontWeight: FontWeight.w600, fontFamily: appFont, fontFeatures: appFontFeatures, letterSpacing: 0),
      ),
      textDirection: TextDirection.ltr,
      textScaler: textScaler,
      maxLines: 1,
    )..layout();
    return size.padding * 2 + iconWidth + (icon == null ? 0 : size.gap) + painter.width + badgeWidth + 1;
  }

  @override
  Widget build(BuildContext context) {
    final resolved = _sizeFor(context, size);
    final enabled = onPressed != null;
    final primary = variant == ButtonVariant.primary;
    // Szkło w nagłówku jest zaokrąglone do połowy wysokości; duży przycisk stoi obok `primary` i ma rogi takie jak on.
    final radius = variant == ButtonVariant.glass && resolved != ButtonSize.large ? resolved.height / 2 : resolved.radius;

    final background = primary ? AppColors.primary : (selected ? AppColors.accentSoft : AppColors.surfaceOverlay);
    final foreground = primary ? AppColors.onPrimary : (selected ? AppColors.accent : AppColors.textPrimary);
    final border = primary ? AppColors.primary : (selected ? AppColors.accent : AppColors.borderStrong);
    final pressed = switch (variant) {
      ButtonVariant.danger => AppColors.dangerSoft,
      ButtonVariant.primary => AppColors.primaryEnd,
      ButtonVariant.glass => AppColors.accentGlow,
      ButtonVariant.standard => AppColors.surfaceHover,
    };

    final text = Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      softWrap: false,
      style: TextStyle(
        fontSize: resolved.fontSize,
        fontWeight: FontWeight.w600,
        color: foreground,
        height: 1.2,
        letterSpacing: 0,
        fontFamily: appFont,
        fontFeatures: appFontFeatures,
      ),
    );

    final content = Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        if (icon != null)
          AppIconView(
            icon!,
            // Bez słowa obok ikonka sama niesie znaczenie, więc jest większa.
            size: resolved.iconSize + (iconOnly && variant == ButtonVariant.glass ? 6 : 0),
            color: variant == ButtonVariant.danger && iconOnly ? AppColors.danger : foreground,
          ),
        // Słowo zawsze może się skrócić: przycisk ściśnięty przez układ traci końcówkę słowa, a nie wystaje poza swoje miejsce.
        if (!iconOnly) ...[if (icon != null) SizedBox(width: resolved.gap), Flexible(child: text)],
        for (final badge in badges) Padding(padding: const EdgeInsets.only(left: 6), child: badge),
      ],
    );

    final button = Opacity(
      opacity: enabled ? 1 : 0.45,
      child: Pressable(
        onTap: onPressed,
        shape: squircle(radius),
        highlight: pressed,
        haptic: primary ? HapticFeedback.mediumImpact : null,
        surface: (child) => variant == ButtonVariant.glass || primary
            ? GlassSurface(radius: radius, tint: primary ? background : null, glow: shine && enabled, child: child)
            : DecoratedBox(
                decoration: squircleBox(
                  color: background,
                  radius: radius,
                  side: BorderSide(color: border),
                ),
                child: child,
              ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (shine && enabled) Positioned.fill(child: Shine(shape: squircle(radius))),
            Container(
              height: resolved.height,
              constraints: BoxConstraints(minWidth: math.max(resolved.height, minWidth)),
              padding: EdgeInsets.symmetric(horizontal: iconOnly ? 0 : resolved.padding),
              // `Container.alignment` rozciągałoby przycisk na całą wolną szerokość.
              child: Center(widthFactor: 1, child: content),
            ),
          ],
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

/// Okrągły szklany przycisk z samą ikonką, przypięty do krawędzi czegoś większego.
class RoundButton extends StatelessWidget {
  const RoundButton({super.key, required this.label, required this.icon, required this.onPressed});

  static const size = 48.0;

  final String label;
  final AppIcon icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: onPressed != null,
    label: label,
    onTap: onPressed,
    excludeSemantics: true,
    child: Tooltip(
      message: label,
      child: Pressable(
        onTap: onPressed,
        shape: const CircleBorder(),
        surface: (child) => GlassSurface.round(child: child),
        highlight: AppColors.accentGlow,
        child: SizedBox.square(
          dimension: size,
          child: Center(child: AppIconView(icon, size: 26, color: AppColors.textPrimary)),
        ),
      ),
    ),
  );
}

/// Licznik na wyzwalaczu: liczba aktywnych filtrów, znajomi online, zaproszenia.
class CountBadge extends StatelessWidget {
  const CountBadge(this.count, {super.key, this.pending = false});

  final int count;
  final bool pending;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minWidth: 20),
    height: 20,
    padding: const EdgeInsets.symmetric(horizontal: 6),
    alignment: Alignment.center,
    decoration: squircleBox(color: pending ? AppColors.amberFlame : AppColors.accent, radius: 999),
    child: Text(
      '$count',
      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.onAccent, height: 1),
    ),
  );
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
  late final TextEditingController _controller = TextEditingController(text: widget.value);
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
    final small = InPanel.of(context);
    final size = small ? ButtonSize.small : ButtonSize.normal;
    final fontSize = small ? InPanel.fontSize : AppText.base;
    final borderColor = widget.conflict ? AppColors.danger : AppColors.borderStrong;

    // Ramka obejmuje tylko wiersz z marginesem, a nie całą wysokość pola, więc margines ma ją dopełnić (interlinia to 1,5).
    final line = MediaQuery.textScalerOf(context).scale(fontSize) * 1.5;
    final vertical = widget.maxLines > 1 ? 10.0 : math.max(0.0, (size.height - line) / 2);

    SquircleInputBorder outline(Color color) => SquircleInputBorder(
      radius: Radii.sm,
      borderSide: BorderSide(color: color),
    );

    return SizedBox(
      height: widget.maxLines == 1 ? size.height : null,
      child: TextField(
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
        style: TextStyle(fontSize: fontSize, color: AppColors.textPrimary),
        cursorColor: AppColors.accent,
        decoration: InputDecoration(
          isDense: true,
          hintText: widget.placeholder,
          hintStyle: TextStyle(fontSize: fontSize, color: AppColors.textMuted.withValues(alpha: 0.7)),
          filled: true,
          fillColor: AppColors.surfaceBase,
          contentPadding: EdgeInsets.symmetric(horizontal: widget.dense ? 4 : 12, vertical: vertical),
          enabledBorder: outline(borderColor),
          disabledBorder: outline(AppColors.borderSubtle),
          focusedBorder: outline(widget.conflict ? AppColors.danger : AppColors.accent),
          border: outline(borderColor),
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
  Widget build(BuildContext context) {
    final fontSize = InPanel.of(context) ? InPanel.fontSize : AppText.sm;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: Space.s1),
          child: Row(
            children: [
              Flexible(
                child: Text(
                  label,
                  style: TextStyle(fontSize: fontSize, color: AppColors.textMuted, fontWeight: FontWeight.w600),
                ),
              ),
              if (hint != null) HelpTip(hint!),
              const Spacer(),
              ?trailing,
            ],
          ),
        ),
        child,
        if (note != null)
          Padding(
            padding: const EdgeInsets.only(top: Space.s1),
            child: Text(
              note!,
              style: TextStyle(fontSize: fontSize, color: AppColors.textMuted),
            ),
          ),
      ],
    );
  }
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
  Widget build(BuildContext context) {
    final fontSize = InPanel.of(context) ? InPanel.fontSize : AppText.base;
    final box = Container(
      width: 20,
      height: 20,
      decoration: ShapeDecoration(
        shape: (radio ? const CircleBorder() : squircle(Radii.xs)).copyWith(
          side: BorderSide(color: value ? AppColors.accent : AppColors.borderStrong, width: 2),
        ),
        color: value && !radio ? AppColors.accent : AppColors.surfaceBase,
      ),
      alignment: Alignment.center,
      child: !value
          ? null
          : radio
          ? Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: AppColors.accent, shape: BoxShape.circle),
            )
          : AppIconView(AppIcon.check, size: 14, color: AppColors.onAccent),
    );

    return Semantics(
      checked: value,
      inMutuallyExclusiveGroup: radio,
      enabled: enabled,
      child: Opacity(
        opacity: enabled ? 1 : 0.45,
        child: InkWell(
          customBorder: squircle(Radii.sm),
          onTap: enabled ? () => onChanged(radio ? true : !value) : null,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Row(
              children: [
                box,
                const SizedBox(width: Space.s3),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(fontSize: fontSize, color: AppColors.textPrimary),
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

  /// Nagłówek arkusza z listą - zwykle etykieta pola.
  final String? title;
  final bool conflict;

  @override
  Widget build(BuildContext context) {
    final small = InPanel.of(context);
    final size = small ? ButtonSize.small : ButtonSize.normal;
    final fontSize = small ? InPanel.fontSize : AppText.base;
    final chosen = options.where((option) => option.value == value).firstOrNull;
    final active = enabled && options.isNotEmpty;

    return Semantics(
      button: true,
      enabled: active,
      label: '${title ?? ''} ${chosen?.label ?? placeholder ?? ''}'.trim(),
      excludeSemantics: true,
      child: Opacity(
        opacity: active ? 1 : 0.5,
        child: Material(
          color: AppColors.surfaceBase,
          shape: squircle(Radii.sm, side: BorderSide(color: conflict ? AppColors.danger : AppColors.borderStrong)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: active ? () => _open(context) : null,
            child: Container(
              constraints: BoxConstraints(minHeight: size.height),
              padding: const EdgeInsets.only(left: 12, right: 8),
              child: Row(
                children: [
                  Expanded(
                    child: DefaultTextStyle.merge(
                      style: TextStyle(fontSize: fontSize, color: chosen == null ? AppColors.textMuted : AppColors.textPrimary),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      child: chosen == null
                          ? Text(placeholder ?? '', maxLines: 1, overflow: TextOverflow.ellipsis)
                          : (chosen.valueWidget ?? chosen.labelWidget ?? Text(chosen.label, maxLines: 1, overflow: TextOverflow.ellipsis)),
                    ),
                  ),
                  Transform.rotate(angle: 1.5708, child: AppIconView(AppIcon.chevron, size: 16, color: AppColors.textMuted)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _open(BuildContext context) async {
    final picked = await showPanelSheet<ComboOption<T>>(
      context,
      title: title,
      builder: (sheetContext) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final option in options)
            _OptionRow(
              selected: option.value == value,
              disabled: option.disabled,
              onTap: () => Navigator.of(sheetContext).pop(option),
              onLongPress: option.onLongPress,
              child: option.labelWidget ?? Text(option.label),
            ),
        ],
      ),
    );
    if (picked != null && picked.value != value) {
      onChanged(picked.value);
    }
  }
}

class _OptionRow extends StatelessWidget {
  const _OptionRow({required this.selected, required this.disabled, required this.onTap, required this.child, this.onLongPress});

  final bool selected;
  final bool disabled;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    enabled: !disabled,
    button: true,
    child: InkWell(
      customBorder: squircle(Radii.sm),
      onTap: disabled ? null : onTap,
      onLongPress: onLongPress,
      child: Container(
        constraints: const BoxConstraints(minHeight: 44),
        padding: const EdgeInsets.symmetric(horizontal: Space.s2, vertical: Space.s2),
        decoration: squircleBox(color: selected ? AppColors.accentSoft : null, radius: Radii.sm),
        alignment: Alignment.centerLeft,
        child: DefaultTextStyle.merge(
          style: TextStyle(
            fontSize: InPanel.fontSize,
            color: disabled ? AppColors.danger.withValues(alpha: 0.8) : (selected ? AppColors.accent : AppColors.textPrimary),
          ),
          child: child,
        ),
      ),
    ),
  );
}

/// Arkusz od dołu - jedyny sposób, w jaki coś się w tej aplikacji otwiera (DESIGN.md, rozdz. 5: jeden komponent panelu).
/// Przeciągnięcie w dół albo stuknięcie obok zamyka go; treść przewija się, kiedy jest dłuższa niż ekran.
///
/// `dimBackground: false` zostawia ekran nad arkuszem w pełnych kolorach - dla ustawień, których skutek widać od razu.
Future<R?> showPanelSheet<R>(
  BuildContext context, {
  String? title,
  required WidgetBuilder builder,
  List<Widget> Function(BuildContext context)? footer,
  bool scroll = true,
  bool dimBackground = true,
}) {
  return showModalBottomSheet<R>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    barrierColor: dimBackground ? null : Colors.transparent,
    constraints: const BoxConstraints(maxWidth: 640),
    builder: (sheetContext) {
      final media = MediaQuery.of(sheetContext);
      final body = Padding(
        padding: const EdgeInsets.fromLTRB(Space.s4, 0, Space.s4, Space.s4),
        child: Builder(builder: builder),
      );

      return InPanel(
        child: DefaultTextStyle.merge(
          style: TextStyle(fontSize: InPanel.fontSize, color: AppColors.textPrimary),
          child: Padding(
            padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: media.size.height * 0.85),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (title != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(Space.s4, 0, Space.s4, Space.s3),
                      child: Text(
                        title,
                        style: TextStyle(fontSize: InPanel.fontSize, fontWeight: FontWeight.w700, color: AppColors.textMuted, letterSpacing: 0.4),
                      ),
                    ),
                  Flexible(child: scroll ? SingleChildScrollView(child: body) : body),
                  if (footer != null)
                    Container(
                      decoration: BoxDecoration(
                        border: Border(top: BorderSide(color: AppColors.borderSubtle)),
                      ),
                      padding: const EdgeInsets.fromLTRB(Space.s4, Space.s3, Space.s4, Space.s3),
                      child: Builder(
                        builder: (footerContext) =>
                            Wrap(alignment: WrapAlignment.end, spacing: Space.s2, runSpacing: Space.s2, children: footer(footerContext)),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

/// Część arkusza, oddzielona od poprzedniej kreską.
class PanelSection extends StatelessWidget {
  const PanelSection({super.key, required this.children, this.title, this.first = false});

  final List<Widget> children;
  final String? title;
  final bool first;

  @override
  Widget build(BuildContext context) => Container(
    decoration: first
        ? null
        : BoxDecoration(
            border: Border(top: BorderSide(color: AppColors.borderSubtle)),
          ),
    padding: EdgeInsets.only(top: first ? 0 : Space.s3, bottom: Space.s3),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title != null)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.s2),
            child: Text(
              title!.toUpperCase(),
              style: TextStyle(fontSize: InPanel.fontSize, fontWeight: FontWeight.w700, color: AppColors.textMuted, letterSpacing: 0.6),
            ),
          ),
        ...spaced(children, Space.s2),
      ],
    ),
  );
}

class PanelNote extends StatelessWidget {
  const PanelNote(this.text, {super.key, this.error = false});

  final String text;
  final bool error;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: TextStyle(fontSize: InPanel.of(context) ? InPanel.fontSize : AppText.sm, color: error ? AppColors.danger : AppColors.textMuted, height: 1.4),
  );
}

List<Widget> spaced(List<Widget> children, double gap) => [
  for (var index = 0; index < children.length; index++) ...[if (index > 0) SizedBox(height: gap), children[index]],
];

/// Pozycja listy komend albo miejsc: do lewej, z ikonką (DESIGN.md, rozdz. 3).
class MenuRow extends StatelessWidget {
  const MenuRow({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.size,
    this.leave = false,
    this.current = false,
    this.trailing,
    this.enabled = true,
  });

  final AppIcon icon;
  final String label;
  final VoidCallback onTap;
  final ButtonSize? size;

  /// Wyjście (wylogowanie): czerwony kolor przy dotknięciu, oddzielone od zwykłych pozycji.
  final bool leave;
  final bool current;
  final Widget? trailing;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final resolved = _sizeFor(context, size);
    final color = current ? AppColors.accent : AppColors.textPrimary;

    return Semantics(
      button: true,
      selected: current,
      enabled: enabled,
      child: Opacity(
        opacity: enabled ? 1 : 0.45,
        child: InkWell(
          customBorder: squircle(Radii.sm),
          onTap: enabled ? onTap : null,
          highlightColor: leave ? AppColors.dangerSoft : AppColors.surfaceHover,
          child: Container(
            height: resolved.height,
            padding: const EdgeInsets.symmetric(horizontal: Space.s3),
            decoration: squircleBox(color: current ? AppColors.accentSoft : null, radius: Radii.sm),
            child: Row(
              children: [
                AppIconView(icon, size: resolved.iconSize, color: color),
                const SizedBox(width: Space.s3),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: resolved.fontSize, color: color, fontWeight: FontWeight.w600),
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
}

/// Okno modalne: tytuł, treść, odpowiedzi - małe, przy prawej krawędzi.
Future<R?> showAppDialog<R>(
  BuildContext context, {
  required String title,
  required WidgetBuilder builder,
  required List<Widget> Function(BuildContext dialogContext) actions,
  bool dismissible = true,
}) {
  return showDialog<R>(
    context: context,
    barrierDismissible: dismissible,
    builder: (dialogContext) => InPanel(
      child: AlertDialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: Space.s4, vertical: Space.s5),
        titlePadding: const EdgeInsets.fromLTRB(Space.s5, Space.s5, Space.s5, Space.s2),
        contentPadding: const EdgeInsets.symmetric(horizontal: Space.s5),
        actionsPadding: const EdgeInsets.all(Space.s4),
        title: Text(
          title,
          style: TextStyle(fontSize: AppText.lg, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
        ),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520, minWidth: 280),
          child: SingleChildScrollView(
            child: DefaultTextStyle.merge(
              style: TextStyle(fontSize: AppText.sm, color: AppColors.textPrimary, height: 1.45),
              child: Builder(builder: builder),
            ),
          ),
        ),
        actions: [Wrap(alignment: WrapAlignment.end, spacing: Space.s2, runSpacing: Space.s2, children: actions(dialogContext))],
      ),
    ),
  );
}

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
    builder: (_) => Text(question),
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
              color: AppColors.surfaceOverlay,
              elevation: 8,
              shape: squircle(Radii.md, side: BorderSide(color: AppColors.borderStrong)),
              child: Padding(
                padding: const EdgeInsets.all(Space.s3),
                child: DefaultTextStyle(
                  style: TextStyle(fontSize: AppText.xs, color: AppColors.textPrimary, height: 1.4, fontFamily: appFont, fontFeatures: appFontFeatures),
                  child: child,
                ),
              ),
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

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Co to znaczy? $text',
    excludeSemantics: true,
    child: Builder(
      builder: (anchorContext) => InkResponse(
        radius: 22,
        onTap: () => showBubble(anchorContext, child: Text(text)),
        child: Container(
          width: 32,
          height: 28,
          alignment: Alignment.center,
          child: Container(
            width: 18,
            height: 18,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.textMuted),
            ),
            child: Text(
              '?',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.textMuted, height: 1),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Pasek stron: ‹ + okno pięciu numerów wokół bieżącej + › (DESIGN.md, rozdz. 9).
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

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.s3),
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: Space.s2,
        runSpacing: Space.s2,
        children: [
          Transform.flip(
            flipX: true,
            child: AppButton(
              label: 'Poprzednia strona',
              icon: AppIcon.chevron,
              iconOnly: true,
              size: ButtonSize.small,
              onPressed: busy || page <= 1 ? null : () => onPage(page - 1),
            ),
          ),
          for (final number in shown)
            AppButton(label: '$number', size: ButtonSize.small, selected: number == page, onPressed: busy ? null : () => onPage(number)),
          AppButton(
            label: 'Następna strona',
            icon: AppIcon.chevron,
            iconOnly: true,
            size: ButtonSize.small,
            onPressed: busy || page >= pages ? null : () => onPage(page + 1),
          ),
        ],
      ),
    );
  }
}

/// Komunikat widoku pod paskiem: błąd albo informacja. Na telefonie nie mieści się obok komend, więc dostaje własny wiersz.
class StatusStrip extends StatelessWidget {
  const StatusStrip({super.key, required this.text, this.error = false, this.onDismiss});

  final String text;
  final bool error;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(Space.s4, Space.s2, Space.s1, Space.s2),
      decoration: BoxDecoration(
        color: error ? AppColors.dangerSoft : AppColors.accentSoft,
        border: Border(bottom: BorderSide(color: AppColors.borderSubtle)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: AppText.sm, color: error ? AppColors.danger : AppColors.accent),
            ),
          ),
          if (onDismiss != null)
            IconButton(
              tooltip: 'Zamknij komunikat',
              onPressed: onDismiss,
              icon: AppIconView(AppIcon.close, size: 16, color: error ? AppColors.danger : AppColors.accent),
            ),
        ],
      ),
    ),
  );
}

/// Kręcące się kółko: coś trwa.
class Spinner extends StatelessWidget {
  const Spinner({super.key, this.size = 16});

  final double size;

  @override
  Widget build(BuildContext context) => SizedBox(width: size, height: size, child: const CircularProgressIndicator(strokeWidth: 2));
}

/// Karta - powierzchnia o jeden stopień wyżej niż tło, z ramką.
class AppCard extends StatelessWidget {
  const AppCard({super.key, required this.child, this.padding = const EdgeInsets.all(Space.s4), this.borderColor, this.onTap});

  final Widget child;
  final EdgeInsets padding;
  final Color? borderColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.surfaceRaised,
    shape: squircle(Radii.lg, side: BorderSide(color: borderColor ?? AppColors.borderSubtle)),
    clipBehavior: Clip.antiAlias,
    child: onTap == null
        ? Padding(padding: padding, child: child)
        : InkWell(
            onTap: onTap,
            child: Padding(padding: padding, child: child),
          ),
  );
}

/// Nagłówek sekcji w karcie.
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: TextStyle(fontSize: AppText.base, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
  );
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

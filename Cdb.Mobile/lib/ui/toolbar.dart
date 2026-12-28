import 'package:material_ui/material_ui.dart';

import 'controls.dart';
import 'icons.dart';
import 'theme.dart';

/// Kiedy komenda oddaje swoje słowo, gdy pasek przestaje się mieścić.
enum Keep {
  /// Pierwsza milknie - znak plusa przy „Dodaj" mówi to samo co słowo.
  none,

  /// Oddaje słowo jako ostatnia: ta jedna komenda, po którą użytkownik przyszedł.
  longer,

  /// Nigdy nie oddaje słowa, najwyżej je skraca - sam znak nie powie, który system jest otwarty.
  always,
}

class ToolCommand {
  const ToolCommand({
    required this.label,
    required this.icon,
    required this.onPressed,
    this.variant = ButtonVariant.standard,
    this.keep = Keep.none,
    this.badges = const [],
  });

  final String label;
  final AppIcon icon;
  final VoidCallback? onPressed;
  final ButtonVariant variant;
  final Keep keep;
  final List<Widget> badges;
}

/// Jedyny pasek, z którego steruje się widokiem narzędzia: komendy od lewej, stan widoku po prawej (DESIGN.md, rozdz. 4).
///
/// Zawsze jedna linijka. Kiedy komendy się nie mieszczą, tracą słowa - **mierzone**, a nie zgadywane progiem szerokości ekranu -
/// po kolei: najpierw zwykłe, potem `Keep.longer`, a `Keep.always` najwyżej się skraca. Słowo zostaje w drzewie dostępności.
///
/// Komunikat widoku (błąd, informacja) nie mieści się na telefonie obok komend, więc stoi wierszem niżej, na całą szerokość.
class ToolBar extends StatelessWidget {
  const ToolBar({super.key, required this.commands, this.status, this.busy = false, this.message, this.error, this.onDismissMessage});

  final List<ToolCommand> commands;

  /// Krótki stan po prawej: licznik wyników, „Szukam…".
  final String? status;
  final bool busy;
  final String? message;
  final String? error;
  final VoidCallback? onDismissMessage;

  static const _gap = Space.s2;
  static const _padding = Space.s3;

  @override
  Widget build(BuildContext context) {
    final strip = error ?? message;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          decoration: const BoxDecoration(
            color: AppColors.surfaceRaised,
            border: Border(bottom: BorderSide(color: AppColors.borderSubtle)),
          ),
          padding: const EdgeInsets.symmetric(horizontal: _padding, vertical: Space.s2),
          child: LayoutBuilder(builder: (context, constraints) => _row(constraints.maxWidth, MediaQuery.textScalerOf(context))),
        ),
        if (strip != null) StatusStrip(text: strip, error: error != null, onDismiss: onDismissMessage),
      ],
    );
  }

  Widget _row(double width, TextScaler textScaler) {
    // Stopnie oddawania miejsca: 1 - słowa zwykłych komend, 2 - także `Keep.longer`, a `Keep.always` się skraca,
    // 3 - słowo stanu (zostaje kółko), 4 - nawet `Keep.always` zostaje samą ikonką. Każdy stopień jest mierzony.
    double room(int level) {
      final statusWidth = _statusWidth(textScaler, withText: level < 3);
      return width - statusWidth - (statusWidth > 0 ? _gap : 0);
    }

    double needed(int level) {
      var total = 0.0;
      for (final command in commands) {
        final iconOnly = _iconOnly(command, level);
        if (level >= 2 && !iconOnly && command.keep == Keep.always) {
          // Skracana etykieta musi zachować choć kilka liter, inaczej zostaje sam wielokropek.
          total += ButtonSize.normal.padding * 2 + ButtonSize.normal.iconSize + ButtonSize.normal.gap + _shortestLabel + command.badges.length * 26;
        } else {
          total += AppButton.measure(label: command.label, icon: command.icon, iconOnly: iconOnly, badges: command.badges.length, textScaler: textScaler);
        }
      }
      return total + _gap * (commands.length - 1).clamp(0, 999);
    }

    var level = 0;
    while (level < 4 && needed(level) > room(level)) {
      level++;
    }
    final statusWidth = _statusWidth(textScaler, withText: level < 3);
    final showStatusText = level < 3;

    final buttons = <Widget>[];
    for (var index = 0; index < commands.length; index++) {
      final command = commands[index];
      final shrink = level >= 2 && command.keep == Keep.always && !_iconOnly(command, level);
      final button = AppButton(
        label: command.label,
        icon: command.icon,
        onPressed: command.onPressed,
        variant: command.variant,
        iconOnly: _iconOnly(command, level),
        badges: command.badges,
        shrinkLabel: shrink,
      );
      if (index > 0) {
        buttons.add(const SizedBox(width: _gap));
      }
      // Duży współczynnik: skracana etykieta bierze prawie całe wolne miejsce, a nie połowę dzieloną z odstępem do stanu.
      buttons.add(shrink ? Flexible(flex: 100, child: button) : button);
    }

    return SizedBox(
      height: ButtonSize.normal.height,
      child: Row(
        children: [
          ...buttons,
          const Spacer(),
          if (statusWidth > 0)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (busy) const Spinner(),
                if (busy && status != null && showStatusText) const SizedBox(width: Space.s2),
                if (status != null && showStatusText)
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      status!,
                      maxLines: 1,
                      style: const TextStyle(fontSize: AppText.xs, color: AppColors.textMuted, letterSpacing: 0),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  bool _iconOnly(ToolCommand command, int level) => switch (command.keep) {
    Keep.none => level >= 1,
    Keep.longer => level >= 2,
    Keep.always => level >= 4,
  };

  /// Najkrótsze skrócenie etykiety, które jeszcze coś mówi.
  static const _shortestLabel = 48.0;

  double _statusWidth(TextScaler textScaler, {bool withText = true}) {
    if (status == null || !withText) {
      return busy ? 16 : 0;
    }
    final painter = TextPainter(
      text: TextSpan(
        text: status,
        style: const TextStyle(fontSize: AppText.xs, fontFamily: appFont, fontFeatures: appFontFeatures, letterSpacing: 0),
      ),
      textDirection: TextDirection.ltr,
      textScaler: textScaler,
      maxLines: 1,
    )..layout();
    return painter.width + (busy ? 16 + Space.s2 : 0) + 1;
  }
}

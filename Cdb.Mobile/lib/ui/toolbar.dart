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
          decoration: BoxDecoration(border: Border(bottom: appLine(context))),
          padding: const EdgeInsets.symmetric(horizontal: _padding, vertical: Space.s2),
          child: LayoutBuilder(
            builder: (context, constraints) => _row(constraints.maxWidth, DefaultTextStyle.of(context).style, MediaQuery.textScalerOf(context)),
          ),
        ),
        if (strip != null) StatusStrip(text: strip, error: error != null, onDismiss: onDismissMessage),
      ],
    );
  }

  Widget _row(double width, TextStyle style, TextScaler textScaler) {
    // Stopnie oddawania miejsca: 1 - słowa zwykłych komend, 2 - także `Keep.longer`, a `Keep.always` się skraca,
    // 3 - słowa stanu (zostaje wielokropek), 4 - nawet `Keep.always` zostaje samą ikonką. Każdy stopień jest mierzony.
    String? statusAt(int level) => level < 3 ? status ?? (busy ? '…' : null) : (busy ? '…' : null);

    double room(int level) {
      final text = statusAt(level);
      return text == null ? width : width - measureText(text, style, textScaler) - _gap;
    }

    double needed(int level) {
      var total = 0.0;
      for (final command in commands) {
        final iconOnly = _iconOnly(command, level);
        // Skracana etykieta musi zachować choć kilka liter, inaczej zostaje sam wielokropek.
        final shortened = level >= 2 && !iconOnly && command.keep == Keep.always;
        total += AppButton.measure(shortened ? 'WWW…' : command.label, style: style, textScaler: textScaler, iconOnly: iconOnly, badges: command.badges.length);
      }
      return total + _gap * (commands.length - 1).clamp(0, 999);
    }

    var level = 0;
    while (level < 4 && needed(level) > room(level)) {
      level++;
    }
    final statusText = statusAt(level);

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
          if (statusText != null) Semantics(liveRegion: true, child: Text(statusText, maxLines: 1)),
        ],
      ),
    );
  }

  bool _iconOnly(ToolCommand command, int level) => switch (command.keep) {
    Keep.none => level >= 1,
    Keep.longer => level >= 2,
    Keep.always => level >= 4,
  };
}

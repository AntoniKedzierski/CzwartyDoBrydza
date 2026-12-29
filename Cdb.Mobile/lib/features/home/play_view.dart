import 'dart:math' as math;
import 'dart:ui';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/models.dart';
import '../../core/session.dart';
import '../../shell/navigation.dart';
import '../../ui/controls.dart';
import '../../ui/icons.dart';
import '../../ui/motion.dart';
import '../../ui/pull_up.dart';
import '../../ui/theme.dart';
import '../../ui/tiles.dart';
import '../bidding/manage_systems_page.dart';
import '../trio/trio_page.dart';
import 'invite.dart';
import 'system_card.dart';
import 'systems_controller.dart';
import 'systems_view.dart';

/// Ekran startowy: skrót wybranego systemu, a przed nim, zachodząc na jego dół, dwie główne akcje. Pociągnięcie w górę rozwija
/// kartę na cały widok, a przyciski zjeżdżają jej z drogi pod szkło shella.
class PlayView extends StatelessWidget {
  const PlayView({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<SystemsController>();
    final digest = controller.digest;
    if (digest != null) {
      return _SystemStage(system: digest);
    }

    return SafeArea(
      minimum: const EdgeInsets.symmetric(horizontal: Space.s4),
      child: Padding(
        padding: EdgeInsets.only(bottom: _SystemStageState._liftOf(context)),
        child: Column(
          children: [
            const _Shortcuts(),
            Expanded(
              child: controller.error != null
                  ? RetryNote(text: controller.error!, onRetry: controller.refresh)
                  : controller.loaded && controller.chosen == null
                  ? EmptyState(
                      icon: AppIcon.layers,
                      text: 'Nie masz jeszcze systemu. Skopiuj gotowy albo utwórz własny.',
                      action: AppButton(
                        label: 'Wybierz system',
                        icon: AppIcon.plus,
                        variant: ButtonVariant.glass,
                        onPressed: () => goTo(const ManageSystemsPage(), ManageSystemsPage.routeName),
                      ),
                    )
                  : const Center(child: Spinner(size: 28)),
            ),
            const _Actions(),
          ],
        ),
      ),
    );
  }
}

class _SystemStage extends StatefulWidget {
  const _SystemStage({required this.system});

  final SystemDigest system;

  @override
  State<_SystemStage> createState() => _SystemStageState();
}

class _SystemStageState extends State<_SystemStage> {
  /// Ile karta schodzi poniżej połowy przycisków, żeby to łuk jej rogu trafiał w połowę ich bocznej krawędzi.
  static const _cornerDip = 1.5;

  /// Najkrótsza droga palca do pełnego rozwinięcia, gdy karta już zwinięta sięga prawie do góry.
  static const _minTravel = 140.0;

  /// Na jakiej wysokości ekranu, licząc od dołu, leży środek przycisków: tam, gdzie kciuk sięga bez przekładania telefonu.
  static const _thumb = 0.28;

  /// Na tablecie karta nie rozciąga się na cały ekran.
  static const _maxWidth = 480.0;

  /// Od paska zakładek `Space.s4` odsuwa już sam shell.
  static const _minLift = SystemCard.gap - Space.s4;

  static double _liftOf(BuildContext context) =>
      math.max(_minLift, MediaQuery.sizeOf(context).height * _thumb - MediaQuery.paddingOf(context).bottom - ButtonSize.large.height / 2);

  // Do pierwszego pomiaru przybliżone; karta dopiero się wtedy pojawia, więc poprawki nie widać.
  double _header = 122;
  double _highlight = 220;
  double _details = 700;

  @override
  Widget build(BuildContext context) {
    // Raz na widok, a nie na klatkę: przy rozwijaniu zmienia się tylko ramka wokół nich.
    final header = Measured(onHeight: (height) => setState(() => _header = height), child: SystemHeader(widget.system));
    final highlight = Measured(
      onHeight: (height) => setState(() => _highlight = height),
      child: RepaintBoundary(child: SystemHighlight(widget.system)),
    );
    final details = Measured(
      onHeight: (height) => setState(() => _details = height),
      child: RepaintBoundary(child: SystemDetails(widget.system)),
    );
    final insets = MediaQuery.paddingOf(context);
    // Tutaj, a nie w środku: `SafeArea` zdejmuje odstępy, od których to zależy.
    final wantedLift = _liftOf(context);

    return SafeArea(
      minimum: const EdgeInsets.symmetric(horizontal: Space.s4),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final Size(:width, :height) = constraints.biggest;
          final cardWidth = math.min(width, _maxWidth);
          final overlap = ButtonSize.large.height / 2 + _cornerDip;
          final natural = _header + _highlight + SystemCard.gap + overlap;
          final free = height - ButtonSize.normal.height - Space.s2 - (ButtonSize.large.height - overlap);
          // Wysoka karta zabiera przyciskom wysokość, zanim zacznie się zmniejszać.
          final lift = wantedLift.clamp(_minLift, math.max(_minLift, free - natural)).toDouble();
          final dock = lift + ButtonSize.large.height - overlap;
          final room = free - lift;
          // Rozmiary na karcie są dosłowne; skrót maleje tylko na ekranie, na którym inaczej by się nie zmieścił.
          final closedScale = math.min(1.0, room / natural);
          final closedTop = height - dock - natural * closedScale;

          return PullUp(
            travel: math.max(closedTop, _minTravel),
            overflow: math.max(0, _header + _highlight + _details - height),
            builder: (progress, scrolled) {
              final scale = lerpDouble(closedScale, 1, progress)!;
              final top = closedTop * (1 - progress);
              final bottom = dock * (1 - progress);
              // Przyciski znikają wcześniej, niż karta się rozwinie.
              final away = math.min(1.0, progress * 1.3);
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    top: top,
                    bottom: bottom,
                    left: (width - cardWidth * scale) / 2,
                    width: cardWidth * scale,
                    child: Reveal(
                      child: Floating(
                        amount: 1 - progress,
                        child: FittedBox(
                          fit: BoxFit.fill,
                          child: SizedBox(
                            width: cardWidth,
                            height: (height - top - bottom) / scale,
                            child: SystemCard(progress: progress, scrolled: scrolled / scale, header: header, highlight: highlight, details: details),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    top: -away * Space.s5,
                    left: 0,
                    right: 0,
                    child: IgnorePointer(
                      ignoring: progress > 0.1,
                      child: Opacity(opacity: math.max(0, 1 - progress * 2), child: const _Shortcuts()),
                    ),
                  ),
                  Positioned(
                    bottom: lift - away * (insets.bottom + lift + ButtonSize.large.height + Space.s4),
                    left: 0,
                    right: 0,
                    child: IgnorePointer(ignoring: progress > 0.1, child: const _Actions()),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

class _Shortcuts extends StatelessWidget {
  const _Shortcuts();

  static Future<void> _help(BuildContext context) => showPanelSheet<void>(
    context,
    title: 'JAK SIĘ GRA',
    builder: (_) => PanelSection(
      first: true,
      children: const [
        PanelNote('Gracie we troje prawdziwymi kartami, każdy ze swoim telefonem. Czwartym jest bot.'),
        PanelNote('„Graj” zakłada stół, „Zaproś” od razu wysyła zaproszenie. Każdy wybiera system, którym licytuje jego bot - twoim jest ten z karty.'),
        PanelNote('Rozdajcie karty i zaznaczcie swoje w aplikacji. Kart bota nie odkrywajcie: to te, których nikt nie zaznaczył.'),
        PanelNote('Licytuje się w telefonie, a rozgrywa na stole. Bot zostaje wtedy dziadkiem, a rozgrywający wpisuje liczbę lew.'),
        PanelNote('Pary zmieniają się po każdym rozdaniu i każdy zbiera punkty na własne konto.'),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      AppButton(label: 'Pomoc', icon: AppIcon.help, variant: ButtonVariant.glass, onPressed: () => _help(context)),
      // Serwer nie zapisuje jeszcze rozegranych gier.
      const AppButton(label: 'Historia', icon: AppIcon.history, variant: ButtonVariant.glass),
    ],
  );
}

class _Actions extends StatelessWidget {
  const _Actions();

  @override
  Widget build(BuildContext context) {
    final seated = context.select<RealtimeController, bool>((realtime) => realtime.trio != null);

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      spacing: Space.s3,
      children: [
        Flexible(
          child: AppButton(
            label: seated ? 'Wróć do gry' : 'Graj',
            icon: AppIcon.play,
            size: ButtonSize.large,
            variant: ButtonVariant.primary,
            shine: true,
            minWidth: 150,
            onPressed: () => goTo(TrioPage(systemId: context.read<SystemsController>().chosen?.id), TrioPage.routeName),
          ),
        ),
        Flexible(
          child: AppButton(
            label: 'Zaproś',
            icon: AppIcon.userPlus,
            size: ButtonSize.large,
            variant: ButtonVariant.glass,
            minWidth: 150,
            onPressed: () => chooseWhomToInvite(context),
          ),
        ),
      ],
    );
  }
}

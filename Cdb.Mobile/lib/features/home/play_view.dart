import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/models.dart';
import '../../core/session.dart';
import '../../shell/navigation.dart';
import '../../ui/controls.dart';
import '../../ui/icons.dart';
import '../../ui/theme.dart';
import '../../ui/tiles.dart';
import '../bidding/manage_systems_page.dart';
import '../preview/preview_page.dart';
import '../trio/trio_page.dart';
import 'system_card.dart';
import 'systems_controller.dart';
import 'systems_view.dart';

/// Ekran startowy: wybrany system, a pod nim dwie główne akcje.
class PlayView extends StatelessWidget {
  const PlayView({super.key});

  /// Od dolnej krawędzi rysunku ikonek nagłówka do początku widoku: odstęp nad kartą liczy się od tego, co widać.
  static final _underHeader = Space.s2 + (ButtonSize.normal.height - 22) / 2;

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<SystemsController>();
    final digest = controller.digest;
    final screen = MediaQuery.sizeOf(context).height;
    final actions = ButtonSize.large.height;
    final above = max(0.0, screen * ScreenParts.space - _underHeader);

    final below = screen * (ScreenParts.space - ScreenParts.tabsGap);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.s4),
      child: digest != null
          ? SystemCard(digest, above: above, below: below, actionsHeight: actions, actions: const _Actions())
          : Stack(
              fit: StackFit.expand,
              children: [
                Padding(
                  padding: EdgeInsets.only(top: above, bottom: below + actions),
                  child: controller.error != null
                      ? RetryNote(text: controller.error!, onRetry: controller.refresh)
                      : controller.loaded && controller.chosen == null
                      ? EmptyState(
                          icon: AppIcon.layers,
                          text: 'Nie masz jeszcze systemu. Skopiuj gotowy albo utwórz własny.',
                          action: AppButton(
                            label: 'Wybierz system',
                            icon: AppIcon.plus,
                            onPressed: () => goTo(const ManageSystemsPage(), ManageSystemsPage.routeName),
                          ),
                        )
                      : const Loading(),
                ),
                Positioned(left: 0, right: 0, bottom: below, height: actions, child: const _Actions()),
              ],
            ),
    );
  }
}

/// Pomoc i historia - stoją w nagłówku, obok ustawień.
class PlayShortcuts extends StatelessWidget {
  const PlayShortcuts({super.key});

  static Future<void> _help(BuildContext context) => showPanelSheet<void>(
    context,
    title: 'Jak się gra',
    builder: (_) => const PanelSection(
      first: true,
      children: [
        PanelNote('Gracie we troje prawdziwymi kartami, każdy ze swoim telefonem. Czwartym jest bot.'),
        PanelNote(
          '„Graj” zakłada stół. Zaprosisz do niego przy stole albo z zakładki Znajomi. Każdy wybiera system, którym licytuje jego bot - twoim jest ten z karty.',
        ),
        PanelNote('Rozdajcie karty i zaznaczcie swoje w aplikacji. Kart bota nie odkrywajcie: to te, których nikt nie zaznaczył.'),
        PanelNote('Licytuje się w telefonie, a rozgrywa na stole. Bot zostaje wtedy dziadkiem, a rozgrywający wpisuje liczbę lew.'),
        PanelNote('Pary zmieniają się po każdym rozdaniu i każdy zbiera punkty na własne konto.'),
        PanelNote('„Podgląd” to ściąga z systemu z karty. W dół - dalsza licytacja, w górę - wstecz, w bok - inna odzywka, stuknięcie - szczegóły.'),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      AppButton(label: 'Pomoc', icon: AppIcon.help, iconOnly: true, framed: false, onPressed: () => _help(context)),
      // Serwer nie zapisuje jeszcze rozegranych gier.
      const AppButton(label: 'Historia', icon: AppIcon.history, iconOnly: true, framed: false),
    ],
  );
}

class _Actions extends StatelessWidget {
  const _Actions();

  static const _width = 152.0;
  static const _gap = 18.0;

  @override
  Widget build(BuildContext context) {
    final seated = context.select<RealtimeController, bool>((realtime) => realtime.trio != null);
    final system = context.select<SystemsController, BiddingSystemSummary?>((controller) => controller.chosen);

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      spacing: _gap,
      children: [
        Flexible(
          child: SizedBox(
            width: _width,
            child: AppButton(
              label: seated ? 'Wróć' : 'Graj',
              icon: AppIcon.play,
              size: ButtonSize.large,
              variant: ButtonVariant.primary,
              onPressed: () => goTo(TrioPage(systemId: context.read<SystemsController>().chosen?.id), TrioPage.routeName),
            ),
          ),
        ),
        Flexible(
          child: SizedBox(
            width: _width,
            child: AppButton(
              label: 'Podgląd',
              icon: AppIcon.branch,
              size: ButtonSize.large,
              onPressed: system == null ? null : () => goTo(PreviewPage(systemId: system.id), PreviewPage.routeName),
            ),
          ),
        ),
      ],
    );
  }
}

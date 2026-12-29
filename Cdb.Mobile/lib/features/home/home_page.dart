import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/session.dart';
import '../../shell/glass_shell.dart';
import '../../shell/navigation.dart';
import '../../ui/controls.dart';
import '../../ui/icons.dart';
import '../../ui/tiles.dart';
import '../account/account_page.dart';
import '../bidding/manage_systems_page.dart';
import '../saved_deals/shared_deals_page.dart';
import '../simulation/simulation_page.dart';
import 'analysis_view.dart';
import 'play_view.dart';
import 'settings_panel.dart';
import 'social_view.dart';
import 'systems_controller.dart';
import 'systems_view.dart';
import 'training_view.dart';

/// Pięć widoków aplikacji w shellu; zaczyna się od środkowego, grania.
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with RouteAware {
  late final _systems = SystemsController(context.read<AuthController>());

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (ModalRoute.of(context) case final PageRoute<dynamic> route) {
      pageObserver.subscribe(this, route);
    }
  }

  /// Wraca się tu z edytora, a on mógł zmienić wszystko, co widać na karcie i liście.
  @override
  void didPopNext() => _systems.refresh();

  @override
  void dispose() {
    pageObserver.unsubscribe(this);
    _systems.dispose();
    super.dispose();
  }

  Future<void> _openProfile() => showPanelSheet<void>(
    context,
    title: context.read<AuthController>().user?.name ?? 'Gość',
    builder: (sheetContext) {
      Widget row(AppIcon icon, String label, VoidCallback action, {bool leave = false}) => MenuRow(
        icon: icon,
        label: label,
        leave: leave,
        onTap: () {
          Navigator.of(sheetContext).pop();
          action();
        },
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          row(AppIcon.user, 'Konto', () => goTo(const AccountPage(), AccountPage.routeName)),
          row(AppIcon.share, 'Udostępnione mi rozdania', () => goTo(const SharedDealsPage(), SharedDealsPage.routeName)),
          row(AppIcon.bot, 'Symulacja', () => goTo(const SimulationPage(), SimulationPage.routeName)),
          row(AppIcon.logOut, 'Wyloguj', context.read<AuthController>().logout, leave: true),
        ],
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthController>().user;

    return ChangeNotifierProvider.value(
      value: _systems,
      child: GlassShell(
        initial: 2,
        leading: ProfileChip(name: user?.name ?? 'Gość', onTap: _openProfile),
        trailing: AppButton(
          label: 'Ustawienia',
          icon: AppIcon.gear,
          iconOnly: true,
          variant: ButtonVariant.glass,
          onPressed: () => showPanelSheet<void>(context, title: 'USTAWIENIA', dimBackground: false, builder: (_) => const SettingsPanel()),
        ),
        views: [
          const ShellView(icon: AppIcon.search, label: 'Analiza', body: AnalysisView()),
          ShellView(
            icon: AppIcon.layers,
            label: 'Systemy',
            body: const SystemsView(),
            action: AppButton(
              label: 'Zarządzaj',
              icon: AppIcon.settings,
              variant: ButtonVariant.glass,
              onPressed: () => goTo(const ManageSystemsPage(), ManageSystemsPage.routeName),
            ),
          ),
          const ShellView(icon: AppIcon.cards, label: 'Granie', body: PlayView()),
          const ShellView(icon: AppIcon.target, label: 'Trening', body: TrainingView()),
          ShellView(
            icon: AppIcon.users,
            label: 'Social',
            body: const SocialView(),
            action: AppButton(label: 'Dodaj', icon: AppIcon.userPlus, variant: ButtonVariant.glass, onPressed: () => addFriend(context)),
          ),
        ],
      ),
    );
  }
}

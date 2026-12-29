import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api.dart';
import '../../core/models.dart';
import '../../shell/navigation.dart';
import '../../ui/controls.dart';
import '../../ui/icons.dart';
import '../../ui/motion.dart';
import '../../ui/theme.dart';
import '../../ui/tiles.dart';
import '../bidding/bidding_page.dart';
import '../bidding/model.dart';
import '../bidding/rules.dart';
import 'systems_controller.dart';

/// Wszystkie systemy na jednej liście, a na jej końcu miejsce na następny.
class SystemsView extends StatelessWidget {
  const SystemsView({super.key});

  static Future<void> _open(BiddingSystemSummary system) => goTo(BiddingPage(systemId: system.id), BiddingPage.routeName);

  static Future<void> _create(BuildContext context) async {
    final api = context.read<Api>();
    var name = '';
    final confirmed = await showAppDialog<bool>(
      context,
      title: 'Nowy system',
      builder: (_) => Field(
        label: 'Nazwa systemu',
        child: TextBox(value: name, placeholder: 'Precision', autofocus: true, onChanged: (value) => name = value.trim()),
      ),
      actions: (dialogContext) => [
        AppButton(label: 'Anuluj', icon: AppIcon.close, onPressed: () => Navigator.of(dialogContext).pop(false)),
        AppButton(label: 'Utwórz', icon: AppIcon.plus, variant: ButtonVariant.primary, onPressed: () => Navigator.of(dialogContext).pop(true)),
      ],
    );
    if (confirmed == true && name.isNotEmpty && context.mounted) {
      await attempt(context, () async => _open(await api.createSystem(name, createEmptySystem(name).toJson())));
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<SystemsController>();
    final systems = controller.systems;
    final padding = MediaQuery.paddingOf(context);

    if (!controller.loaded) {
      return controller.error == null ? const Center(child: Spinner(size: 28)) : RetryNote(text: controller.error!, onRetry: controller.refresh);
    }

    return RefreshIndicator(
      edgeOffset: padding.top,
      onRefresh: controller.refresh,
      child: ListView.separated(
        key: const PageStorageKey('systems'),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: padding + const EdgeInsets.symmetric(horizontal: Space.s4),
        itemCount: systems.length + 1,
        separatorBuilder: (_, _) => const SizedBox(height: Space.s3),
        itemBuilder: (context, index) {
          if (index == systems.length) {
            return Reveal(
              order: 3,
              child: DashedCard(label: 'Nowy', onTap: () => _create(context)),
            );
          }
          final system = systems[index];
          return Reveal(
            order: index.clamp(0, 7),
            child: ListCard(
              leading: const IconMedallion(AppIcon.layers),
              title: system.name,
              subtitle: inflect(system.bidCount, 'odzywka', 'odzywki', 'odzywek'),
              trailing: AppIconView(AppIcon.chevron, color: AppColors.textSoft),
              onTap: () => _open(system),
            ),
          );
        },
      ),
    );
  }
}

/// Serwer nie odpowiedział - powód i ponowienie.
class RetryNote extends StatelessWidget {
  const RetryNote({super.key, required this.text, required this.onRetry});

  final String text;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => EmptyState(
    icon: AppIcon.server,
    text: text,
    action: AppButton(label: 'Spróbuj ponownie', icon: AppIcon.repeat, variant: ButtonVariant.glass, onPressed: onRetry),
  );
}

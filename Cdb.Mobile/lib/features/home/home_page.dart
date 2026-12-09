import 'package:material_ui/material_ui.dart';

import '../../shell/app_shell.dart';
import '../../shell/navigation.dart';
import '../../shell/tools.dart';
import '../../ui/controls.dart';
import '../../ui/icons.dart';
import '../../ui/theme.dart';

/// Start: każde narzędzie jako kafelek, nazwane i narysowane tak samo jak w szufladzie.
class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'Czwarty do brydża',
      body: ListView(
        padding: const EdgeInsets.all(Space.s4),
        children: [
          Row(
            children: [
              Image.asset('assets/images/card_icon.png', width: 44, height: 44),
              const SizedBox(width: Space.s3),
              const Expanded(
                child: Text(
                  'Narzędzia brydżowe: systemy licytacyjne, analiza i gra z silnikiem.',
                  style: TextStyle(fontSize: AppText.base, color: AppColors.textMuted),
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.s4),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 900 ? 3 : (constraints.maxWidth >= 560 ? 2 : 1);
              final width = (constraints.maxWidth - Space.s3 * (columns - 1)) / columns;
              return Wrap(
                spacing: Space.s3,
                runSpacing: Space.s3,
                children: [
                  for (final tool in tools)
                    SizedBox(
                      width: width,
                      child: _ToolCard(tool: tool),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _ToolCard extends StatelessWidget {
  const _ToolCard({required this.tool});

  final ToolDescriptor tool;

  @override
  Widget build(BuildContext context) => Semantics(
    button: tool.enabled,
    enabled: tool.enabled,
    child: Opacity(
      opacity: tool.enabled ? 1 : 0.5,
      child: AppCard(
        onTap: tool.enabled ? () => goTo(tool.build!(), tool.id) : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                AppIconView(tool.icon, size: 22, color: AppColors.accent),
                const SizedBox(width: Space.s3),
                Expanded(
                  child: Text(
                    tool.navLabel,
                    style: const TextStyle(fontSize: AppText.lg, fontWeight: FontWeight.w700),
                  ),
                ),
                if (tool.enabled) const AppIconView(AppIcon.chevron, size: 18, color: AppColors.textMuted),
              ],
            ),
            const SizedBox(height: Space.s2),
            Text(
              tool.description,
              style: const TextStyle(fontSize: AppText.sm, color: AppColors.textMuted, height: 1.45),
            ),
          ],
        ),
      ),
    ),
  );
}

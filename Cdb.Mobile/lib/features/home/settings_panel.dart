import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../ui/controls.dart';
import '../../ui/settings.dart';

/// Ustawienia spod trybika. Zmieniają się od razu, a panel zostaje otwarty, żeby można było porównywać.
class SettingsPanel extends StatelessWidget {
  const SettingsPanel({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<AppSettings>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelSection(
          first: true,
          title: 'Motyw',
          children: [
            for (final (light, label) in const [(false, 'Ciemny'), (true, 'Jasny')])
              CheckRow(radio: true, value: settings.light == light, label: label, onChanged: (_) => settings.light = light),
          ],
        ),
        PanelSection(
          title: 'Czcionka',
          children: [
            for (final font in AppFont.values) CheckRow(radio: true, value: settings.font == font, label: font.family, onChanged: (_) => settings.font = font),
          ],
        ),
      ],
    );
  }
}

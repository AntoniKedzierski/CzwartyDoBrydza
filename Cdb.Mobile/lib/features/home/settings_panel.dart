import 'package:material_ui/material_ui.dart';

import '../../ui/controls.dart';
import '../../ui/palette.dart';
import '../../ui/tiles.dart';

/// Ustawienia spod trybika. Na razie sama paleta: zmienia się od razu, a panel zostaje otwarty, żeby można było porównywać.
class SettingsPanel extends StatelessWidget {
  const SettingsPanel({super.key});

  @override
  Widget build(BuildContext context) => PanelSection(
    first: true,
    title: 'Paleta',
    children: [
      for (final palette in palettes)
        CheckRow(
          radio: true,
          value: palette == activePalette.value,
          label: palette.name,
          onChanged: (_) => activePalette.value = palette,
          trailing: Swatches(palette.swatches),
        ),
    ],
  );
}

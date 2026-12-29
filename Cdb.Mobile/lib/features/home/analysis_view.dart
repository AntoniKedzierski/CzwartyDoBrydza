import 'package:material_ui/material_ui.dart';

import '../../shell/navigation.dart';
import '../../ui/icons.dart';
import '../../ui/motion.dart';
import '../../ui/theme.dart';
import '../../ui/tiles.dart';
import '../saved_deals/saved_deals_page.dart';

/// Skąd wziąć rozdanie do analizy: cztery kafle w siatce 2 × 2.
class AnalysisView extends StatelessWidget {
  const AnalysisView({super.key});

  static final _rows = [
    [
      (icon: AppIcon.camera, title: 'Zdjęcie stołu', tone: TileTone.primary, onTap: null),
      (icon: AppIcon.save, title: 'Zapisane rozdania', tone: TileTone.strong, onTap: () => goTo(const SavedDealsPage(), SavedDealsPage.routeName)),
    ],
    [
      (icon: AppIcon.logIn, title: 'Dołącz', tone: TileTone.soft, onTap: null),
      (icon: AppIcon.pencil, title: 'Wprowadź ręcznie', tone: TileTone.glass, onTap: null),
    ],
  ];

  @override
  Widget build(BuildContext context) => SafeArea(
    minimum: const EdgeInsets.symmetric(horizontal: Space.s4),
    child: FillOrScroll(
      minHeight: 320,
      child: Column(
        spacing: Space.s3,
        children: [
          for (final (row, tiles) in _rows.indexed)
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: Space.s3,
                children: [
                  for (final (column, tile) in tiles.indexed)
                    Expanded(
                      child: Reveal(
                        order: row * 2 + column,
                        child: ActionTile(icon: tile.icon, title: tile.title, tone: tile.tone, onTap: tile.onTap),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    ),
  );
}

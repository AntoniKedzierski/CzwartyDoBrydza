import 'package:material_ui/material_ui.dart';

import '../../shell/navigation.dart';
import '../../ui/icons.dart';
import '../../ui/motion.dart';
import '../../ui/theme.dart';
import '../../ui/tiles.dart';
import '../practice/practice_page.dart';

/// Co ćwiczymy: trzy kafle jeden pod drugim.
class TrainingView extends StatelessWidget {
  const TrainingView({super.key});

  static final _options = [
    (
      icon: AppIcon.speech,
      title: 'Licytacja',
      subtitle: 'Znajdź właściwy kontrakt',
      tone: TileTone.strong,
      onTap: () => goTo(const PracticePage(), PracticePage.routeName),
    ),
    (icon: AppIcon.cards, title: 'Rozgrywka', subtitle: 'Weź tyle lew, ile się da', tone: TileTone.soft, onTap: null),
    (icon: AppIcon.trophy, title: 'Pełna gra', subtitle: 'Od pierwszej odzywki do ostatniej lewy', tone: TileTone.primary, onTap: null),
  ];

  @override
  Widget build(BuildContext context) => SafeArea(
    minimum: const EdgeInsets.symmetric(horizontal: Space.s4),
    child: FillOrScroll(
      minHeight: 420,
      child: Column(
        spacing: Space.s3,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (index, option) in _options.indexed)
            Expanded(
              child: Reveal(
                order: index,
                child: ActionTile(icon: option.icon, title: option.title, subtitle: option.subtitle, tone: option.tone, onTap: option.onTap),
              ),
            ),
        ],
      ),
    ),
  );
}

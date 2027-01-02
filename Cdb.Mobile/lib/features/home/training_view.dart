import 'package:material_ui/material_ui.dart';

import '../../shell/navigation.dart';
import '../../ui/controls.dart';
import '../../ui/icons.dart';
import '../../ui/theme.dart';
import '../../ui/tiles.dart';
import '../practice/practice_page.dart';

/// Co ćwiczymy.
class TrainingView extends StatelessWidget {
  const TrainingView({super.key});

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(Space.s4),
    children: spaced([
      ListCard(
        leading: const AppIconView(AppIcon.speech),
        title: 'Licytacja',
        subtitle: 'Znajdź właściwy kontrakt',
        onTap: () => goTo(const PracticePage(), PracticePage.routeName),
      ),
      const ListCard(leading: AppIconView(AppIcon.cards), title: 'Rozgrywka', subtitle: 'Wkrótce', onTap: null),
      const ListCard(leading: AppIconView(AppIcon.trophy), title: 'Pełna gra', subtitle: 'Wkrótce', onTap: null),
    ], Space.s3),
  );
}

import 'package:material_ui/material_ui.dart';

import '../../shell/navigation.dart';
import '../../ui/controls.dart';
import '../../ui/icons.dart';
import '../../ui/theme.dart';
import '../../ui/tiles.dart';
import '../saved_deals/saved_deals_page.dart';

/// Skąd wziąć rozdanie do analizy.
class AnalysisView extends StatelessWidget {
  const AnalysisView({super.key});

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(Space.s4),
    children: spaced([
      const ListCard(leading: AppIconView(AppIcon.camera), title: 'Zdjęcie stołu', subtitle: 'Wkrótce', onTap: null),
      ListCard(leading: const AppIconView(AppIcon.save), title: 'Zapisane rozdania', onTap: () => goTo(const SavedDealsPage(), SavedDealsPage.routeName)),
      const ListCard(leading: AppIconView(AppIcon.logIn), title: 'Dołącz', subtitle: 'Wkrótce', onTap: null),
      const ListCard(leading: AppIconView(AppIcon.pencil), title: 'Wprowadź ręcznie', subtitle: 'Wkrótce', onTap: null),
    ], Space.s3),
  );
}

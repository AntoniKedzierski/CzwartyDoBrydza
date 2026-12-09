import 'package:material_ui/material_ui.dart';

import '../../shell/app_shell.dart';
import '../../shell/navigation.dart';
import '../analyzer/analyzer_page.dart';
import 'deal_list.dart';

/// Wszystko, co użytkownik zachował: jedna strona, zawężana tym, co zagrano, i jego własnymi słowami kluczowymi.
class SavedDealsPage extends StatelessWidget {
  const SavedDealsPage({super.key});

  static const routeName = '/account/deals';

  @override
  Widget build(BuildContext context) => AppScaffold(
    title: 'Zapisane rozdania',
    body: DealList(
      mode: DealListMode.mine,
      // Stuknięcie w wiersz otwiera rozdanie tam, gdzie się je ogląda - w analizie.
      onOpen: (dealId) => openDetail<void>(context, AnalyzerPage(dealId: dealId, standalone: true), AnalyzerPage.routeName),
    ),
  );
}

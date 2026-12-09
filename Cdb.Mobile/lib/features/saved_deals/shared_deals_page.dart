import 'package:material_ui/material_ui.dart';

import '../../shell/app_shell.dart';
import '../../shell/navigation.dart';
import '../analyzer/analyzer_page.dart';
import 'deal_list.dart';

/// Rozdania, które przekazali inni. Czytane tak samo jak własne, z jednym filtrem więcej i dwiema komendami mniej: to pozwolenie,
/// a nie własność - jedyne, co można z nim zrobić, to przestać je dostawać.
class SharedDealsPage extends StatelessWidget {
  const SharedDealsPage({super.key});

  static const routeName = '/account/deals/shared';

  @override
  Widget build(BuildContext context) => AppScaffold(
    title: 'Udostępnione rozdania',
    body: DealList(
      mode: DealListMode.shared,
      onOpen: (dealId) => openDetail<void>(context, AnalyzerPage(dealId: dealId, standalone: true), AnalyzerPage.routeName),
    ),
  );
}

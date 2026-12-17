import 'package:material_ui/material_ui.dart';

import '../../shell/app_shell.dart';
import 'workspace.dart';

/// Edytor systemu jako własne narzędzie: cały ekran dla drzewa odzywek.
class BiddingPage extends StatelessWidget {
  const BiddingPage({super.key, this.systemId});

  static const routeName = '/tools/bidding-browser';

  /// System do otwarcia od razu - przychodzi z „Otwórz" w zarządzaniu systemami.
  final String? systemId;

  @override
  Widget build(BuildContext context) => AppScaffold(
    title: 'Systemy',
    body: SystemWorkspace(requestedSystemId: systemId),
  );
}

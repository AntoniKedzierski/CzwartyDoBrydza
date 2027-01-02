import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/session.dart';
import '../../shell/navigation.dart';
import '../trio/trio_page.dart';
import 'systems_controller.dart';

/// Sadza przy stole we troje: przy tym, który już stoi, albo przy nowym, z wybranym na karcie systemem bota.
Future<void> inviteToGame(BuildContext context, String friendUserId) {
  final realtime = context.read<RealtimeController>();
  final systemId = context.read<SystemsController>().chosen?.id;
  return attempt(context, () async {
    if (realtime.trio == null) {
      await realtime.createTrio(TrioPage.defaultRounds, systemId);
    }
    await realtime.tellTrio('InviteToTrio', [friendUserId]);
    unawaited(goTo(TrioPage(systemId: systemId), TrioPage.routeName));
  });
}

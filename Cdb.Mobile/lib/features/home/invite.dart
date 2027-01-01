import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/session.dart';
import '../../shell/navigation.dart';
import '../../ui/controls.dart';
import '../../ui/icons.dart';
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

/// Kogo zaprosić do gry - tylko ci, którzy mogą teraz usiąść.
Future<void> chooseWhomToInvite(BuildContext context) => showPanelSheet<void>(
  context,
  title: 'Zaproś do gry',
  builder: (sheetContext) {
    final friends = (sheetContext.watch<RealtimeController>().friends?.friends ?? const []).where((friend) => friend.presence == 'Online').toList();
    if (friends.isEmpty) {
      return const PanelNote('Nikt ze znajomych nie jest teraz dostępny. Nowych dodasz w zakładce Znajomi.');
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final friend in friends)
          MenuRow(
            icon: AppIcon.userPlus,
            label: friend.name,
            onTap: () {
              Navigator.of(sheetContext).pop();
              inviteToGame(context, friend.userId);
            },
          ),
      ],
    );
  },
);

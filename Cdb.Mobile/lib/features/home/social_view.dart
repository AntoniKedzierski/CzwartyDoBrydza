import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api.dart';
import '../../core/models.dart';
import '../../core/session.dart';
import '../../shell/navigation.dart';
import '../../ui/controls.dart';
import '../../ui/icons.dart';
import '../../ui/motion.dart';
import '../../ui/theme.dart';
import '../../ui/tiles.dart';
import '../duo/duo_page.dart';
import 'invite.dart';

const _presenceLabels = {'Online': 'online', 'Busy': 'przy stole', 'Offline': 'offline'};

/// Pyta o nazwę i wysyła zaproszenie do znajomych.
Future<void> addFriend(BuildContext context) async {
  var name = '';
  final confirmed = await showAppDialog<bool>(
    context,
    title: 'Zaproś znajomego',
    builder: (_) => Field(
      label: 'Nazwa użytkownika',
      child: TextBox(value: name, placeholder: 'ania', autofocus: true, onChanged: (value) => name = value.trim()),
    ),
    actions: (dialogContext) => [
      AppButton(label: 'Anuluj', icon: AppIcon.close, onPressed: () => Navigator.of(dialogContext).pop(false)),
      AppButton(label: 'Zaproś', icon: AppIcon.userPlus, variant: ButtonVariant.primary, onPressed: () => Navigator.of(dialogContext).pop(true)),
    ],
  );
  if (confirmed == true && name.isNotEmpty && context.mounted) {
    await _change(context, (api) => api.inviteFriend(name));
  }
}

Future<void> _change(BuildContext context, Future<void> Function(Api api) operation) {
  final realtime = context.read<RealtimeController>();
  return attempt(context, () async {
    await operation(realtime.api);
    await realtime.refreshFriends();
  });
}

/// Znajomi: najpierw ci, którzy czekają na odpowiedź, potem ci, z którymi da się teraz zagrać.
class SocialView extends StatelessWidget {
  const SocialView({super.key});

  Future<void> _openFriend(BuildContext context, FriendSummary friend) => showPanelSheet<void>(
    context,
    title: friend.name,
    builder: (sheetContext) {
      void choose(VoidCallback action) {
        Navigator.of(sheetContext).pop();
        action();
      }

      final online = friend.presence == 'Online';
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          MenuRow(icon: AppIcon.cards, label: 'Zaproś do gry', enabled: online, onTap: () => choose(() => inviteToGame(context, friend.userId))),
          MenuRow(
            icon: AppIcon.speech,
            label: 'Ćwiczcie razem licytację',
            enabled: online,
            onTap: () => choose(() => goTo(DuoPage(partnerId: friend.userId), DuoPage.routeName)),
          ),
          MenuRow(icon: AppIcon.trash, label: 'Usuń ze znajomych', leave: true, onTap: () => choose(() => _remove(context, friend))),
        ],
      );
    },
  );

  Future<void> _remove(BuildContext context, FriendSummary friend) async {
    final sure = await confirm(
      context,
      title: 'Usunąć ze znajomych?',
      question: '${friend.name} zniknie z twojej listy, a ty z listy tej osoby.',
      confirmLabel: 'Usuń',
      confirmIcon: AppIcon.trash,
      danger: true,
    );
    if (sure && context.mounted) {
      await _change(context, (api) => api.removeFriend(friend.friendshipId));
    }
  }

  @override
  Widget build(BuildContext context) {
    final realtime = context.watch<RealtimeController>();
    final view = realtime.friends;
    if (view == null) {
      return realtime.connection == ConnectionStatus.disconnected
          ? const EmptyState(icon: AppIcon.server, text: 'Brak połączenia z serwerem. Aplikacja próbuje je odzyskać.')
          : const Center(child: Spinner(size: 28));
    }

    final online = view.friends.where((friend) => friend.presence != 'Offline').toList();
    final offline = view.friends.where((friend) => friend.presence == 'Offline').toList();
    if (view.friends.isEmpty && view.incoming.isEmpty && view.outgoing.isEmpty) {
      return const EmptyState(icon: AppIcon.users, text: 'Nikogo tu jeszcze nie ma. Zaproś kogoś po nazwie użytkownika.');
    }

    Widget decline(FriendSummary friend, String label) => AppButton(
      label: label,
      icon: AppIcon.close,
      iconOnly: true,
      variant: ButtonVariant.glass,
      onPressed: () => _change(context, (api) => api.removeFriend(friend.friendshipId)),
    );
    Widget friendCard(FriendSummary friend) => ListCard(
      leading: Avatar(
        name: friend.name,
        status: switch (friend.presence) {
          'Online' => AppColors.accentBright,
          'Busy' => AppColors.amberFlame,
          _ => null,
        },
        dimmed: friend.presence == 'Offline',
      ),
      title: friend.name,
      subtitle: _presenceLabels[friend.presence],
      onTap: () => _openFriend(context, friend),
    );

    final groups = <(String, List<Widget>)>[
      (
        'Zaproszenia',
        [
          for (final friend in view.incoming)
            ListCard(
              leading: Avatar(name: friend.name),
              title: friend.name,
              subtitle: 'zaprasza cię',
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: Space.s2,
                children: [
                  decline(friend, 'Odrzuć'),
                  AppButton(
                    label: 'Przyjmij',
                    icon: AppIcon.check,
                    iconOnly: true,
                    variant: ButtonVariant.glass,
                    onPressed: () => _change(context, (api) => api.acceptFriend(friend.friendshipId)),
                  ),
                ],
              ),
              onTap: null,
            ),
        ],
      ),
      ('Online', [for (final friend in online) friendCard(friend)]),
      ('Offline', [for (final friend in offline) friendCard(friend)]),
      (
        'Wysłane',
        [
          for (final friend in view.outgoing)
            ListCard(
              leading: Avatar(name: friend.name, dimmed: true),
              title: friend.name,
              subtitle: 'czeka na odpowiedź',
              trailing: decline(friend, 'Cofnij zaproszenie'),
              onTap: null,
            ),
        ],
      ),
    ].where((group) => group.$2.isNotEmpty);

    var order = 0;
    return ListView(
      key: const PageStorageKey('social'),
      padding: MediaQuery.paddingOf(context) + const EdgeInsets.symmetric(horizontal: Space.s4),
      children: [
        for (final (index, (title, cards)) in groups.indexed) ...[
          if (index > 0) const SizedBox(height: Space.s5),
          Reveal(
            order: order++,
            child: Row(
              children: [
                SectionTitle(title),
                const SizedBox(width: Space.s2),
                CountBadge(cards.length),
              ],
            ),
          ),
          for (final card in cards)
            Padding(
              padding: const EdgeInsets.only(top: Space.s3),
              child: Reveal(order: order++, child: card),
            ),
        ],
      ],
    );
  }
}

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/api.dart';
import '../core/api_client.dart';
import '../core/models.dart';
import '../core/session.dart';
import '../features/account/account_page.dart';
import '../features/bidding/manage_systems_page.dart';
import '../features/duo/duo_page.dart';
import '../features/saved_deals/saved_deals_page.dart';
import '../features/saved_deals/shared_deals_page.dart';
import '../ui/controls.dart';
import '../ui/icons.dart';
import '../ui/theme.dart';
import 'navigation.dart';
import 'tools.dart';

/// Rama każdego widoku po zalogowaniu: nagłówek z nazwą miejsca, szuflada z nawigacją i treść.
///
/// Widok z nawigacji ma w nagłówku menu; szczegół otwarty z listy ma strzałkę wstecz.
class AppScaffold extends StatelessWidget {
  const AppScaffold({super.key, required this.title, required this.body, this.topLevel = true, this.actions = const []});

  final String title;
  final Widget body;
  final bool topLevel;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final incoming = context.select<RealtimeController, int>((realtime) => realtime.friends?.incoming.length ?? 0);

    return Scaffold(
      drawer: topLevel ? const AppDrawer() : null,
      appBar: AppBar(
        toolbarHeight: 56,
        leading: topLevel
            ? Builder(
                builder: (barContext) => IconButton(
                  tooltip: incoming == 0 ? 'Menu' : 'Menu - zaproszenia do znajomych: $incoming',
                  onPressed: () => Scaffold.of(barContext).openDrawer(),
                  icon: Badge(
                    isLabelVisible: incoming > 0,
                    backgroundColor: AppColors.amberFlame,
                    smallSize: 9,
                    child: const AppIconView(AppIcon.menu, size: 22),
                  ),
                ),
              )
            : IconButton(tooltip: 'Wstecz', onPressed: () => Navigator.of(context).maybePop(), icon: const AppIconView(AppIcon.back, size: 22)),
        title: Text(
          title,
          style: const TextStyle(fontSize: AppText.lg, fontWeight: FontWeight.w700),
        ),
        actions: actions,
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, thickness: 1, color: AppColors.borderSubtle),
        ),
      ),
      body: SafeArea(top: false, child: body),
    );
  }
}

/// Wszystko, co w przeglądarce stało w górnym pasku: narzędzia, znajomi, konto.
class AppDrawer extends StatelessWidget {
  const AppDrawer({super.key});

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthController>().user;
    final current = ModalRoute.of(context)?.settings.name;

    void go(Widget page, String name) {
      Navigator.of(context).pop();
      if (name != current) {
        goTo(page, name);
      }
    }

    final rows = <Widget>[];
    String? group;
    for (final tool in tools.where((tool) => tool.enabled)) {
      // Grupa na wąskim pasku była jedną zakładką; tutaj jest miejsce, więc z grupy zostaje tylko kreska nad nią.
      if (tool.group != group) {
        if (tool.group != null || group != null) {
          rows.add(const _Rule());
        }
        group = tool.group;
      }
      rows.add(MenuRow(icon: tool.icon, label: tool.navLabel, size: ButtonSize.large, current: current == tool.id, onTap: () => go(tool.build!(), tool.id)));
    }

    return Drawer(
      width: 320,
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(Space.s3),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.s3, Space.s2, Space.s3, Space.s3),
              child: Row(
                children: [
                  const AppIconView(AppIcon.user, size: 20, color: AppColors.textMuted),
                  const SizedBox(width: Space.s3),
                  Expanded(
                    child: Text(
                      user?.name ?? 'Czwarty do brydża',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: AppText.base, fontWeight: FontWeight.w700),
                    ),
                  ),
                  if (user?.isAdmin == true)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        border: Border.all(color: AppColors.borderStrong),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: const Text(
                        'Admin',
                        style: TextStyle(fontSize: AppText.xs, color: AppColors.textMuted),
                      ),
                    ),
                ],
              ),
            ),
            MenuRow(
              icon: AppIcon.home,
              label: 'Start',
              size: ButtonSize.large,
              current: current == null || current == '/',
              onTap: () {
                Navigator.of(context).pop();
                goHome();
              },
            ),
            const _Rule(),
            ...rows,
            const _Rule(),
            const FriendsRow(),
            const _Rule(),
            MenuRow(
              icon: AppIcon.user,
              label: 'Konto',
              size: ButtonSize.large,
              current: current == AccountPage.routeName,
              onTap: () => go(const AccountPage(), AccountPage.routeName),
            ),
            MenuRow(
              icon: AppIcon.layers,
              label: 'Zarządzaj systemami',
              size: ButtonSize.large,
              current: current == ManageSystemsPage.routeName,
              onTap: () => go(const ManageSystemsPage(), ManageSystemsPage.routeName),
            ),
            MenuRow(
              icon: AppIcon.save,
              label: 'Zapisane rozdania',
              size: ButtonSize.large,
              current: current == SavedDealsPage.routeName,
              onTap: () => go(const SavedDealsPage(), SavedDealsPage.routeName),
            ),
            MenuRow(
              icon: AppIcon.share,
              label: 'Udostępnione rozdania',
              size: ButtonSize.large,
              current: current == SharedDealsPage.routeName,
              onTap: () => go(const SharedDealsPage(), SharedDealsPage.routeName),
            ),
            const _Rule(),
            // Wyjście oddzielone od zwykłych pozycji. Nic się nie traci przez wylogowanie, więc nie ma o co pytać.
            MenuRow(
              icon: AppIcon.logOut,
              label: 'Wyloguj',
              size: ButtonSize.large,
              leave: true,
              onTap: () async {
                final auth = context.read<AuthController>();
                Navigator.of(context).pop();
                if (await mayLeave()) {
                  setLeaveGuard(null);
                  await auth.logout();
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _Rule extends StatelessWidget {
  const _Rule();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(vertical: Space.s2),
    child: Divider(height: 1, color: AppColors.borderSubtle),
  );
}

/// Znajomi w szufladzie: wiersz z licznikami, który otwiera arkusz znajomych.
class FriendsRow extends StatelessWidget {
  const FriendsRow({super.key});

  @override
  Widget build(BuildContext context) {
    final realtime = context.watch<RealtimeController>();
    final online = realtime.friends?.friends.where((friend) => friend.presence != 'Offline').length ?? 0;
    final incoming = realtime.friends?.incoming.length ?? 0;

    return MenuRow(
      icon: AppIcon.users,
      label: 'Znajomi',
      size: ButtonSize.large,
      onTap: () => showPanelSheet<void>(context, title: 'ZNAJOMI', builder: (_) => const FriendsPanel()),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (online > 0) CountBadge(online),
          if (incoming > 0) ...[const SizedBox(width: 6), CountBadge(incoming, pending: true)],
        ],
      ),
    );
  }
}

const _presenceLabels = {'Online': 'dostępny', 'Busy': 'przy stole', 'Offline': 'niedostępny'};

/// Kto jest w pobliżu, kto czeka pod drzwiami i pole, żeby zaprosić kogoś nowego. Dostępność przychodzi po hubie.
class FriendsPanel extends StatefulWidget {
  const FriendsPanel({super.key});

  @override
  State<FriendsPanel> createState() => _FriendsPanelState();
}

class _FriendsPanelState extends State<FriendsPanel> {
  String _name = '';
  bool _busy = false;
  String? _error;

  Future<void> _run(Future<void> Function() operation) => guarded(
    operation,
    setBusy: (busy) => mounted ? setState(() => _busy = busy) : null,
    setError: (error) => mounted ? setState(() => _error = error) : null,
    describe: describeError,
  );

  @override
  Widget build(BuildContext context) {
    final realtime = context.watch<RealtimeController>();
    final api = context.read<Api>();
    final view = realtime.friends;

    Future<void> invite() async {
      if (_name.trim().isEmpty) {
        return;
      }
      await _run(() async {
        await api.inviteFriend(_name.trim());
        setState(() => _name = '');
        await realtime.refreshFriends();
      });
    }

    Future<void> drop(String friendshipId) => _run(() async {
      await api.removeFriend(friendshipId);
      await realtime.refreshFriends();
    });

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (realtime.connection != ConnectionStatus.connected)
          const Padding(
            padding: EdgeInsets.only(bottom: Space.s3),
            child: PanelNote('Brak połączenia z serwerem — dostępność może być nieaktualna.'),
          ),
        PanelSection(
          first: true,
          children: [
            Field(
              label: 'Zaproś znajomego',
              child: Row(
                children: [
                  Expanded(
                    child: TextBox(value: _name, placeholder: 'nazwa', onChanged: (value) => setState(() => _name = value), onSubmit: invite),
                  ),
                  const SizedBox(width: Space.s2),
                  AppButton(label: 'Zaproś', icon: AppIcon.plus, onPressed: _busy || _name.trim().isEmpty ? null : invite),
                ],
              ),
            ),
            if (_error != null) PanelNote(_error!, error: true),
          ],
        ),
        if ((view?.incoming ?? const []).isNotEmpty)
          PanelSection(
            title: 'Zaproszenia',
            children: [
              for (final friend in view!.incoming)
                _FriendRow(
                  friend: friend,
                  actions: [
                    AppButton(
                      label: 'Przyjmij',
                      icon: AppIcon.check,
                      onPressed: _busy
                          ? null
                          : () => _run(() async {
                              await api.acceptFriend(friend.friendshipId);
                              await realtime.refreshFriends();
                            }),
                    ),
                    AppButton(label: 'Odrzuć', icon: AppIcon.close, onPressed: _busy ? null : () => drop(friend.friendshipId)),
                  ],
                ),
            ],
          ),
        if ((view?.outgoing ?? const []).isNotEmpty)
          PanelSection(
            title: 'Wysłane',
            children: [
              for (final friend in view!.outgoing)
                _FriendRow(
                  friend: friend,
                  actions: [AppButton(label: 'Anuluj', icon: AppIcon.close, onPressed: _busy ? null : () => drop(friend.friendshipId))],
                ),
            ],
          ),
        PanelSection(
          title: 'Znajomi',
          children: [
            if ((view?.friends ?? const []).isEmpty)
              const PanelNote('Nikogo tu jeszcze nie ma. Zaproś kogoś po nazwie użytkownika.')
            else
              for (final friend in view!.friends)
                _FriendRow(
                  friend: friend,
                  showPresence: true,
                  actions: [
                    AppButton(label: 'Usuń', icon: AppIcon.trash, variant: ButtonVariant.danger, onPressed: _busy ? null : () => drop(friend.friendshipId)),
                  ],
                ),
          ],
        ),
      ],
    );
  }
}

class _FriendRow extends StatelessWidget {
  const _FriendRow({required this.friend, required this.actions, this.showPresence = false});

  final FriendSummary friend;
  final List<Widget> actions;
  final bool showPresence;

  @override
  Widget build(BuildContext context) {
    final color = switch (friend.presence) {
      'Online' => AppColors.clubs,
      'Busy' => AppColors.amberFlame,
      _ => AppColors.borderStrong,
    };

    return Row(
      children: [
        Semantics(
          label: _presenceLabels[friend.presence],
          child: Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
        ),
        const SizedBox(width: Space.s3),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                friend.name,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              if (showPresence) Text(_presenceLabels[friend.presence] ?? '', style: const TextStyle(color: AppColors.textMuted)),
            ],
          ),
        ),
        Wrap(spacing: Space.s2, children: actions),
      ],
    );
  }
}

/// To, co dociera do zalogowanego niezależnie od tego, gdzie akurat jest: zaproszenia do stołu i uwagi bez własnego widoku.
/// Stoi nad nawigatorem, więc widać je na każdym ekranie, a stół, przy którym konto usiadło, otwiera się sam.
class RealtimeLayer extends StatefulWidget {
  const RealtimeLayer({super.key, required this.child});

  final Widget child;

  @override
  State<RealtimeLayer> createState() => _RealtimeLayerState();
}

class _RealtimeLayerState extends State<RealtimeLayer> {
  String? _error;
  bool _wasSeated = false;
  String? _dismissedNotice;

  @override
  Widget build(BuildContext context) {
    final realtime = context.watch<RealtimeController>();
    final seated = realtime.table != null;

    // Siadanie dzieje się na serwerze, więc aplikacja idzie za stołem: kto przyjął zaproszenie, trafia do niego, a gospodarz -
    // w chwili, gdy ktoś mu odpowie.
    if (seated && !_wasSeated) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (currentRouteName() != DuoPage.routeName) {
          goTo(const DuoPage(), DuoPage.routeName);
        }
      });
    }
    _wasSeated = seated;

    void answer(Future<void> operation) {
      setState(() => _error = null);
      operation.catchError((Object reason) {
        if (mounted) {
          setState(() => _error = describeError(reason));
        }
      });
    }

    final notice = realtime.notice;
    final showNotice = notice != null && notice != _dismissedNotice && currentRouteName() != DuoPage.routeName;

    return Column(
      children: [
        Expanded(child: widget.child),
        if (realtime.invitations.isNotEmpty || _error != null || showNotice)
          Material(
            color: AppColors.surfaceOverlay,
            child: SafeArea(
              top: false,
              child: Container(
                decoration: const BoxDecoration(
                  border: Border(top: BorderSide(color: AppColors.borderStrong)),
                ),
                padding: const EdgeInsets.all(Space.s3),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final invitation in realtime.invitations) _InvitationCard(invitation: invitation, onAnswer: answer),
                    if (_error != null) StatusStrip(text: _error!, error: true, onDismiss: () => setState(() => _error = null)),
                    if (_error == null && showNotice) StatusStrip(text: notice, onDismiss: () => setState(() => _dismissedNotice = notice)),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _InvitationCard extends StatelessWidget {
  const _InvitationCard({required this.invitation, required this.onAnswer});

  final DuoInvitation invitation;
  final void Function(Future<void> operation) onAnswer;

  @override
  Widget build(BuildContext context) {
    final realtime = context.read<RealtimeController>();
    // Obrona ćwiczona jest przeciw otwarciu przeciwników, więc „wszystkie otwarcia" by tu myliło.
    final branch = invitation.defenceLabel != null
        ? ' · obrona: ${invitation.defenceLabel}'
        : (invitation.openingLabel == null ? ' · wszystkie otwarcia' : ' · ${invitation.openingLabel}');
    final convention = invitation.settings.convention == null ? '' : ' · konwencja: ${invitation.settings.convention}';

    return Padding(
      padding: const EdgeInsets.only(bottom: Space.s2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text.rich(
            TextSpan(
              style: const TextStyle(fontSize: AppText.sm),
              children: [
                TextSpan(
                  text: invitation.fromName,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const TextSpan(text: ' zaprasza cię do wspólnego ćwiczenia licytacji.'),
              ],
            ),
          ),
          Text(
            '${invitation.systemName}$branch$convention',
            style: const TextStyle(fontSize: AppText.xs, color: AppColors.textMuted),
          ),
          const SizedBox(height: Space.s2),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              AppButton(label: 'Odrzuć', icon: AppIcon.close, onPressed: () => onAnswer(realtime.declineTableInvitation(invitation.id))),
              const SizedBox(width: Space.s2),
              AppButton(
                label: 'Dołącz',
                icon: AppIcon.check,
                variant: ButtonVariant.primary,
                onPressed: () => onAnswer(realtime.acceptTableInvitation(invitation.id)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

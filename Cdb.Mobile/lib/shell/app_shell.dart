import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/api_client.dart';
import '../core/models.dart';
import '../core/session.dart';
import '../features/duo/duo_page.dart';
import '../features/trio/trio_page.dart';
import '../ui/controls.dart';
import '../ui/icons.dart';
import '../ui/suits.dart';
import '../ui/theme.dart';
import 'navigation.dart';

/// Rama widoku otwartego z shella: przykrywa go w całości, a strzałka wstecz do niego wraca.
class AppScaffold extends StatelessWidget {
  const AppScaffold({super.key, required this.title, required this.body, this.actions = const [], this.leaveLabel = 'Wstecz', this.leaveIcon = AppIcon.back});

  final String title;
  final Widget body;
  final List<Widget> actions;
  final String leaveLabel;
  final AppIcon leaveIcon;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.s3, vertical: Space.s2),
            child: Row(
              spacing: Space.s3,
              children: [
                AppButton(label: leaveLabel, icon: leaveIcon, iconOnly: true, onPressed: () => Navigator.of(context).maybePop()),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: SuitedText(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.heading),
                  ),
                ),
                ...actions,
              ],
            ),
          ),
          const Divider(),
          Expanded(child: body),
        ],
      ),
    ),
  );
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
    final showNotice = notice != null && notice != _dismissedNotice && !const {DuoPage.routeName, TrioPage.routeName}.contains(currentRouteName());

    return Column(
      children: [
        Expanded(child: widget.child),
        if (realtime.invitations.isNotEmpty || realtime.trioInvitations.isNotEmpty || _error != null || showNotice)
          Material(
            color: AppColors.paper(context),
            shape: Border(top: appLine(context)),
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.all(Space.s3),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final invitation in realtime.invitations)
                      _InvitationCard(
                        fromName: invitation.fromName,
                        purpose: 'zaprasza cię do wspólnego ćwiczenia licytacji.',
                        details: _describe(invitation),
                        onAccept: () => answer(realtime.acceptTableInvitation(invitation.id)),
                        onDecline: () => answer(realtime.declineTableInvitation(invitation.id)),
                      ),
                    for (final invitation in realtime.trioInvitations)
                      _InvitationCard(
                        fromName: invitation.fromName,
                        purpose: 'zaprasza cię do gry w trójkę.',
                        details: 'Liczba rozdań: ${invitation.rounds}',
                        onAccept: () =>
                            answer(realtime.answerTrioInvitation(invitation.id, accept: true).then((_) => goTo(const TrioPage(), TrioPage.routeName))),
                        onDecline: () => answer(realtime.answerTrioInvitation(invitation.id, accept: false)),
                      ),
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

  static String _describe(DuoInvitation invitation) {
    // Obrona ćwiczona jest przeciw otwarciu przeciwników, więc „wszystkie otwarcia" by tu myliło.
    final branch = invitation.defenceLabel != null
        ? ' · obrona: ${invitation.defenceLabel}'
        : (invitation.openingLabel == null ? ' · wszystkie otwarcia' : ' · ${invitation.openingLabel}');
    final convention = invitation.settings.convention == null ? '' : ' · konwencja: ${invitation.settings.convention}';
    return '${invitation.systemName}$branch$convention';
  }
}

class _InvitationCard extends StatelessWidget {
  const _InvitationCard({required this.fromName, required this.purpose, required this.details, required this.onAccept, required this.onDecline});

  final String fromName;
  final String purpose;
  final String details;
  final VoidCallback onAccept;
  final VoidCallback onDecline;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: Space.s2),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text.rich(
          TextSpan(
            children: [
              TextSpan(text: fromName, style: AppText.strong),
              TextSpan(text: ' $purpose'),
            ],
          ),
        ),
        SuitedText(details),
        const SizedBox(height: Space.s2),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            AppButton(label: 'Odrzuć', icon: AppIcon.close, onPressed: onDecline),
            const SizedBox(width: Space.s2),
            AppButton(label: 'Dołącz', icon: AppIcon.check, variant: ButtonVariant.primary, onPressed: onAccept),
          ],
        ),
      ],
    ),
  );
}

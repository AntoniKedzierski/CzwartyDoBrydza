import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api.dart';
import '../../core/api_client.dart';
import '../../core/models.dart';
import '../../core/session.dart';
import '../../shell/app_shell.dart';
import '../../shell/navigation.dart';
import '../../ui/bridge.dart';
import '../../ui/controls.dart';
import '../../ui/icons.dart';
import '../../ui/theme.dart';
import '../../ui/toolbar.dart';
import '../bidding/model.dart';
import '../practice/choices.dart';
import '../practice/pickers.dart';
import '../practice/table_widgets.dart';
import '../simulation/deal_result.dart';

/// Dwoje ćwiczy jeden system przeciw dwóm botom. Wszystko o stole żyje na serwerze i przychodzi po hubie, więc ten widok tylko
/// rysuje to, co dostał ostatnio, i odsyła to, co nacisnął jego gracz.
class DuoPage extends StatefulWidget {
  const DuoPage({super.key});

  static const routeName = '/tools/duo-practice';

  @override
  State<DuoPage> createState() => _DuoPageState();
}

class _DuoPageState extends State<DuoPage> {
  List<BiddingSystemSummary> _systems = const [];
  String _systemId = '';
  List<OpeningChoice> _openings = const [];
  List<DefenceChoice> _defences = const [];
  List<ConventionChoice> _conventions = const [];
  String _openingNodeId = '';
  String _defenceNodeId = '';
  String _convention = '';
  String _seed = '';
  String _meanings = 'summary';
  bool _allowHints = true;
  bool _checkBids = false;
  String _partnerId = '';

  /// Podpowiedź razem z kolejką, na którą odpowiadała - przestaje być pokazywana, gdy licytacja pójdzie dalej.
  (int, PracticeHint)? _hint;
  bool _busy = false;
  String? _error;

  /// Do kogo poszło zaproszenie - gospodarz widzi, że czeka, a nie że nic się nie stało.
  String? _awaiting;

  late final RealtimeController _realtime = context.read<RealtimeController>();
  bool _guarded = false;

  @override
  void initState() {
    super.initState();
    _realtime.addListener(_followTable);
    _followTable();
    context.read<Api>().listSystems().then(
      (systems) {
        if (!mounted) {
          return;
        }
        setState(() => _systems = systems);
        if (_systemId.isEmpty && systems.isNotEmpty) {
          _chooseSystem(systems.first.id);
        }
      },
      onError: (Object reason) {
        if (mounted) {
          setState(() => _error = describeError(reason));
        }
      },
    );
  }

  @override
  void dispose() {
    _realtime.removeListener(_followTable);
    clearLeaveGuard(_confirmLeave);
    super.dispose();
  }

  /// Wyjście kończy sesję obojgu, więc przy stole każda droga wyjścia pyta najpierw.
  void _followTable() {
    final seated = _realtime.table != null;
    if (seated && !_guarded) {
      setLeaveGuard(_confirmLeave);
    } else if (!seated && _guarded) {
      clearLeaveGuard(_confirmLeave);
    }
    _guarded = seated;
  }

  Future<bool> _confirmLeave() async {
    if (_realtime.table == null) {
      return true;
    }
    final sure = await confirm(
      context,
      title: 'Opuścić stół?',
      question: 'Wyjście z tego widoku kończy sesję — także dla partnera.',
      cancelLabel: 'Zostań',
      confirmLabel: 'Zakończ i wyjdź',
      confirmIcon: AppIcon.close,
      danger: true,
    );
    if (sure) {
      try {
        await _realtime.endTable();
      } catch (_) {
        // Serwer i tak zamknie sesję, gdy połączenie zniknie.
      }
    }
    return sure;
  }

  void _chooseSystem(String id) {
    setState(() {
      _systemId = id;
      _openingNodeId = '';
      _defenceNodeId = '';
      _convention = '';
    });
    context
        .read<Api>()
        .getSystem(id)
        .then(
          (json) {
            if (mounted && _systemId == id) {
              final tree = normalizeSystem(json);
              setState(() {
                _openings = openingChoices(tree);
                _defences = defenceChoices(tree);
                _conventions = conventionChoices(tree);
              });
            }
          },
          onError: (Object reason) {
            if (mounted) {
              setState(() => _error = describeError(reason));
            }
          },
        );
  }

  Future<void> _run(Future<void> Function() operation) => guarded(
    operation,
    setBusy: (busy) => mounted ? setState(() => _busy = busy) : null,
    setError: (error) => mounted ? setState(() => _error = error) : null,
    describe: describeError,
  );

  Future<void> _invite(List<FriendSummary> available) async {
    if (_systemId.isEmpty || _partnerId.isEmpty) {
      setState(() => _error = 'Wybierz system i znajomego.');
      return;
    }
    final settings = {
      'systemId': _systemId,
      'openingNodeId': _openingNodeId.isEmpty ? null : _openingNodeId,
      'seed': _seed.trim().isEmpty ? null : _seed.trim(),
      'allowHints': _allowHints,
      'immediateMeanings': _meanings == 'immediate',
      'checkBids': _checkBids,
      'convention': _conventions.where((choice) => choice.key == _convention).firstOrNull?.label,
      'defenceNodeId': _defenceNodeId.isEmpty ? null : _defenceNodeId,
    };
    final partner = available.where((friend) => friend.userId == _partnerId).firstOrNull;
    setState(() => _awaiting = null);
    await _run(() async {
      await _realtime.inviteToTable(_partnerId, settings);
      if (mounted) {
        setState(() => _awaiting = partner?.name ?? 'partner');
      }
    });
  }

  Future<void> _leave() async {
    if (await _confirmLeave()) {
      clearLeaveGuard(_confirmLeave);
      _guarded = false;
      await goHome();
    }
  }

  @override
  Widget build(BuildContext context) {
    final realtime = context.watch<RealtimeController>();
    final table = realtime.table;
    final ended = realtime.ended;

    return PopScope(
      canPop: table == null,
      onPopInvokedWithResult: (didPop, _) async {
        if (!didPop && await _confirmLeave() && context.mounted) {
          clearLeaveGuard(_confirmLeave);
          _guarded = false;
          Navigator.of(context).pop();
        }
      },
      child: AppScaffold(
        title: 'Ćwiczenie z partnerem',
        body: ended != null
            ? ListView(
                padding: const EdgeInsets.all(Space.s4),
                children: [
                  SetupCard(
                    title: 'Koniec sesji',
                    children: [
                      Text(ended.message, style: const TextStyle(fontSize: AppText.base, height: 1.45)),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: AppButton(label: 'Wróć do ustawień', icon: AppIcon.back, variant: ButtonVariant.primary, onPressed: realtime.clearEnded),
                      ),
                    ],
                  ),
                ],
              )
            : Column(
                children: [
                  if (table != null)
                    ToolBar(
                      busy: _busy,
                      status: _status(table),
                      error: _error,
                      message: realtime.notice,
                      onDismissMessage: () => setState(() => _error = null),
                      commands: [
                        // Rozdaje tylko gospodarz: stół jest jeden, a dwoje rozdających to dwa różne rozdania.
                        if (table.you.isHost)
                          ToolCommand(
                            label: 'Następne',
                            icon: AppIcon.cards,
                            variant: ButtonVariant.primary,
                            keep: Keep.longer,
                            onPressed: _busy ? null : () => _run(realtime.nextDeal),
                          ),
                        ToolCommand(label: 'Zakończ', icon: AppIcon.close, onPressed: _busy ? null : _leave),
                      ],
                    )
                  else if (_error != null)
                    StatusStrip(text: _error!, error: true, onDismiss: () => setState(() => _error = null)),
                  Expanded(
                    child: ListView(padding: const EdgeInsets.all(Space.s4), children: table == null ? [_setup(realtime)] : _tableView(realtime, table)),
                  ),
                ],
              ),
      ),
    );
  }

  String _status(DuoTableState table) {
    final parts = ['z ${table.partner.name}${table.partner.connected ? '' : ' (rozłączony)'}'];
    if (!table.you.isHost && table.finished) {
      parts.add('czekam na rozdanie…');
    }
    return parts.join(' · ');
  }

  List<Widget> _tableView(RealtimeController realtime, DuoTableState table) {
    final finished = table.finished;
    final result = table.result;
    final warnings = finished ? table.warnings : (table.warnings.isEmpty ? <PracticeWarning>[] : [table.warnings.last]);
    final hint = _hint;
    final searching = _busy && table.you.isHost && finished && (table.settings.convention != null || table.settings.defenceNodeId != null);

    return [
      if (searching) ...[const Waiting('Szukam rozdania'), const SizedBox(height: Space.s3)],
      if (!table.you.isHost && finished) ...[const Waiting('Czekam, aż partner rozda następne rozdanie'), const SizedBox(height: Space.s3)],
      if (warnings.isNotEmpty) ...[BidWarnings(warnings: warnings), const SizedBox(height: Space.s3)],
      if (finished && result != null)
        DealResultCard(key: ValueKey(table.dealNumber), deal: result)
      else
        LiveTable(
          key: ValueKey(table.dealNumber),
          title: 'Rozdanie ${table.dealNumber}',
          meta: [
            'Rozdaje ${table.dealer} · po partii ${vulnerabilityLabel(table.vulnerability)}',
            if (table.defenceLabel != null) 'obrona: ${table.defenceLabel}',
            if (table.settings.convention != null) 'konwencja: ${table.settings.convention}',
          ].join(' · '),
          hand: table.hand,
          legal: table.legal,
          boxDisabled: !table.yourTurn || _busy,
          onBid: (chosen) => _run(() => realtime.bid(chosen.type, chosen.color, chosen.value)),
          bidding: table.bidding,
          dealer: table.dealer,
          explain: table.settings.immediateMeanings,
          awaiting: table.yourTurn ? table.you.position : table.partner.position,
          error: table.error,
          hintAllowed: table.settings.allowHints,
          onHint: table.yourTurn && !_busy
              ? () => _run(() async {
                  final answer = await realtime.requestHint();
                  if (mounted) {
                    setState(() => _hint = (table.bidding.length, answer));
                  }
                })
              : null,
          hint: hint != null && hint.$1 == table.bidding.length ? hint.$2 : null,
          boxFooter: table.yourTurn
              ? null
              : Padding(
                  padding: const EdgeInsets.only(top: Space.s3),
                  child: Waiting('Czekam na ${table.partner.connected ? 'ruch przy stole' : 'powrót partnera'}'),
                ),
        ),
    ];
  }

  Widget _setup(RealtimeController realtime) {
    final friends = realtime.friends;
    final available = (friends?.friends ?? const <FriendSummary>[]).where((friend) => friend.presence == 'Online').toList();
    final connected = realtime.connection == ConnectionStatus.connected;
    final notice = realtime.notice;

    return SetupCard(
      title: 'Ćwiczenie we dwoje',
      children: [
        const Text(
          'Siadacie jako para — ty i znajomy przeciwko dwóm botom. Otwierającego losuje się w każdym rozdaniu, więc obaj ćwiczycie obie strony sekwencji. Ustawienia poniżej obowiązują oboje.',
          style: TextStyle(fontSize: AppText.sm, color: AppColors.textMuted, height: 1.45),
        ),
        Field(
          label: 'System licytacyjny',
          child: SystemPicker(systems: _systems, systemId: _systemId, onChanged: _chooseSystem),
        ),
        Field(
          label: 'Ćwiczone otwarcie',
          hint: 'Karty pod to otwarcie dostaje jedno z was — za każdym rozdaniem losowo.',
          child: OpeningPicker(
            value: _openingNodeId,
            openings: _openings,
            onChanged: (id) => setState(() {
              _openingNodeId = id;
              if (id.isNotEmpty) {
                _defenceNodeId = '';
              }
            }),
          ),
        ),
        Field(
          label: 'Ćwiczona obrona',
          hint: 'Przeciwnicy otwierają, a tą odzywką broni się jedno z was — za każdym rozdaniem losowo. Wybranie obrony zdejmuje ćwiczone otwarcie.',
          child: DefencePicker(
            value: _defenceNodeId,
            defences: _defences,
            onChanged: (id) => setState(() {
              _defenceNodeId = id;
              if (id.isNotEmpty) {
                _openingNodeId = '';
              }
            }),
          ),
        ),
        Field(
          label: 'Ćwiczona konwencja',
          hint: 'Każde rozdanie jest takie, w którym konwencji używa jedno z was — za każdym rozdaniem losowo. Z wybranym otwarciem albo obroną konwencja musi paść po nich. Rzadkie konwencje szuka się dłużej.',
          child: ConventionPicker(value: _convention, conventions: _conventions, onChanged: (key) => setState(() => _convention = key)),
        ),
        Field(
          label: 'Partner',
          hint: 'Widać tu tylko znajomych, którzy są online i nie siedzą już przy innym stole.',
          child: ComboBox<String>(
            title: 'Partner',
            value: _partnerId,
            enabled: available.isNotEmpty,
            placeholder: friends == null ? 'Wczytuję znajomych…' : 'Nikt ze znajomych nie jest teraz dostępny',
            options: [for (final friend in available) ComboOption(value: friend.userId, label: friend.name)],
            onChanged: (id) => setState(() => _partnerId = id),
          ),
        ),
        Field(
          label: 'Znaczenia odzywek',
          child: ComboBox<String>(
            title: 'Znaczenia odzywek',
            value: _meanings,
            options: [for (final entry in meaningLabels.entries) ComboOption(value: entry.key, label: entry.value)],
            onChanged: (value) => setState(() => _meanings = value),
          ),
        ),
        Field(
          label: 'Ziarno',
          hint: 'Nazwane ziarno powtarza te same rozdania — razem z tym, kto w którym otwiera.',
          child: TextBox(value: _seed, placeholder: 'Losowe…', onChanged: (value) => _seed = value),
        ),
        CheckRow(value: _allowHints, label: 'Pozwól pytać, co zalicytowałby silnik', onChanged: (value) => setState(() => _allowHints = value)),
        CheckRow(
          value: _checkBids,
          label: 'Sprawdzaj odzywki',
          onChanged: (value) => setState(() => _checkBids = value),
          trailing: const HelpTip('Każdy dostaje informację tylko o swoich odzywkach, których jego ręka nie potwierdza.'),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: AppButton(
            label: 'Zaproś do stołu',
            icon: AppIcon.users,
            variant: ButtonVariant.primary,
            onPressed: _busy || !connected || _systemId.isEmpty || _partnerId.isEmpty ? null : () => _invite(available),
          ),
        ),
        if (!connected) const PanelNote('Łączę z serwerem…'),
        // Odmowa przychodzi jako uwaga, więc zajmuje miejsce linijki oczekiwania, a nie staje obok niej.
        if (_awaiting != null && notice == null) Waiting('Zaproszenie wysłane do $_awaiting. Czekam na odpowiedź'),
        if (notice != null) PanelNote(notice),
        if (realtime.invitations.isNotEmpty) const PanelNote('Masz zaproszenie — odpowiedz na nie na dole ekranu.'),
      ],
    );
  }
}

/// Że stół czeka na kogoś innego - kręcące się kółko i słowa, żeby czytało się jak coś w toku.
class Waiting extends StatelessWidget {
  const Waiting(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Row(
      children: [
        const Spinner(size: 14),
        const SizedBox(width: Space.s2),
        Expanded(
          child: Text(
            '$text…',
            style: const TextStyle(fontSize: AppText.sm, color: AppColors.textMuted),
          ),
        ),
      ],
    ),
  );
}

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api.dart';
import '../../core/api_client.dart';
import '../../core/models.dart';
import '../../core/session.dart';
import '../../shell/app_shell.dart';
import '../../ui/bridge.dart';
import '../../ui/controls.dart';
import '../../ui/icons.dart';
import '../../ui/suits.dart';
import '../../ui/theme.dart';
import '../../ui/toolbar.dart';
import '../practice/pickers.dart';
import '../practice/table_widgets.dart';
import '../simulation/deal_result.dart';
import '../simulation/logic.dart';
import 'trio_widgets.dart';

/// Troje ludzi z prawdziwymi kartami i bot na czwartym miejscu. Jak przy innych stołach wszystko żyje na serwerze: widok rysuje,
/// co dostał ostatnio, i odsyła, co naciśnięto. Stół przeżywa wyjście z widoku - wraca się do niego przyciskiem „Wróć do gry".
class TrioPage extends StatefulWidget {
  const TrioPage({super.key, this.systemId});

  static const routeName = '/tools/trio';
  static const defaultRounds = 6;

  /// System bota przy nowym stole.
  final String? systemId;

  @override
  State<TrioPage> createState() => _TrioPageState();
}

class _TrioPageState extends State<TrioPage> {
  int _rounds = TrioPage.defaultRounds;
  bool _busy = false;
  String? _error;

  List<BiddingSystemSummary> _systems = const [];
  String _friendId = '';

  /// Karty zaznaczone w tym rozdaniu i to, którego rozdania dotyczą.
  Set<String> _cards = {};
  String? _cardsOf;

  @override
  void initState() {
    super.initState();
    context.read<Api>().listSystems().then(
      (systems) => mounted ? setState(() => _systems = systems) : null,
      onError: (Object reason) => mounted ? setState(() => _error = describeError(reason)) : null,
    );
  }

  Future<void> _run(Future<void> Function() operation) => guarded(
    operation,
    setBusy: (busy) => mounted ? setState(() => _busy = busy) : null,
    setError: (error) => mounted ? setState(() => _error = error) : null,
    describe: describeError,
  );

  Future<void> _tell(String command, [List<Object?> arguments = const []]) => _run(() => context.read<RealtimeController>().tellTrio(command, arguments));

  Future<void> _leave(TrioState trio) async {
    final endsGame = trio.inLobby ? trio.me.isHost && trio.players.length > 1 : !trio.isOver;
    if (endsGame) {
      final sure = await confirm(
        context,
        title: 'Odejść od stołu?',
        question: trio.inLobby ? 'Stół zniknie także pozostałym.' : 'To kończy grę dla wszystkich. Punkty z rozegranych rozdań będzie jeszcze widać.',
        cancelLabel: 'Zostań',
        confirmLabel: 'Odejdź',
        confirmIcon: AppIcon.logOut,
        danger: true,
      );
      if (!sure) {
        return;
      }
    }
    await _tell('LeaveTrio');
  }

  Future<void> _restart() async {
    final sure = await confirm(
      context,
      title: 'Zacząć to rozdanie od nowa?',
      question: 'Wszyscy wracają do wpisywania kart, a licytacja przepada. Wpisane karty zostają do poprawienia.',
      confirmLabel: 'Od nowa',
      confirmIcon: AppIcon.repeat,
      danger: true,
    );
    if (sure) {
      await _tell('RestartTrioDeal');
    }
  }

  @override
  Widget build(BuildContext context) {
    final realtime = context.watch<RealtimeController>();
    final trio = realtime.trio;
    final ended = realtime.trioEnded;

    if (trio == null) {
      return AppScaffold(
        title: 'Gra w trójkę',
        body: ListView(
          padding: const EdgeInsets.all(Space.s4),
          children: spaced([
            if (ended != null) ...[
              SetupCard(
                title: 'Koniec gry',
                children: [
                  Text(ended.message, style: const TextStyle(height: 1.45)),
                  _alignedLeft(AppButton(label: 'Wróć', icon: AppIcon.back, variant: ButtonVariant.primary, onPressed: realtime.clearTrioEnded)),
                ],
              ),
              if (ended.last.history.isNotEmpty) Standings(trio: ended.last),
            ] else
              _setup(realtime),
          ], Space.s3),
        ),
      );
    }

    final (commands, panels) = switch (trio.phase) {
      'Cards' => _cardsStage(trio, trio.deal!),
      'Auction' => _auctionStage(trio, trio.deal!),
      'Play' => _playStage(trio, trio.deal!),
      'Result' => _resultStage(trio, trio.deal!),
      _ => _lobby(realtime, trio),
    };
    final connected = realtime.connection == ConnectionStatus.connected;

    return AppScaffold(
      title: 'Gra w trójkę',
      body: Column(
        children: [
          ToolBar(
            busy: _busy,
            status: !connected ? 'Łączę…' : (trio.deal == null ? null : '${trio.deal!.number} z ${trio.rounds}'),
            error: _error,
            message: realtime.notice,
            onDismissMessage: () => setState(() => _error = null),
            commands: [
              ...commands,
              if (trio.me.isHost && !trio.inLobby && trio.phase != 'Result')
                ToolCommand(label: 'Od nowa', icon: AppIcon.repeat, onPressed: _busy ? null : _restart),
              ToolCommand(label: 'Odejdź', icon: AppIcon.logOut, variant: ButtonVariant.danger, onPressed: _busy ? null : () => _leave(trio)),
            ],
          ),
          Expanded(
            child: ListView(
              // Następny etap i następne rozdanie zaczyna się czytać od góry.
              key: ValueKey('${trio.phase}/${trio.deal?.number}'),
              padding: const EdgeInsets.all(Space.s4),
              children: spaced(panels, Space.s3),
            ),
          ),
        ],
      ),
    );
  }

  static Widget _alignedLeft(Widget child) => Align(alignment: Alignment.centerLeft, child: child);

  Widget _roundsField(int value, ValueChanged<int> onChanged) => Field(
    label: 'Liczba rozdań',
    hint: 'Po trzech rozdaniach każdy raz grał z botem, więc liczba jest wielokrotnością trzech.',
    child: ComboBox<int>(
      title: 'Liczba rozdań',
      value: value,
      enabled: !_busy,
      options: [for (var rounds = 3; rounds <= 30; rounds += 3) ComboOption(value: rounds, label: '$rounds')],
      onChanged: onChanged,
    ),
  );

  Widget _setup(RealtimeController realtime) {
    final connected = realtime.connection == ConnectionStatus.connected;
    return SetupCard(
      title: 'Nowy stół',
      children: [
        const PanelNote(
          'Gracie prawdziwymi kartami, każdy ze swoim telefonem. Czwartym jest bot: licytuje, a do rozgrywki zawsze zostaje dziadkiem. '
          'Pary zmieniają się po każdym rozdaniu i każdy zbiera punkty na własne konto.',
        ),
        _roundsField(_rounds, (rounds) => setState(() => _rounds = rounds)),
        _alignedLeft(
          AppButton(
            label: 'Załóż stół',
            icon: AppIcon.cards,
            variant: ButtonVariant.primary,
            onPressed: _busy || !connected ? null : () => _run(() => realtime.createTrio(_rounds, widget.systemId)),
          ),
        ),
        if (!connected) const Waiting('Łączę z serwerem'),
        if (_error != null) PanelNote(_error!, error: true),
      ],
    );
  }

  (List<ToolCommand>, List<Widget>) _lobby(RealtimeController realtime, TrioState trio) {
    final me = trio.me;
    final free = 3 - trio.players.length;
    final available = (realtime.friends?.friends ?? const <FriendSummary>[])
        .where((friend) => friend.presence == 'Online' && !trio.invited.any((invitation) => invitation.toUserId == friend.userId))
        .toList();
    final chosen = available.any((friend) => friend.userId == _friendId) ? _friendId : '';

    String state(TrioPlayer player) {
      if (!player.connected) {
        return 'brak połączenia';
      }
      return player.systemName == null ? 'wybiera system' : '${player.systemName} · ${player.ready ? 'można zaczynać' : 'jeszcze chwila'}';
    }

    Widget person(String name, String note, [Widget? action]) => Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (name.isNotEmpty) Text(name, style: const TextStyle(fontWeight: FontWeight.w600)),
              Text(
                note,
                style: TextStyle(fontSize: AppText.sm, color: AppColors.textMuted),
              ),
            ],
          ),
        ),
        ?action,
      ],
    );

    return (
      [
        if (me.ready)
          ToolCommand(label: 'Jeszcze nie', icon: AppIcon.pencil, onPressed: _busy ? null : () => _tell('SetTrioReady', [false]))
        else
          ToolCommand(
            label: 'Zaczynamy',
            icon: AppIcon.check,
            variant: ButtonVariant.primary,
            keep: Keep.longer,
            onPressed: _busy || me.systemId == null ? null : () => _tell('SetTrioReady', [true]),
          ),
      ],
      [
        TablePanel(
          title: 'Gracze',
          children: [
            for (final player in trio.players) person(player.name, state(player)),
            for (final invitation in trio.invited)
              person(
                invitation.toName,
                'zaproszenie wysłane',
                me.isHost
                    ? AppButton(
                        label: 'Cofnij',
                        icon: AppIcon.close,
                        onPressed: _busy ? null : () => _run(() => realtime.answerTrioInvitation(invitation.id, accept: false)),
                      )
                    : null,
              ),
            if (free > trio.invited.length) person('', 'Wolne miejsca: ${free - trio.invited.length}'),
            if (me.isHost && free > 0) ...[
              Field(
                label: 'Znajomy',
                hint: 'Widać tu tylko znajomych, którzy są online i nie siedzą przy innym stole.',
                child: ComboBox<String>(
                  title: 'Znajomy',
                  value: chosen,
                  enabled: available.isNotEmpty,
                  placeholder: available.isEmpty ? 'Nikt nie jest teraz dostępny' : 'Wybierz',
                  options: [for (final friend in available) ComboOption(value: friend.userId, label: friend.name)],
                  onChanged: (id) => setState(() => _friendId = id),
                ),
              ),
              _alignedLeft(
                AppButton(label: 'Zaproś', icon: AppIcon.userPlus, onPressed: _busy || chosen.isEmpty ? null : () => _tell('InviteToTrio', [chosen])),
              ),
            ],
          ],
        ),
        TablePanel(
          title: 'Ustawienia',
          children: [
            Field(
              label: 'System twojego bota',
              hint: 'Tym systemem bot licytuje w rozdaniach, w których gra z tobą w parze. Pozostali widzą, co znaczą jego odzywki.',
              child: SystemPicker(
                systems: _systems,
                systemId: me.systemId ?? '',
                enabled: !_busy,
                placeholder: 'Wybierz',
                onChanged: (id) => _tell('ChooseTrioSystem', [id]),
              ),
            ),
            if (me.isHost) _roundsField(trio.rounds, (rounds) => _tell('SetTrioRounds', [rounds])) else PanelNote('Liczba rozdań: ${trio.rounds}'),
          ],
        ),
      ],
    );
  }

  (List<ToolCommand>, List<Widget>) _cardsStage(TrioState trio, TrioDeal deal) {
    final standings = [if (trio.history.isNotEmpty) Standings(trio: trio)];
    final hand = deal.hand;

    if (trio.me.ready) {
      final missing = trio.players.where((player) => !player.ready).map((player) => player.name).join(', ');
      _cardsOf = null;
      return (
        [ToolCommand(label: 'Popraw karty', icon: AppIcon.pencil, onPressed: _busy ? null : () => _tell('ReopenTrioCards'))],
        [
          TablePanel(
            children: [
              TrioDealHead(trio: trio, deal: deal),
              if (hand != null) HandView(hand: hand, large: true),
              Waiting('Karty wpisują jeszcze: $missing'),
            ],
          ),
          ...standings,
        ],
      );
    }

    // Zaznaczanie zaczyna się od kart, które serwer już zna - po poprawianiu albo rozdaniu od nowa.
    final entry = '${trio.sessionId}/${deal.number}';
    if (_cardsOf != entry) {
      _cardsOf = entry;
      _cards = {for (final card in hand?.cards ?? const <SimulationCard>[]) cardCode(card.value, card.color)};
    }

    return (
      [
        ToolCommand(
          label: 'Gotowe',
          icon: AppIcon.check,
          variant: ButtonVariant.primary,
          keep: Keep.longer,
          onPressed: _busy || _cards.length != 13 ? null : () => _tell('EnterTrioCards', [_cards.join()]),
        ),
        ToolCommand(label: 'Wyczyść', icon: AppIcon.broom, onPressed: _cards.isEmpty ? null : () => setState(() => _cards = {})),
      ],
      [
        TablePanel(
          children: [
            TrioDealHead(trio: trio, deal: deal),
            PanelNote('Zaznacz swoje karty: ${_cards.length} z 13. Kart bota nie odkrywajcie: to te, których nikt nie zaznaczy.'),
            if (deal.problem != null) PanelNote(deal.problem!, error: true),
            CardPicker(
              selected: _cards,
              onToggle: (code) => setState(() => _cards = _cards.contains(code) ? (_cards.toSet()..remove(code)) : {..._cards, code}),
            ),
          ],
        ),
        ...standings,
      ],
    );
  }

  Widget _auction(TrioDeal deal) => TablePanel(
    title: 'Licytacja',
    children: [
      AuctionTable(bidding: deal.bidding, dealer: deal.dealer, flagOffSystem: false, awaiting: deal.waiting),
      if (deal.error != null) PanelNote(deal.error!, error: true),
    ],
  );

  (List<ToolCommand>, List<Widget>) _auctionStage(TrioState trio, TrioDeal deal) {
    final waiting = deal.waiting == null ? null : deal.players[playerPositions.indexOf(deal.waiting!)];
    final yourTurn = waiting == trio.you;
    final legal = deal.legal;

    return (
      const [],
      [
        TablePanel(
          children: [
            TrioDealHead(trio: trio, deal: deal),
            if (deal.hand != null) HandView(hand: deal.hand!, large: true),
          ],
        ),
        if (legal != null)
          TablePanel(
            title: 'Twoja odzywka',
            children: [
              BiddingBox(legal: legal, disabled: !yourTurn || _busy, onBid: (bid) => _tell('TrioBid', [bid.type, bid.color, bid.value])),
              if (!yourTurn && deal.error == null) Waiting(waiting == null ? 'Liczę wynik' : 'Licytuje ${trio.players[waiting].name}'),
            ],
          ),
        _auction(deal),
      ],
    );
  }

  (List<ToolCommand>, List<Widget>) _playStage(TrioState trio, TrioDeal deal) {
    final play = deal.play!;
    final declarer = play.playerAt(play.declarer);
    final lead = play.lead;
    final (moved, movedTo) = (play.moved, play.movedTo);

    String name(int player) => trio.players[player].name;
    TextSpan strong(String text) => TextSpan(
      text: text,
      style: const TextStyle(fontWeight: FontWeight.w700),
    );
    final steps = <List<InlineSpan>>[
      if (lead != null)
        [
          const TextSpan(text: 'Bot wistuje: '),
          strong(cardValueLabel(lead.value)),
          suitSpan(lead.color, AppText.sm),
          const TextSpan(text: '. Tę kartę trzeba zagrać.'),
        ],
      if (moved != null && movedTo != null)
        [
          strong(name(moved)),
          TextSpan(
            text: ' zamienia się miejscami z botem: siada na ${positionLabels[movedTo]} i gra kartami bota, a swoje zostawia na ${positionLabels[play.dummy]}.',
          ),
        ],
      [strong(name(play.playerAt(play.leader))), const TextSpan(text: ' wistuje.')],
      [
        TextSpan(text: 'Po wiście wyłóżcie karty z ${positionLabels[play.dummy]}. To dziadek, zagrywa z niego '),
        strong(name(declarer)),
        const TextSpan(text: '.'),
      ],
    ];

    return (
      const [],
      [
        TablePanel(
          children: [
            TrioDealHead(trio: trio, deal: deal),
            // Wiersz, bo pigułka sama zajęłaby całą szerokość.
            Row(
              children: [ContractChip(contract: play.contract, declarer: positionLabels[play.declarer])],
            ),
            for (final (index, step) in steps.indexed)
              Text.rich(
                TextSpan(
                  style: const TextStyle(fontSize: AppText.sm, height: 1.45),
                  children: [
                    TextSpan(text: '${index + 1}. '),
                    ...step,
                  ],
                ),
              ),
          ],
        ),
        TablePanel(
          title: 'Po rozgrywce',
          children: [
            if (declarer == trio.you)
              TricksForm(play: play, tricks: null, onSave: _busy ? null : (tricks) => _tell('EnterTrioTricks', [tricks]))
            else
              Waiting('Liczbę lew wpisuje ${name(declarer)}'),
          ],
        ),
        if (deal.hand != null)
          TablePanel(
            title: 'Twoje karty',
            children: [HandView(hand: deal.hand!, large: true)],
          ),
        _auction(deal),
      ],
    );
  }

  (List<ToolCommand>, List<Widget>) _resultStage(TrioState trio, TrioDeal deal) {
    final result = deal.result!;
    final play = deal.play;
    final over = trio.isOver;
    final contract = result.deal.contract;
    final standings = Standings(trio: trio);

    // Zapis jest liczony z punktu widzenia NS, a czyta się go jako czyjś.
    String side(int score) => score == 0 ? '0' : '${score.abs()} dla ${score > 0 ? 'NS' : 'EW'}';
    Widget fact(String label, String value) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(fontSize: AppText.sm, color: AppColors.textMuted),
          ),
        ),
        Expanded(
          flex: 2,
          child: Text.rich(
            TextSpan(
              style: const TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w600),
              children: labelSpans(value, AppText.sm),
            ),
          ),
        ),
      ],
    );

    return (
      [
        if (!over && trio.me.isHost)
          ToolCommand(
            label: 'Następne rozdanie',
            icon: AppIcon.arrowRight,
            variant: ButtonVariant.primary,
            keep: Keep.longer,
            onPressed: _busy ? null : () => _tell('NextTrioDeal'),
          ),
      ],
      [
        if (over) standings,
        TablePanel(
          title: over ? 'Koniec gry · ostatnie rozdanie' : 'Wynik rozdania ${deal.number}',
          hint:
              'Za licytację punktuje para, która razem licytowała: kontrakt rozegrany w otwarte karty porównuje się z parem. Za rozgrywkę punktuje '
              'para, która razem grała: prawdziwy zapis porównuje się z rozgrywką w otwarte karty.',
          children: [
            fact('Zapis', [side(result.score), if (result.tricks != null) 'lewy: ${result.tricks}'].join(' · ')),
            fact('W otwarte karty', [side(result.solvedScore), if (result.solvedTricks != null) 'lewy: ${result.solvedTricks}'].join(' · ')),
            fact('Par', [side(result.parScore), if (result.parContracts.isNotEmpty) result.parContracts.join(', ')].join(' · ')),
            PointsTable(
              head: const ['IMP', 'Licytacja', 'Gra', 'Razem'],
              rows: [
                for (final (index, points) in result.points.indexed)
                  (Text(trio.players[index].name), [signed(points.auction), signed(points.play), signed(points.auction + points.play)]),
              ],
            ),
            if (play != null && play.playerAt(play.declarer) == trio.you)
              TricksForm(
                key: ValueKey(result.tricks),
                play: play,
                tricks: result.tricks,
                onSave: _busy ? null : (tricks) => _tell('EnterTrioTricks', [tricks]),
              ),
            if (!over && !trio.me.isHost) const Waiting('Czekam na następne rozdanie'),
          ],
        ),
        DealCard(
          title: 'Rozdanie ${deal.number}',
          meta: 'Rozdaje ${positionLabels[deal.dealer]} · po partii ${vulnerabilityLabel(deal.vulnerability)}',
          contract: contract,
          declarer: positionLabels[contract.declarer],
          game: makesGame(contract),
          hands: result.deal.hands,
          bidding: result.deal.bidding,
          dealer: deal.dealer,
          flagOffSystem: false,
          footnote: DealFootnote(
            contract: contract,
            trailing: [
              SaveDealButton(deal: result.deal, vulnerability: deal.vulnerability),
              DealAnalysis(deal: result.deal, vulnerability: deal.vulnerability),
            ],
          ),
        ),
        if (!over) standings,
      ],
    );
  }
}

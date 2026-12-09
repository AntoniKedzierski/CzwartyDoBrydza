import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api.dart';
import '../../core/api_client.dart';
import '../../core/models.dart';
import '../../shell/app_shell.dart';
import '../../shell/navigation.dart';
import '../../ui/bridge.dart';
import '../../ui/controls.dart';
import '../../ui/icons.dart';
import '../../ui/theme.dart';
import '../../ui/toolbar.dart';
import '../bidding/workspace.dart';
import '../practice/pickers.dart';
import '../practice/table_widgets.dart';
import '../saved_deals/deal_list.dart';
import '../simulation/deal_result.dart';
import '../simulation/logic.dart';

/// Od tej szerokości edytor systemu i analiza mają obok siebie dość miejsca, żeby obie części były do użycia.
const splitMinimumWidth = 1280.0;
const _minimumAnalysisWidth = 480.0;
const _minimumSystemWidth = 760.0;

/// Analiza rozdania. Bez rozdania jest listą do wyboru; z rozdaniem - wszystkie karty, licytacja, analiza DDS na żądanie,
/// licytacja od nowa botami albo samemu z jednego miejsca. Żadna powtórka nie jest zapisywana: zapisane rozdanie jest zapisem
/// tego, co się stało, a powtórka żyje tylko tak długo, jak otwarty widok.
class AnalyzerPage extends StatelessWidget {
  const AnalyzerPage({super.key, this.dealId, this.replay = false, this.systemId, this.standalone = false});

  static const routeName = '/tools/analyzer';

  final String? dealId;

  /// Otwiera rozdanie z zakrytymi kartami - do licytowania od nowa.
  final bool replay;

  /// System, którym licytują boty, przyniesiony z widoku, który go już zna (symulacja).
  final String? systemId;

  /// Otwarte spoza listy wyboru (z listy zapisanych, z symulacji) - „Wczytaj" prowadzi wtedy do listy zamiast z powrotem.
  final bool standalone;

  @override
  Widget build(BuildContext context) {
    final id = dealId;
    if (id == null) {
      return AppScaffold(
        title: 'Analiza rozdania',
        body: DealList(
          mode: DealListMode.picker,
          onOpen: (dealId) => openDetail<void>(context, AnalyzerPage(dealId: dealId, systemId: systemId), routeName),
          onReplay: (dealId) => openDetail<void>(context, AnalyzerPage(dealId: dealId, replay: true, systemId: systemId), routeName),
        ),
      );
    }
    return _DealAnalyzer(dealId: id, replay: replay, systemId: systemId, standalone: standalone);
  }
}

class _Redone {
  const _Redone(this.title, this.result);

  final String title;
  final SimulationDealResult result;
}

class _DealAnalyzer extends StatefulWidget {
  const _DealAnalyzer({required this.dealId, required this.replay, required this.systemId, required this.standalone});

  final String dealId;
  final bool replay;
  final String? systemId;
  final bool standalone;

  @override
  State<_DealAnalyzer> createState() => _DealAnalyzerState();
}

class _DealAnalyzerState extends State<_DealAnalyzer> {
  List<BiddingSystemSummary> _systems = const [];
  late String _systemId = widget.systemId ?? '';
  String _seat = 'South';

  SavedDeal? _deal;
  PracticeState? _replay;
  _Redone? _redone;

  /// Czy pozostałe trzy ręce są jeszcze zakryte. Odkrywa je koniec licytacji i nic poza nim.
  late bool _hidden = widget.replay;
  bool _busy = false;
  String? _error;

  bool _split = false;
  double _splitWidth = _minimumAnalysisWidth;
  bool _systemDirty = false;

  @override
  void initState() {
    super.initState();
    final api = context.read<Api>();
    api.listSystems().then((systems) {
      if (mounted) {
        setState(() {
          _systems = systems;
          if (_systemId.isEmpty && systems.isNotEmpty) {
            _systemId = systems.first.id;
          }
        });
      }
    }, onError: _fail);
    api.getSavedDeal(widget.dealId).then((deal) {
      if (mounted) {
        setState(() => _deal = deal);
      }
    }, onError: _fail);
  }

  void _fail(Object reason) {
    if (mounted) {
      setState(() => _error = describeError(reason));
    }
  }

  /// Sadza gracza na wskazanym miejscu i zakrywa pozostałe ręce, dopóki licytacja się nie skończy.
  Future<void> _begin(String position) async {
    final deal = _deal;
    if (deal == null || _systemId.isEmpty) {
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _seat = position;
      _replay = null;
      _redone = null;
      _hidden = true;
    });
    try {
      final state = await context.read<Api>().startReplay({
        'systemId': _systemId,
        'dealer': deal.deal.dealer,
        'vulnerability': deal.summary.vulnerability,
        'player': position,
        'hands': deal.deal.hands.map((hand) => hand.toRequest()).toList(),
      });
      if (mounted) {
        setState(() => _replay = state);
      }
    } catch (reason) {
      if (mounted) {
        setState(() {
          _error = describeError(reason);
          // Licytacja, która się nie zaczęła, nie trzyma kart zakrytych - poza trybem, który i tak zaczyna zakryty.
          _hidden = widget.replay;
        });
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _bid(BoxBid chosen) async {
    final replay = _replay;
    if (replay == null) {
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final next = await context.read<Api>().replayBid({'state': replay.state, 'type': chosen.type, 'color': chosen.color, 'value': chosen.value});
      if (mounted) {
        setState(() {
          _replay = next;
          _hidden = !next.finished;
          final result = next.result;
          if (next.finished && result != null) {
            _redone = _Redone('Twoja licytacja z ${positionLabels[next.player]}', result);
          }
        });
      }
    } catch (reason) {
      _fail(reason);
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  /// Te same karty oddane czterem botom. Zapisana licytacja zostaje - to ona jest zapisem rozdania.
  Future<void> _repeat() async {
    final deal = _deal;
    if (deal == null || _systemId.isEmpty) {
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final answer = await context.read<Api>().simulate({
        'systemId': _systemId,
        'deals': [deal.deal.toDealRequest()],
      });
      if (!mounted) {
        return;
      }
      if (answer.deals.isEmpty) {
        setState(() => _error = 'Silnik nie odesłał licytacji tego rozdania.');
        return;
      }
      setState(() => _redone = _Redone('Licytacja botów · ${answer.systemName}', answer.deals.first));
    } catch (reason) {
      _fail(reason);
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  /// Niezapisany system pyta, zanim zniknie: i przy podmianie systemu pod edytorem, i przy zamykaniu podziału.
  Future<bool> _mayDropSystem(String question) async {
    if (!_split || !_systemDirty) {
      return true;
    }
    return confirm(context, title: 'Porzucić zmiany w systemie?', question: question, confirmLabel: 'Porzuć zmiany', confirmIcon: AppIcon.close, danger: true);
  }

  Future<void> _chooseSystem(String id) async {
    if (id != _systemId && await _mayDropSystem('Edytowany system ma niezapisane zmiany. Otwarcie innego systemu je porzuci.')) {
      setState(() => _systemId = id);
    }
  }

  void _load() {
    if (widget.standalone) {
      Navigator.of(context).pushReplacement(pageRoute<void>(AnalyzerPage(systemId: _systemId.isEmpty ? null : _systemId), AnalyzerPage.routeName));
    } else {
      Navigator.of(context).maybePop();
    }
  }

  void _openSettings(bool wide) => showPanelSheet<void>(
    context,
    title: 'USTAWIENIA',
    builder: (sheetContext) => StatefulBuilder(
      builder: (_, setSheet) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PanelSection(
            first: true,
            children: [
              Field(
                label: 'System licytacyjny',
                hint: 'Tym systemem licytują boty - i w powtórce, i przy stole. Ten sam system daje tę samą licytację, bo silnik nie zgaduje.',
                child: SystemPicker(
                  systems: _systems,
                  systemId: _systemId,
                  onChanged: (id) async {
                    await _chooseSystem(id);
                    setSheet(() {});
                  },
                ),
              ),
            ],
          ),
          // Edytor systemu obok analizy: tego samego systemu, którym licytują boty.
          PanelSection(
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: AppButton(
                  label: _split ? 'Zamknij podzielony widok' : 'Otwórz podzielony widok',
                  icon: _split ? AppIcon.close : AppIcon.split,
                  onPressed: !wide || (!_split && _systemId.isEmpty)
                      ? null
                      : () async {
                          Navigator.of(sheetContext).pop();
                          if (_split) {
                            if (await _mayDropSystem('Edytowany system ma niezapisane zmiany. Zamknięcie podzielonego widoku je porzuci.')) {
                              setState(() {
                                _split = false;
                                _systemDirty = false;
                              });
                            }
                          } else {
                            setState(() => _split = true);
                          }
                        },
                ),
              ),
              if (!wide) PanelNote('Podzielony widok potrzebuje ekranu szerokiego na co najmniej ${splitMinimumWidth.toInt()} px.'),
              if (wide && !_split && _systemId.isEmpty) const PanelNote('Najpierw wybierz system, który chcesz edytować.'),
            ],
          ),
        ],
      ),
    ),
  );

  void _openSeat() => showPanelSheet<void>(
    context,
    title: 'ROZEGRAJ LICYTACJĘ',
    builder: (sheetContext) => StatefulBuilder(
      builder: (_, setSheet) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PanelSection(
            first: true,
            children: [
              Field(
                label: 'Twoje miejsce',
                hint: 'Do końca licytacji widzisz tylko karty z tego miejsca. Pozostałe trzy licytują boty.',
                child: ComboBox<String>(
                  title: 'Twoje miejsce',
                  value: _seat,
                  options: [for (final position in playerPositions) ComboOption(value: position, label: position)],
                  onChanged: (position) {
                    setState(() => _seat = position);
                    setSheet(() {});
                  },
                ),
              ),
            ],
          ),
          PanelSection(
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: AppButton(
                  label: 'Zacznij',
                  icon: AppIcon.play,
                  variant: ButtonVariant.primary,
                  onPressed: () {
                    Navigator.of(sheetContext).pop();
                    _begin(_seat);
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final deal = _deal;
    final replay = _replay;
    final bidding = deal != null && _hidden && replay != null && !replay.finished;

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= splitMinimumWidth;
        final showSplit = _split && wide;

        final analysis = Column(
          children: [
            if (deal != null)
              ToolBar(
                busy: _busy,
                status: _busy ? 'Chwileczkę…' : null,
                error: _error,
                onDismissMessage: () => setState(() => _error = null),
                commands: [
                  // Akcent ma komenda, od której zaczyna się wizyta - chyba że na ekranie czeka „Zacznij licytację": jeden akcent na widok.
                  ToolCommand(
                    label: 'Wczytaj',
                    icon: AppIcon.cards,
                    variant: _hidden && !bidding ? ButtonVariant.standard : ButtonVariant.primary,
                    keep: Keep.always,
                    onPressed: _load,
                  ),
                  ToolCommand(label: 'Ustawienia', icon: AppIcon.settings, onPressed: () => _openSettings(wide)),
                  ToolCommand(
                    label: 'Powtórz licytację',
                    icon: AppIcon.repeat,
                    keep: Keep.longer,
                    onPressed: _busy || bidding || _systemId.isEmpty ? null : _repeat,
                  ),
                  ToolCommand(
                    label: 'Rozegraj licytację',
                    icon: AppIcon.play,
                    keep: Keep.longer,
                    onPressed: _busy || bidding || _systemId.isEmpty ? null : _openSeat,
                  ),
                ],
              ),
            Expanded(child: _main(deal, replay, bidding)),
          ],
        );

        return AppScaffold(
          title: deal?.summary.name ?? 'Analiza rozdania',
          topLevel: false,
          body: !showSplit
              ? analysis
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: SystemWorkspace(key: ValueKey(_systemId), imposedSystemId: _systemId, onDirtyChange: (dirty) => _systemDirty = dirty),
                    ),
                    _Splitter(
                      onDrag: (delta) => setState(() {
                        _splitWidth = (_splitWidth - delta).clamp(_minimumAnalysisWidth, constraints.maxWidth - _minimumSystemWidth);
                      }),
                    ),
                    SizedBox(width: _splitWidth, child: analysis),
                  ],
                ),
        );
      },
    );
  }

  Widget _main(SavedDeal? deal, PracticeState? replay, bool bidding) {
    if (deal == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(Space.s5),
          child: _error == null
              ? const Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Spinner(size: 28),
                    SizedBox(height: Space.s3),
                    Text('Wczytuję rozdanie…'),
                  ],
                )
              : Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.danger),
                ),
        ),
      );
    }

    final summary = deal.summary;
    final meta = 'Rozdaje ${deal.deal.dealer} · po partii ${vulnerabilityLabel(summary.vulnerability)}';

    if (bidding && replay != null) {
      return ListView(
        padding: const EdgeInsets.all(Space.s4),
        children: [
          // W ciemno nic nie mówi, co odzywka znaczyła ani czy była z systemu - to byłaby odpowiedź na ćwiczenie.
          LiveTable(
            title: summary.name,
            meta: meta,
            hand: replay.playerHand,
            legal: replay.legal,
            boxDisabled: !replay.playerToBid || _busy,
            onBid: _bid,
            bidding: replay.bidding,
            dealer: replay.dealer,
            explain: false,
            awaiting: replay.playerToBid ? replay.player : null,
            error: replay.error,
          ),
        ],
      );
    }

    if (_hidden) {
      return ListView(
        padding: const EdgeInsets.all(Space.s4),
        children: [
          SetupCard(
            title: summary.name,
            children: [
              Text(
                meta,
                style: const TextStyle(fontSize: AppText.xs, color: AppColors.textMuted),
              ),
              Text(
                'Zobaczysz tylko karty z miejsca ${positionLabels[_seat]} i wylicytujesz to rozdanie od nowa przeciwko trzem botom. Reszta rąk odkryje się po zakończeniu licytacji. Miejsce i system zmienisz na pasku.',
                style: const TextStyle(fontSize: AppText.base, height: 1.45),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: AppButton(
                  label: 'Zacznij licytację',
                  icon: AppIcon.play,
                  variant: ButtonVariant.primary,
                  onPressed: _busy || _systemId.isEmpty ? null : () => _begin(_seat),
                ),
              ),
            ],
          ),
        ],
      );
    }

    final redone = _redone;
    final comment = summary.comment;
    final played = deal.deal;

    return ListView(
      padding: const EdgeInsets.all(Space.s4),
      children: [
        DealCard(
          title: summary.name,
          meta: meta,
          contract: played.contract,
          declarer: played.contract.declarer,
          game: makesGame(played.contract),
          error: played.error,
          hands: played.hands,
          bidding: played.bidding,
          dealer: played.dealer,
          footnote: DealFootnote(
            contract: played.contract,
            trailing: [DealAnalysis(deal: played, vulnerability: summary.vulnerability)],
          ),
        ),
        // Zapisana licytacja zostaje na karcie, powtórka staje pod nią - czyta się je jedna po drugiej.
        if (redone != null) ...[
          const SizedBox(height: Space.s3),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        redone.title,
                        style: const TextStyle(fontSize: AppText.base, fontWeight: FontWeight.w700),
                      ),
                    ),
                    ContractChip(contract: redone.result.contract, declarer: redone.result.contract.declarer),
                  ],
                ),
                const SizedBox(height: Space.s3),
                AuctionTable(bidding: redone.result.bidding, dealer: redone.result.dealer),
                if (redone.result.error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: Space.s2),
                    child: Text(
                      redone.result.error!,
                      style: const TextStyle(color: AppColors.danger, fontSize: AppText.sm),
                    ),
                  ),
              ],
            ),
          ),
        ],
        if (comment != null && comment.isNotEmpty) ...[
          const SizedBox(height: Space.s3),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SectionTitle('Komentarz'),
                const SizedBox(height: Space.s2),
                Text(comment, style: const TextStyle(fontSize: AppText.base, height: 1.45)),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// Uchwyt podziału widoku, przeciągany w poziomie.
class _Splitter extends StatelessWidget {
  const _Splitter({required this.onDrag});

  final ValueChanged<double> onDrag;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Szerokość analizy',
    child: MouseRegion(
      cursor: SystemMouseCursors.resizeColumn,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragUpdate: (details) => onDrag(details.delta.dx),
        child: SizedBox(
          width: 20,
          child: Center(
            child: Container(
              width: 6,
              height: 48,
              decoration: BoxDecoration(color: AppColors.borderStrong, borderRadius: BorderRadius.circular(3)),
            ),
          ),
        ),
      ),
    ),
  );
}

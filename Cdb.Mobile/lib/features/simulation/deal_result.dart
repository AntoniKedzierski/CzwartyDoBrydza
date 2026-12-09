import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api.dart';
import '../../core/api_client.dart';
import '../../core/models.dart';
import '../../shell/navigation.dart';
import '../../ui/bridge.dart';
import '../../ui/controls.dart';
import '../../ui/icons.dart';
import '../../ui/suits.dart';
import '../../ui/theme.dart';
import '../analyzer/analyzer_page.dart';
import '../saved_deals/deal_pieces.dart';
import 'logic.dart';

/// Jedno rozdanie z symulacji albo ćwiczenia: wspólna karta rozdania i komendy, które ma tylko ten widok.
class DealResultCard extends StatelessWidget {
  const DealResultCard({super.key, required this.deal, this.analyseWithSystemId});

  final SimulationDealResult deal;

  /// Podaje go tylko symulacja: zapis rozdania może wtedy od razu otworzyć analizę z systemem, którym licytowano.
  final String? analyseWithSystemId;

  @override
  Widget build(BuildContext context) {
    // Numer rozdania decyduje, kto jest po partii - tak samo jak na turnieju.
    final board = deal.index;
    final vulnerability = vulnerabilityOf(board);
    final contract = deal.contract;

    return DealCard(
      title: 'Rozdanie ${board + 1}',
      meta: 'Rozdaje ${deal.dealer} · po partii ${vulnerabilityLabel(vulnerability)}',
      contract: contract,
      declarer: contract.declarer,
      game: makesGame(contract),
      error: deal.error,
      hands: deal.hands,
      bidding: deal.bidding,
      dealer: deal.dealer,
      footnote: DealFootnote(
        contract: contract,
        trailing: [
          SaveDealButton(deal: deal, vulnerability: vulnerability, analyseWithSystemId: analyseWithSystemId),
          DealAnalysis(deal: deal, vulnerability: vulnerability),
        ],
      ),
    );
  }
}

/// Wiersz pod kontraktem: siła pary, a przy prawej krawędzi komendy karty.
class DealFootnote extends StatelessWidget {
  const DealFootnote({super.key, required this.contract, required this.trailing});

  final SimulationContract contract;
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context) {
    final summary = contractSummary(contract);
    return Row(
      children: [
        Expanded(
          child: summary == null
              ? const SizedBox.shrink()
              : Text(
                  summary,
                  style: const TextStyle(fontSize: AppText.xs, color: AppColors.textMuted),
                ),
        ),
        const SizedBox(width: Space.s2),
        ...[
          for (var index = 0; index < trailing.length; index++) ...[if (index > 0) const SizedBox(width: Space.s2), trailing[index]],
        ],
      ],
    );
  }
}

const _trumpWords = {'Clubs': ('treflem', 'treflami'), 'Diamonds': ('karem', 'karami'), 'Hearts': ('kierem', 'kierami'), 'Spades': ('pikiem', 'pikami')};

/// „Para gra na 26 PC z 9 pikami." - kolor atutowy w narzędniku.
String? contractSummary(SimulationContract contract) {
  final pairPoints = contract.pairPoints;
  if (contract.passed || pairPoints == null) {
    return null;
  }
  final noTrump = contract.color == 'NoTrump';
  final trumpCount = noTrump ? null : contract.trumpCount;
  final words = _trumpWords[contract.color];
  final trumps = trumpCount == null ? '' : ' z $trumpCount ${words == null ? 'kartami' : (trumpCount == 1 ? words.$1 : words.$2)}.';
  return 'Para gra na $pairPoints ${noTrump ? 'PC bez atu.' : 'PC'}$trumps';
}

/// Zapisuje rozdanie na koncie. Znak, a nie słowo: stoi obok „Analizuj", który jest głośny, a zapis to notatka dla siebie.
class SaveDealButton extends StatefulWidget {
  const SaveDealButton({super.key, required this.deal, required this.vulnerability, this.analyseWithSystemId});

  final SimulationDealResult deal;
  final String vulnerability;
  final String? analyseWithSystemId;

  @override
  State<SaveDealButton> createState() => _SaveDealButtonState();
}

class _SaveDealButtonState extends State<SaveDealButton> {
  bool _saved = false;

  Future<SavedDealSummary> _keep(String name, String tags, String comment) => context.read<Api>().saveDeal({
    'name': name,
    'tags': tags,
    'comment': comment.isEmpty ? null : comment,
    'vulnerability': widget.vulnerability,
    'deal': widget.deal.json,
  });

  String _defaultName() {
    final contract = widget.deal.contract;
    final declarer = contract.declarer == null ? '' : ' ${contract.declarer}';
    final played = contract.passed ? 'Pas' : '${contract.label}$declarer';
    return '$played · rozdanie ${widget.deal.index + 1}';
  }

  @override
  Widget build(BuildContext context) {
    final systemId = widget.analyseWithSystemId;
    final navigator = Navigator.of(context);

    return AppButton(
      label: _saved ? 'Rozdanie zapisane - zapisz ponownie' : 'Zapisz rozdanie na swoim koncie',
      icon: AppIcon.save,
      iconOnly: true,
      selected: _saved,
      onPressed: () => DealDetailsDialog.show(
        context,
        title: 'Zapisz rozdanie',
        name: _defaultName(),
        tags: '',
        comment: '',
        submitLabel: 'Zachowaj',
        onSubmit: (name, tags, comment) async {
          await _keep(name, tags, comment);
          if (mounted) {
            setState(() => _saved = true);
          }
        },
        // Symulacja ma wynik, którego nie wolno zgubić - analiza otwiera się nad nią, a wynik czeka pod spodem.
        extraLabel: systemId == null ? null : 'Zapisz i analizuj',
        extraIcon: AppIcon.search,
        onExtra: systemId == null
            ? null
            : (name, tags, comment) async {
                final summary = await _keep(name, tags, comment);
                if (mounted) {
                  setState(() => _saved = true);
                }
                navigator.push(pageRoute<void>(AnalyzerPage(dealId: summary.id, systemId: systemId, standalone: true), AnalyzerPage.routeName));
              },
      ),
    );
  }
}

const _missLabels = {
  'None': '',
  'CouldHaveBid': 'mogli wylicytować',
  'Overbid': 'przelicytowane',
  'CouldHaveDoubled': 'mogli skontrować',
  'ShouldNotHaveDoubled': 'mogli nie kontrować',
};

const _denominations = ['Clubs', 'Diamonds', 'Hearts', 'Spades', 'NoTrump'];

/// Ile rozdanie było naprawdę warte - liczone na żądanie, bo rozwiązanie rozdania to najdroższe, co robi serwer. Gotowa
/// odpowiedź otwiera się arkuszem, a przycisk, który o nią poprosił, staje się drogą z powrotem do niej.
class DealAnalysis extends StatefulWidget {
  const DealAnalysis({super.key, required this.deal, required this.vulnerability});

  final SimulationDealResult deal;
  final String vulnerability;

  @override
  State<DealAnalysis> createState() => _DealAnalysisState();
}

class _DealAnalysisState extends State<DealAnalysis> {
  DoubleDummyResponse? _analysis;
  bool _busy = false;
  String? _error;

  Json? _playedContract() {
    final contract = widget.deal.contract;
    if (contract.passed || contract.value == null || contract.declarer == null) {
      return null;
    }
    return {
      'declarer': contract.declarer,
      'level': contract.value,
      'color': contract.color,
      'isDoubled': contract.isDoubled,
      'isRedoubled': contract.isRedoubled,
    };
  }

  Future<void> _analyse() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final solved = await context.read<Api>().solveDoubleDummy({
        'deal': widget.deal.toDealRequest(),
        'vulnerability': widget.vulnerability,
        'contract': _playedContract(),
      });
      if (!mounted) {
        return;
      }
      setState(() => _analysis = solved);
      // Nikt nie naciska „Analizuj" bez chęci przeczytania odpowiedzi, więc otwiera się sama.
      _show();
    } catch (reason) {
      if (mounted) {
        setState(() => _error = describeError(reason));
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  void _show() {
    final analysis = _analysis;
    if (analysis != null) {
      showPanelSheet<void>(
        context,
        title: 'ANALIZA ROZDANIA',
        builder: (_) => AnalysisPanel(analysis: analysis),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return Tooltip(
        message: _error!,
        triggerMode: TooltipTriggerMode.tap,
        child: const Pill(failed: true, child: Text('Analiza niedostępna')),
      );
    }

    final ready = _analysis != null;
    return Pill(
      onTap: _busy ? null : (ready ? _show : _analyse),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_busy) const Spinner(size: 14) else const AppIconView(AppIcon.search, size: 16, color: AppColors.accent),
          const SizedBox(width: Space.s2),
          Text(_busy ? 'Analizuję…' : (ready ? 'Analiza' : 'Analizuj…')),
        ],
      ),
    );
  }
}

String _signed(int value) => value > 0 ? '+$value' : '$value';

String _pairName(String? pair) => pair == null ? '' : (pairLabels[pair] ?? pair);

class AnalysisPanel extends StatelessWidget {
  const AnalysisPanel({super.key, required this.analysis});

  final DoubleDummyResponse analysis;

  /// Dlaczego liczba jest taka: co para mogła zrobić i ile z tego zapłaciła wpadką przy stole.
  String _explain(Json difference, Json? played) {
    final reason = _missLabels[difference['reason']] ?? '';
    int? undertricks;
    if (played != null && played['pair'] == difference['pair'] && (asInt(played['underTricks']) ?? 0) > 0) {
      undertricks = asInt(played['score']);
    }
    if (undertricks == null) {
      return reason;
    }
    return reason.isEmpty ? '${_signed(undertricks)} za wpadkę' : '$reason, w tym ${_signed(undertricks)} za wpadkę';
  }

  @override
  Widget build(BuildContext context) {
    final par = analysis.parScore;
    final best = [analysis.bestNs, analysis.bestEw].whereType<Json>().toList();
    final differences = [analysis.diffNs, analysis.diffEw].whereType<Json>().toList();

    Widget line(List<Widget> children) => Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.s1),
      child: Row(children: children),
    );
    Widget score(int value) => Text(
      value == 0 ? 'bez różnicy' : _signed(value),
      style: TextStyle(fontWeight: FontWeight.w700, color: value < 0 ? AppColors.danger : AppColors.accent),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelSection(
          first: true,
          children: [
            _Fact('Wartość kontraktu', par == 0 ? '0' : '${par.abs()} dla ${par > 0 ? 'NS' : 'EW'}'),
            _Fact('Kto powinien grać', analysis.parPair == null ? 'Obojętnie kto gra' : 'Powinni grać ${_pairName(analysis.parPair)}'),
          ],
        ),
        if (differences.isNotEmpty)
          PanelSection(
            title: 'Różnica z licytacją',
            children: [
              for (final difference in differences)
                line([
                  SizedBox(
                    width: 32,
                    child: Text(_pairName(asStr(difference['pair'])), style: const TextStyle(fontWeight: FontWeight.w700)),
                  ),
                  Expanded(
                    child: Text(_explain(difference, analysis.played), style: const TextStyle(color: AppColors.textMuted)),
                  ),
                  score(asInt(difference['points']) ?? 0),
                ]),
            ],
          ),
        if (best.isNotEmpty)
          PanelSection(
            title: 'Najlepszy kontrakt',
            children: [
              for (final contract in best)
                line([
                  SizedBox(
                    width: 32,
                    child: Text(_pairName(asStr(contract['pair'])), style: const TextStyle(fontWeight: FontWeight.w700)),
                  ),
                  BidText(color: asStr(contract['color']), value: asInt(contract['level']), fontSize: InPanel.fontSize),
                  const SizedBox(width: Space.s2),
                  // Przy obronie kontrakt jest przeciwników, więc miejsce czytałoby się jako tej pary i wprowadzało w błąd.
                  Expanded(
                    child: Text(
                      contract['isDefence'] == true ? 'obrona' : (asStr(contract['declarer']) ?? ''),
                      style: const TextStyle(color: AppColors.textMuted),
                    ),
                  ),
                  Text(
                    _signed(asInt(contract['score']) ?? 0),
                    style: TextStyle(fontWeight: FontWeight.w700, color: (asInt(contract['score']) ?? 0) < 0 ? AppColors.danger : AppColors.accent),
                  ),
                ]),
            ],
          ),
        TrickTable(analysis: analysis),
      ],
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Text(label, style: const TextStyle(color: AppColors.textMuted)),
      ),
      Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
    ],
  );
}

enum _TableView {
  contract('Kontrakt', 'Lewy'),
  taken('Ile lew biorą', 'Wpadki'),
  down('Bez ilu wpadliby', 'Kontrakt');

  const _TableView(this.heading, this.button);

  final String heading;

  /// Przycisk nazwany tym, dokąd prowadzi, a nie tym, gdzie jest.
  final String button;
}

/// Dwadzieścia komórek, z których czyta się całą resztę: co każde miejsce bierze w każdym kolorze.
class TrickTable extends StatefulWidget {
  const TrickTable({super.key, required this.analysis});

  final DoubleDummyResponse analysis;

  @override
  State<TrickTable> createState() => _TrickTableState();
}

class _TrickTableState extends State<TrickTable> {
  _TableView _view = _TableView.contract;

  @override
  Widget build(BuildContext context) {
    final cells = {for (final cell in widget.analysis.table) '${cell.declarer}:${cell.color}': cell};

    int? reading(DoubleDummyCell cell) => switch (_view) {
      _TableView.contract => cell.level,
      _TableView.taken => cell.tricks,
      _TableView.down => cell.down,
    };

    // Dwa widoki szuka się kontraktów do kupienia (siedem lew to granica), trzeci - kontraktów, które obrońcy mogli odebrać bez wpadki.
    bool notable(DoubleDummyCell? cell, int? value) => cell != null && value != null && (_view == _TableView.down ? value == 0 : (cell.tricks ?? 0) >= 7);

    return PanelSection(
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                _view.heading.toUpperCase(),
                style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.textMuted, letterSpacing: 0.6),
              ),
            ),
            AppButton(
              label: _view.button,
              icon: AppIcon.repeat,
              onPressed: () => setState(() => _view = _TableView.values[(_view.index + 1) % _TableView.values.length]),
            ),
          ],
        ),
        Table(
          columnWidths: const {0: FixedColumnWidth(64)},
          children: [
            TableRow(
              children: [
                const SizedBox(height: 32),
                for (final denomination in _denominations)
                  SizedBox(
                    height: 32,
                    child: Center(child: SuitMark(denomination, size: AppText.base)),
                  ),
              ],
            ),
            for (final position in playerPositions)
              TableRow(
                decoration: const BoxDecoration(
                  border: Border(top: BorderSide(color: AppColors.borderSubtle)),
                ),
                children: [
                  SizedBox(
                    height: 36,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(position, style: const TextStyle(color: AppColors.textMuted)),
                    ),
                  ),
                  for (final denomination in _denominations)
                    () {
                      final cell = cells['$position:$denomination'];
                      final value = cell == null ? null : reading(cell);
                      final picked = notable(cell, value);
                      return SizedBox(
                        height: 36,
                        child: Center(
                          child: Text(
                            value?.toString() ?? '—',
                            style: TextStyle(
                              fontWeight: picked ? FontWeight.w700 : FontWeight.w400,
                              color: picked ? AppColors.accent : AppColors.textPrimary,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                        ),
                      );
                    }(),
                ],
              ),
          ],
        ),
      ],
    );
  }
}

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api.dart';
import '../../core/api_client.dart';
import '../../core/models.dart';
import '../../shell/app_shell.dart';
import '../../ui/controls.dart';
import '../../ui/icons.dart';
import '../../ui/theme.dart';
import '../../ui/toolbar.dart';
import '../bidding/model.dart';
import '../practice/choices.dart';
import '../practice/pickers.dart';
import 'deal_result.dart';
import 'logic.dart';

const _maxDeals = 5000;

class SimulationPage extends StatefulWidget {
  const SimulationPage({super.key});

  static const routeName = '/tools/simulation';

  @override
  State<SimulationPage> createState() => _SimulationPageState();
}

class _SimulationPageState extends State<SimulationPage> {
  List<BiddingSystemSummary> _systems = const [];
  String _systemId = '';
  int _dealCount = 500;
  String _seed = '';
  SimulationResponse? _result;

  /// System, którym licytowano wynik - niekoniecznie ten wybrany teraz. Z jego drzewa biorą się filtry otwarć i konwencji.
  String _resultSystemId = '';
  EditableSystem? _resultTree;
  bool _busy = false;
  String? _error;
  SortKey _sortKey = SortKey.deal;
  SortDirection _sortDirection = SortDirection.desc;
  DealFilters _filters = const DealFilters();
  List<SimulationDealResult> _shown = const [];

  @override
  void initState() {
    super.initState();
    context.read<Api>().listSystems().then(
      (systems) {
        if (mounted) {
          setState(() => _systems = systems);
        }
      },
      onError: (Object reason) {
        if (mounted) {
          setState(() => _error = describeError(reason));
        }
      },
    );
  }

  void _refilter() {
    final result = _result;
    _shown = result == null ? const [] : sortDeals(filterDeals(result.deals, _filters), _sortKey, _sortDirection);
  }

  Future<void> _run() async {
    if (_systemId.isEmpty) {
      setState(() => _error = 'Wybierz system licytacyjny.');
      return;
    }

    final api = context.read<Api>();
    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      // Rozdania powstają tutaj, a serwer tylko licytuje. Ziarno czyni serię powtarzalną.
      final seed = _seed.trim();
      final systemId = _systemId;
      final result = await api.simulate({'systemId': systemId, 'deals': generateDeals(_dealCount, seed), 'seed': seed.isEmpty ? null : seed});
      if (!mounted) {
        return;
      }
      setState(() {
        _result = result;
        // Inny system to inne odzywki, więc otwarcie, obrona czy konwencja wybrane z poprzedniego już niczego nie nazywają.
        if (systemId != _resultSystemId) {
          _resultSystemId = systemId;
          _resultTree = null;
          _filters = _filters.copyWith(opening: '', defence: '', convention: '');
        }
        _refilter();
      });
      if (_resultTree == null) {
        final tree = await api.getSystem(systemId);
        if (mounted && _resultSystemId == systemId) {
          setState(() => _resultTree = normalizeSystem(tree));
        }
      }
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

  BiddingSystemSummary? get _chosen => _systems.where((system) => system.id == _systemId).firstOrNull;

  void _openConfig() => showPanelSheet<void>(
    context,
    title: 'KONFIGURACJA',
    // Nic tu nie jest odkładane na później: zmiana działa od razu, więc zamknięcie arkusza niczego nie rozstrzyga.
    builder: (_) => StatefulBuilder(
      builder: (sheetContext, setSheet) {
        void update(VoidCallback change) {
          setState(change);
          setSheet(() {});
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PanelSection(
              first: true,
              children: [
                Field(
                  label: 'System licytacyjny',
                  child: SystemPicker(systems: _systems, systemId: _systemId, enabled: !_busy, onChanged: (id) => update(() => _systemId = id)),
                ),
              ],
            ),
            PanelSection(
              children: [
                Field(
                  label: 'Liczba rozdań',
                  hint: 'Od 1 do $_maxDeals.',
                  child: TextBox(
                    value: '$_dealCount',
                    number: true,
                    enabled: !_busy,
                    onChanged: (text) => update(() => _dealCount = (int.tryParse(text) ?? 1).clamp(1, _maxDeals)),
                  ),
                ),
                Field(
                  label: 'Ziarno',
                  hint: 'Nazwane ziarno powtarza te same rozdania - także w przeglądarce.',
                  child: TextBox(value: _seed, placeholder: 'Losowe…', enabled: !_busy, onChanged: (text) => update(() => _seed = text)),
                ),
              ],
            ),
          ],
        );
      },
    ),
  );

  Future<void> _openFilters() async {
    final tree = _resultTree;
    final draft = ValueNotifier<DealFilters>(_filters);
    void apply() => setState(() {
      _filters = draft.value;
      _refilter();
    });

    await showPanelSheet<void>(
      context,
      title: 'FILTRY',
      footer: (footerContext) => [
        AppButton(
          label: 'Wyczyść',
          icon: AppIcon.close,
          onPressed: () {
            draft.value = const DealFilters();
            apply();
          },
        ),
        AppButton(label: 'Zastosuj', icon: AppIcon.check, variant: ButtonVariant.primary, onPressed: apply),
      ],
      builder: (_) => ValueListenableBuilder<DealFilters>(
        valueListenable: draft,
        builder: (_, value, _) => _FilterSheet(
          value: value,
          onChanged: (next) => draft.value = next,
          openings: openingChoices(tree),
          defences: defenceChoices(tree),
          conventions: conventionChoices(tree),
        ),
      ),
    );

    // Zamknięcie arkusza zatwierdza to, co w nim jest - tak zachowuje się formularz bez „anuluj".
    if (mounted) {
      apply();
    }
    draft.dispose();
  }

  void _openSort() => showPanelSheet<void>(
    context,
    title: 'SORTOWANIE',
    // Kolejność stosowana od razu: przestawienie listy, która jest już w pamięci, jest natychmiastowe.
    builder: (_) => StatefulBuilder(
      builder: (sheetContext, setSheet) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PanelSection(
            first: true,
            children: [
              for (final key in SortKey.values)
                CheckRow(
                  radio: true,
                  value: _sortKey == key,
                  label: key.label,
                  onChanged: (_) {
                    setState(() {
                      _sortKey = key;
                      _refilter();
                    });
                    setSheet(() {});
                  },
                ),
            ],
          ),
          PanelSection(
            children: [
              for (final direction in SortDirection.values)
                CheckRow(
                  radio: true,
                  value: _sortDirection == direction,
                  label: direction.label,
                  onChanged: (_) {
                    setState(() {
                      _sortDirection = direction;
                      _refilter();
                    });
                    setSheet(() {});
                  },
                ),
            ],
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final result = _result;

    return AppScaffold(
      title: 'Symulacja',
      body: Column(
        children: [
          ToolBar(
            busy: _busy,
            status: _busy ? 'Symulacja…' : (result == null ? null : '${_shown.length} z ${result.dealCount} rozdań'),
            error: _error,
            onDismissMessage: () => setState(() => _error = null),
            commands: [
              // Nazwa systemu, który będzie licytował, zostaje na pasku na każdej szerokości.
              ToolCommand(label: _chosen?.name ?? 'Konfiguracja', icon: AppIcon.settings, keep: Keep.always, onPressed: _openConfig),
              ToolCommand(
                label: 'Symuluj',
                icon: AppIcon.cards,
                variant: ButtonVariant.primary,
                keep: Keep.longer,
                onPressed: _busy || _systemId.isEmpty ? null : _run,
              ),
              if (result != null) ...[
                ToolCommand(
                  label: 'Filtry',
                  icon: AppIcon.filter,
                  badges: [if (_filters.activeCount > 0) CountBadge(_filters.activeCount)],
                  onPressed: _openFilters,
                ),
                ToolCommand(label: 'Sortowanie', icon: AppIcon.sort, onPressed: _openSort),
              ],
            ],
          ),
          Expanded(
            child: result == null
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.all(Space.s5),
                      child: Text(
                        'Wybierz system w konfiguracji, wygeneruj rozdania i uruchom symulację, aby zobaczyć ręce, punkty i przebieg licytacji.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: AppColors.textMuted, fontSize: AppText.base, height: 1.45),
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(Space.s4),
                    itemCount: _shown.length,
                    itemBuilder: (_, index) => Padding(
                      key: ValueKey(_shown[index].index),
                      padding: const EdgeInsets.only(bottom: Space.s3),
                      child: DealResultCard(deal: _shown[index], analyseWithSystemId: _resultSystemId),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _FilterSheet extends StatelessWidget {
  const _FilterSheet({required this.value, required this.onChanged, required this.openings, required this.defences, required this.conventions});

  final DealFilters value;
  final ValueChanged<DealFilters> onChanged;
  final List<OpeningChoice> openings;
  final List<DefenceChoice> defences;
  final List<ConventionChoice> conventions;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      PanelSection(
        first: true,
        children: [
          Field(
            label: 'Odzywka',
            hint: 'Na przykład 1NT, 2h, x albo pas. Sama wysokość (3) albo sam kolor (nt) pasuje do całej rodziny.',
            child: TextBox(
              value: value.bid,
              placeholder: '1NT',
              onChanged: (text) => onChanged(value.copyWith(bid: text)),
            ),
          ),
        ],
      ),
      PanelSection(
        children: [
          Field(
            label: 'Otwarcie',
            hint: 'Licytacja zaczyna się od tego otwarcia, niezależnie od tego, która para otwiera.',
            child: OpeningPicker(
              value: value.opening,
              openings: openings,
              noneLabel: 'Dowolne otwarcie',
              onChanged: (opening) => onChanged(value.copyWith(opening: opening)),
            ),
          ),
          Field(
            label: 'Obrona',
            hint: 'Ktoś przy stole, z dowolnej pary, broni się tą odzywką po otwarciu przeciwników.',
            child: DefencePicker(
              value: value.defence,
              defences: defences,
              noneLabel: 'Dowolna obrona',
              onChanged: (defence) => onChanged(value.copyWith(defence: defence)),
            ),
          ),
          Field(
            label: 'Konwencja',
            hint: 'Ktoś przy stole, z dowolnej pary, licytuje tę konwencję.',
            child: ConventionPicker(
              value: value.convention,
              conventions: conventions,
              noneLabel: 'Dowolna konwencja',
              onChanged: (convention) => onChanged(value.copyWith(convention: convention)),
            ),
          ),
        ],
      ),
      PanelSection(
        children: [
          for (final side in SideFilter.values)
            CheckRow(
              radio: true,
              value: value.side == side,
              label: side.label,
              onChanged: (_) => onChanged(value.copyWith(side: side)),
            ),
        ],
      ),
      PanelSection(
        children: [
          for (final game in GameFilter.values)
            CheckRow(
              value: value.games.contains(game),
              label: game.label,
              onChanged: (on) => onChanged(value.copyWith(games: on ? [...value.games, game] : value.games.where((candidate) => candidate != game).toList())),
            ),
        ],
      ),
    ],
  );
}

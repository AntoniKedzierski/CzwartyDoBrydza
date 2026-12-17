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
import '../bidding/model.dart';
import '../simulation/deal_result.dart';
import 'choices.dart';
import 'pickers.dart';
import 'table_widgets.dart';

const _roleLabels = {'Opener': 'Otwierający', 'Responder': 'Odpowiadający'};
const _conventionRoleLabels = {'Opener': 'Zgłaszasz konwencję', 'Responder': 'Odpowiadasz na konwencję'};
const _defenceRoleLabels = {'Opener': 'Bronisz się', 'Responder': 'Odpowiadasz na obronę partnera'};

/// Ustawienie ćwiczenia i granie go to dwie różne roboty, więc dwa różne ekrany: ustawienia odpowiada się raz i znikają.
class PracticePage extends StatefulWidget {
  const PracticePage({super.key});

  static const routeName = '/tools/practice';

  @override
  State<PracticePage> createState() => _PracticePageState();
}

class _PracticePageState extends State<PracticePage> {
  List<BiddingSystemSummary> _systems = const [];
  String _systemId = '';
  EditableSystem? _tree;
  String _seed = '';
  String _openingNodeId = '';
  String _defenceNodeId = '';
  String _convention = '';
  String _role = 'Opener';
  String _meanings = 'summary';
  bool _checkBids = false;

  bool _playing = false;
  int _dealNumber = 0;
  PracticeState? _table;
  PracticeHint? _hint;

  bool _busy = false;
  bool _searching = false;
  String? _practised;
  String? _error;

  List<OpeningChoice> _openings = const [];
  List<DefenceChoice> _defences = const [];
  List<ConventionChoice> _conventions = const [];

  String? get _conventionLabel => _conventions.where((choice) => choice.key == _convention).firstOrNull?.label;
  String? get _defenceLabel => _defences.where((choice) => choice.nodeId == _defenceNodeId).firstOrNull?.label;

  @override
  void initState() {
    super.initState();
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

  /// Otwarcia do ćwiczenia biorą się z drzewa systemu, więc jest pobierane w całości, gdy tylko system zostanie wybrany.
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
                _tree = tree;
                _openings = openingChoices(tree);
                _defences = defenceChoices(tree);
                _conventions = conventionChoices(tree);
              });
            }
          },
          onError: (Object reason) {
            if (mounted) {
              setState(() {
                _error = describeError(reason);
                _tree = null;
              });
            }
          },
        );
  }

  Future<void> _run(Future<void> Function() operation) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await operation();
    } catch (reason) {
      if (mounted) {
        setState(() => _error = describeError(reason));
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _searching = false;
        });
      }
    }
  }

  /// Rozdanie numer `index` sesji, który decyduje też, kto rozdaje: N, E, S i W po kolei.
  Future<void> _deal(int index) => _run(() async {
    final conventionLabel = _conventionLabel;
    final defenceLabel = _defenceLabel;
    setState(() {
      _hint = null;
      _searching = conventionLabel != null || defenceLabel != null;
    });
    final table = await context.read<Api>().startPractice({
      'systemId': _systemId,
      'dealIndex': index,
      'seed': _seed.trim().isEmpty ? null : _seed.trim(),
      'openingNodeId': _openingNodeId.isEmpty ? null : _openingNodeId,
      'role': _role,
      'checkBids': _checkBids,
      'convention': conventionLabel,
      'defenceNodeId': _defenceNodeId.isEmpty ? null : _defenceNodeId,
    });
    if (mounted) {
      setState(() {
        _table = table;
        final parts = [if (defenceLabel != null) 'obrona: $defenceLabel', if (conventionLabel != null) 'konwencja: $conventionLabel'];
        _practised = parts.isEmpty ? null : parts.join(' · ');
        _dealNumber = index + 1;
      });
    }
  });

  void _start() {
    if (_systemId.isEmpty) {
      setState(() => _error = 'Wybierz system licytacyjny.');
      return;
    }
    setState(() => _playing = true);
    _deal(0);
  }

  Future<void> _bid(BoxBid chosen) => _run(() async {
    final table = _table;
    if (table == null) {
      return;
    }
    // Podpowiedź odpowiadała na kolejkę, która właśnie minęła, więc odchodzi razem z nią.
    setState(() => _hint = null);
    final next = await context.read<Api>().practiceBid({'state': table.state, 'type': chosen.type, 'color': chosen.color, 'value': chosen.value});
    if (mounted) {
      setState(() => _table = next);
    }
  });

  Future<void> _askHint() => _run(() async {
    final table = _table;
    if (table != null) {
      final hint = await context.read<Api>().practiceHint(table.state);
      if (mounted) {
        setState(() => _hint = hint);
      }
    }
  });

  @override
  Widget build(BuildContext context) {
    final table = _table;
    final playing = _playing && table != null;

    return AppScaffold(
      title: 'Ćwiczenie z botami',
      body: Column(
        children: [
          if (playing)
            ToolBar(
              busy: _busy,
              status: _busy ? (_searching ? 'Szukam rozdania…' : 'Licytują boty…') : null,
              error: _error,
              onDismissMessage: () => setState(() => _error = null),
              commands: [
                // Rozdanie na żądanie, skończone czy nie: ręka, której nikt nie chce licytować, to powód, żeby iść dalej.
                ToolCommand(
                  label: 'Następne',
                  icon: AppIcon.cards,
                  variant: ButtonVariant.primary,
                  keep: Keep.longer,
                  onPressed: _busy ? null : () => _deal(_dealNumber),
                ),
                ToolCommand(label: 'Ustawienia', icon: AppIcon.settings, onPressed: () => setState(() => _playing = false)),
                ToolCommand(label: 'Zakończ', icon: AppIcon.close, onPressed: goHome),
              ],
            )
          else if (_error != null)
            StatusStrip(text: _error!, error: true, onDismiss: () => setState(() => _error = null)),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(Space.s4),
              children: [
                if (!_playing) _setup(),
                // Tylko pierwsze rozdanie sesji może się nie udać przy pustym stole - i wtedy nie ma też paska, którym wyjść.
                if (_playing && table == null)
                  _busy
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(Space.s5),
                            child: Column(
                              children: [
                                const Spinner(size: 28),
                                const SizedBox(height: Space.s3),
                                Text(
                                  _searching ? 'Szukam rozdania, w którym padnie to, co ćwiczysz…' : 'Rozdaję…',
                                  style: const TextStyle(color: AppColors.textMuted),
                                ),
                              ],
                            ),
                          ),
                        )
                      : Column(
                          children: [
                            Text(
                              _error ?? 'Nie udało się rozdać.',
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: AppColors.textMuted),
                            ),
                            const SizedBox(height: Space.s3),
                            AppButton(label: 'Ustawienia', icon: AppIcon.settings, onPressed: () => setState(() => _playing = false)),
                          ],
                        ),
                if (playing) ..._playingView(table),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _playingView(PracticeState table) {
    final finished = table.finished;
    final result = table.result;
    // W trakcie licytacji warto czytać tylko ostatni błąd; podsumowanie zbiera wszystkie.
    final warnings = finished ? table.warnings : (table.warnings.isEmpty ? <PracticeWarning>[] : [table.warnings.last]);

    return [
      if (warnings.isNotEmpty) ...[BidWarnings(warnings: warnings), const SizedBox(height: Space.s3)],
      if (finished && result != null)
        DealResultCard(key: ValueKey(_dealNumber), deal: result)
      else
        LiveTable(
          key: ValueKey(_dealNumber),
          title: 'Rozdanie $_dealNumber',
          meta: 'Rozdaje ${table.dealer} · po partii ${vulnerabilityLabel(table.vulnerability)}${_practised == null ? '' : ' · $_practised'}',
          hand: table.playerHand,
          legal: table.legal,
          boxDisabled: !table.playerToBid || _busy,
          onBid: _bid,
          bidding: table.bidding,
          dealer: table.dealer,
          explain: _meanings == 'immediate',
          awaiting: table.playerToBid ? table.player : null,
          error: table.error,
          hintAllowed: true,
          onHint: table.playerToBid && !_busy ? _askHint : null,
          hint: _hint,
        ),
    ];
  }

  Widget _setup() {
    final conventionLabel = _conventionLabel;
    final defenceLabel = _defenceLabel;
    final roleLabels = conventionLabel != null ? _conventionRoleLabels : (defenceLabel != null ? _defenceRoleLabels : _roleLabels);

    return SetupCard(
      title: 'Co ćwiczymy?',
      children: [
        Field(
          label: 'System licytacyjny',
          // Inny system to inne drzewo, więc nic z tego, co ćwiczone, nie przeżywa zmiany.
          child: SystemPicker(systems: _systems, systemId: _systemId, onChanged: _chooseSystem),
        ),
        Field(
          label: 'Ćwiczone otwarcie',
          hint: 'Dostaniesz karty, którymi da się to otworzyć. Puste - rozdania bez żadnych warunków.',
          // Licytacja ma albo nasze otwarcie, albo obronę przeciw ich otwarciu - wybór jednego zdejmuje drugie.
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
          hint: 'Przeciwnicy otwierają, a boty licytują całe rozdania, aż ktoś z waszej pary obroni się tą odzywką - to rozdanie dostajesz. Wybranie obrony zdejmuje ćwiczone otwarcie.',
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
          hint: 'Boty licytują całe rozdania, aż któryś użyje tej konwencji - to rozdanie dostajesz. Z wybranym otwarciem albo obroną konwencja musi paść po nich. Rzadkie konwencje szuka się dłużej.',
          child: ConventionPicker(value: _convention, conventions: _conventions, onChanged: (key) => setState(() => _convention = key)),
        ),
        Field(
          label: 'Siadasz jako',
          hint: conventionLabel != null
              ? 'Zgłaszasz konwencję albo odpowiadasz partnerowi, który jej użyje.'
              : (defenceLabel != null
                    ? 'Bronisz się sam albo odpowiadasz partnerowi, który się obroni.'
                    : 'Przy odpowiadaniu warunki dostaje partner, a ty dowolne karty.'),
          child: ComboBox<String>(
            title: 'Siadasz jako',
            value: _role,
            enabled: _openingNodeId.isNotEmpty || conventionLabel != null || defenceLabel != null,
            options: [for (final role in _roleLabels.keys) ComboOption(value: role, label: roleLabels[role]!)],
            onChanged: (role) => setState(() => _role = role),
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
          hint: 'Nazwane ziarno powtarza te same rozdania, rozdanie po rozdaniu.',
          child: TextBox(value: _seed, placeholder: 'Losowe…', onChanged: (value) => _seed = value),
        ),
        CheckRow(
          value: _checkBids,
          label: 'Sprawdzaj moje odzywki',
          onChanged: (value) => setState(() => _checkBids = value),
          trailing: const HelpTip('Gdy zalicytujesz coś, czego twoja ręka nie potwierdza, dostaniesz informację co obiecałeś i co mówi system.'),
        ),
        Wrap(
          spacing: Space.s2,
          runSpacing: Space.s2,
          children: [
            AppButton(
              label: _table == null ? 'Zaczynamy' : 'Zacznij od nowa',
              icon: AppIcon.play,
              variant: ButtonVariant.primary,
              onPressed: _busy || _systemId.isEmpty ? null : _start,
            ),
            if (_table != null) AppButton(label: 'Wróć do rozdania', icon: AppIcon.back, onPressed: () => setState(() => _playing = true)),
          ],
        ),
        if (_tree == null && _systemId.isNotEmpty) const PanelNote('Wczytuję system…'),
      ],
    );
  }
}

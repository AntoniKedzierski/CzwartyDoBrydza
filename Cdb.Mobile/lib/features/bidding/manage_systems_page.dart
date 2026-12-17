import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api.dart';
import '../../core/api_client.dart';
import '../../core/models.dart';
import '../../core/session.dart';
import '../../shell/app_shell.dart';
import '../../shell/navigation.dart';
import '../../ui/controls.dart';
import '../../ui/icons.dart';
import '../../ui/theme.dart';
import '../saved_deals/deal_pieces.dart';
import 'bidding_page.dart';
import 'rules.dart';

/// Własne systemy (dla administratora - systemy wzorcowe) i katalog wzorców do skopiowania.
class ManageSystemsPage extends StatefulWidget {
  const ManageSystemsPage({super.key});

  static const routeName = '/tools/bidding-browser/systems';

  @override
  State<ManageSystemsPage> createState() => _ManageSystemsPageState();
}

class _ManageSystemsPageState extends State<ManageSystemsPage> {
  List<BiddingSystemSummary> _systems = const [];
  List<BiddingSystemSummary> _seeds = const [];
  bool _loaded = false;
  bool _busy = false;
  String? _error;
  String? _notice;

  bool get _isAdmin => context.read<AuthController>().user?.isAdmin ?? false;

  @override
  void initState() {
    super.initState();
    _refresh().catchError((Object reason) {
      if (mounted) {
        setState(() => _error = describeError(reason));
      }
    });
  }

  /// Lista administratora już jest katalogiem wzorców, więc pobranie go drugi raz tylko podwoiłoby każdy wiersz.
  Future<void> _refresh() async {
    final api = context.read<Api>();
    final own = await api.listSystems();
    final available = _isAdmin ? const <BiddingSystemSummary>[] : await api.listSeedSystems();
    if (mounted) {
      setState(() {
        _systems = own;
        _seeds = available;
        _loaded = true;
      });
    }
  }

  Future<void> _run(Future<String?> Function() operation) async {
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    try {
      final message = await operation();
      await _refresh();
      if (mounted && message != null) {
        setState(() => _notice = message);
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

  Future<void> _rename(BiddingSystemSummary system) async {
    var name = system.name;
    final api = context.read<Api>();
    final confirmed = await showAppDialog<bool>(
      context,
      title: 'Zmień nazwę',
      builder: (_) => Field(
        label: 'Nazwa systemu',
        child: TextBox(value: name, autofocus: true, selectAllOnFocus: true, onChanged: (value) => name = value),
      ),
      actions: (dialogContext) => [
        AppButton(label: 'Anuluj', icon: AppIcon.close, onPressed: () => Navigator.of(dialogContext).pop(false)),
        AppButton(label: 'Zapisz', icon: AppIcon.check, variant: ButtonVariant.primary, onPressed: () => Navigator.of(dialogContext).pop(true)),
      ],
    );
    final trimmed = name.trim();
    if (confirmed != true || trimmed.isEmpty || trimmed == system.name) {
      return;
    }
    await _run(() async {
      await api.renameSystem(system.id, trimmed);
      return 'Zmieniono nazwę na „$trimmed”.';
    });
  }

  Future<void> _delete(BiddingSystemSummary system) async {
    final api = context.read<Api>();
    final sure = await confirm(
      context,
      title: system.isSeed ? 'Usunąć system wzorcowy?' : 'Usunąć system?',
      question: system.isSeed
          ? 'Usunąć seed „${system.name}”? Kopie użytkowników pozostaną, ale stracą powiązanie z nim.'
          : 'Usunąć system „${system.name}”? Tej operacji nie można cofnąć.',
      confirmLabel: 'Usuń',
      confirmIcon: AppIcon.trash,
      danger: true,
    );
    if (!sure) {
      return;
    }
    await _run(() async {
      await api.deleteSystem(system.id);
      return 'Usunięto „${system.name}”.';
    });
  }

  Future<void> _refork(BiddingSystemSummary system) async {
    final api = context.read<Api>();
    final sure = await confirm(
      context,
      title: 'Pobrać zmiany?',
      question: 'Pobrać nową wersję „${system.forkedFromName}”? Twoje zmiany w kopii „${system.name}” zostaną nadpisane.',
      confirmLabel: 'Pobierz zmiany',
      confirmIcon: AppIcon.download,
      danger: true,
    );
    if (!sure) {
      return;
    }
    await _run(() async {
      await api.refork(system.id);
      return 'Zaktualizowano „${system.name}” do bieżącej wersji wzorca.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final admin = _isAdmin;
    final api = context.read<Api>();

    return AppScaffold(
      title: admin ? 'Systemy wzorcowe' : 'Moje systemy',
      body: Column(
        children: [
          if (_error != null) StatusStrip(text: _error!, error: true, onDismiss: () => setState(() => _error = null)),
          if (_error == null && _notice != null) StatusStrip(text: _notice!, onDismiss: () => setState(() => _notice = null)),
          if (_busy) const LinearProgressIndicator(minHeight: 2),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                padding: const EdgeInsets.all(Space.s4),
                children: [
                  Text(
                    admin
                        ? 'Twoje systemy są systemami wzorcowymi (seed). Każdy nowy system, który utworzysz lub zaimportujesz, staje się seedem dostępnym dla wszystkich użytkowników.'
                        : 'Tutaj zarządzasz swoimi systemami. Systemy wzorcowe możesz skopiować do siebie i dowolnie zmieniać kopię.',
                    style: const TextStyle(fontSize: AppText.sm, color: AppColors.textMuted, height: 1.45),
                  ),
                  const SizedBox(height: Space.s4),
                  SectionTitle(admin ? 'Seedy' : 'Twoje systemy'),
                  const SizedBox(height: Space.s3),
                  if (_loaded && _systems.isEmpty)
                    PanelNote(
                      admin
                          ? 'Brak seedów. Zaimportuj system w edytorze systemów, aby go dodać.'
                          : 'Nie masz jeszcze żadnego systemu. Skopiuj system wzorcowy poniżej albo utwórz własny.',
                    ),
                  for (final system in _systems)
                    _SystemCard(
                      system: system,
                      actions: [
                        AppButton(
                          label: 'Otwórz',
                          icon: AppIcon.layers,
                          onPressed: _busy ? null : () => goTo(BiddingPage(systemId: system.id), BiddingPage.routeName),
                        ),
                        AppButton(label: 'Zmień nazwę', icon: AppIcon.pencil, onPressed: _busy ? null : () => _rename(system)),
                        if (system.seedUpdateAvailable)
                          AppButton(label: 'Pobierz zmiany', icon: AppIcon.download, onPressed: _busy ? null : () => _refork(system)),
                        AppButton(label: 'Usuń', icon: AppIcon.trash, variant: ButtonVariant.danger, onPressed: _busy ? null : () => _delete(system)),
                      ],
                    ),
                  if (!admin) ...[
                    const SizedBox(height: Space.s5),
                    const SectionTitle('Systemy wzorcowe'),
                    const SizedBox(height: Space.s3),
                    if (_loaded && _seeds.isEmpty) const PanelNote('Administrator nie udostępnił jeszcze żadnego systemu.'),
                    for (final seed in _seeds)
                      _SystemCard(
                        system: seed,
                        actions: [
                          AppButton(
                            label: 'Kopiuj do siebie',
                            icon: AppIcon.plus,
                            onPressed: _busy
                                ? null
                                : () => _run(() async {
                                    final fork = await api.forkSeed(seed.id);
                                    return 'Utworzono kopię „${fork.name}”.';
                                  }),
                          ),
                        ],
                      ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SystemCard extends StatelessWidget {
  const _SystemCard({required this.system, required this.actions});

  final BiddingSystemSummary system;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: Space.s3),
    child: AppCard(
      borderColor: system.seedUpdateAvailable ? AppColors.amberFlame : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            system.name,
            style: const TextStyle(fontSize: AppText.base, fontWeight: FontWeight.w700),
          ),
          if (system.forkedFromName != null)
            Text(
              'kopia „${system.forkedFromName}”',
              style: const TextStyle(fontSize: AppText.xs, color: AppColors.textMuted),
            ),
          if (system.seedUpdateAvailable)
            const Text(
              'system wzorcowy się zmienił',
              style: TextStyle(fontSize: AppText.xs, color: AppColors.amberFlame),
            ),
          const SizedBox(height: Space.s1),
          Text(
            '${inflect(system.bidCount, 'odzywka', 'odzywki', 'odzywek')} · zmiana ${formatDateTime(DateTime.tryParse(system.modifiedUtc)?.toLocal())}',
            style: const TextStyle(fontSize: AppText.xs, color: AppColors.textMuted),
          ),
          const SizedBox(height: Space.s3),
          Wrap(spacing: Space.s2, runSpacing: Space.s2, children: actions),
        ],
      ),
    ),
  );
}

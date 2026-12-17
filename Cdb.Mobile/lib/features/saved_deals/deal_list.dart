import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api.dart';
import '../../core/api_client.dart';
import '../../core/models.dart';
import '../../ui/controls.dart';
import '../../ui/icons.dart';
import '../../ui/theme.dart';
import '../../ui/toolbar.dart';
import 'deal_pieces.dart';

/// Która lista: własne rozdania, udostępnione mi, albo wybór rozdania w analizie, który czyta z obu.
enum DealListMode { mine, shared, picker }

class _Row {
  const _Row({required this.key, required this.deal, this.extra, this.shared});

  final String key;
  final SavedDealSummary deal;
  final String? extra;
  final SharedDealSummary? shared;
}

/// Lista rozdań: pasek z filtrami i sortowaniem, wiersze, pager. Lista jest odpowiedzią serwera i niczym więcej - każda kontrolka
/// zmienia pytanie i pytanie zadaje się od nowa, więc pager, filtry i kolejność nigdy się nie rozjeżdżają.
class DealList extends StatefulWidget {
  const DealList({super.key, required this.mode, required this.onOpen, this.onReplay});

  final DealListMode mode;

  /// Otwiera rozdanie - w analizie, ze wszystkimi kartami.
  final void Function(String dealId) onOpen;

  /// Tylko w wyborze rozdania: otwiera je w trybie powtórki, z samymi swoimi kartami.
  final void Function(String dealId)? onReplay;

  @override
  State<DealList> createState() => _DealListState();
}

class _DealListState extends State<DealList> {
  late DealSource _source = widget.mode == DealListMode.shared ? DealSource.shared : DealSource.mine;
  late SavedDealFilters _filters = SavedDealFilters(sharedBy: widget.mode == DealListMode.shared ? '' : null);
  bool _oldestFirst = false;
  int _pageSize = 50;
  int _page = 1;

  List<_Row>? _rows;
  int _total = 0;
  int _answered = 1;
  bool _busy = false;
  String? _error;
  int _request = 0;
  final _debounce = Debouncer(const Duration(milliseconds: 250));

  @override
  void initState() {
    super.initState();
    _ask();
  }

  @override
  void dispose() {
    _debounce.dispose();
    super.dispose();
  }

  Future<void> _ask() async {
    final request = ++_request;
    final api = context.read<Api>();
    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      if (_source == DealSource.mine) {
        final page = await api.listSavedDeals(contract: _filters.contract, tags: _filters.tags, oldestFirst: _oldestFirst, page: _page, pageSize: _pageSize);
        if (request == _request && mounted) {
          setState(() {
            _rows = [for (final deal in page.deals) _Row(key: deal.id, deal: deal)];
            _total = page.total;
            _answered = page.page;
          });
        }
      } else {
        final page = await api.listSharedDeals(
          contract: _filters.contract,
          tags: _filters.tags,
          sharedBy: _filters.sharedBy ?? '',
          oldestFirst: _oldestFirst,
          page: _page,
          pageSize: _pageSize,
        );
        if (request == _request && mounted) {
          setState(() {
            _rows = [
              // Lista udostępnionych jest uporządkowana według chwili udostępnienia, więc tę datę wiersz podaje.
              for (final shared in page.deals)
                _Row(key: shared.shareId, deal: shared.deal, shared: shared, extra: ' · udostępnił(a) ${shared.sharedBy}, ${formatDate(shared.sharedUtc)}'),
            ];
            _total = page.total;
            _answered = page.page;
          });
        }
      }
    } catch (reason) {
      if (request == _request && mounted) {
        setState(() => _error = describeError(reason));
      }
    } finally {
      if (request == _request && mounted) {
        setState(() => _busy = false);
      }
    }
  }

  /// Węższe pytanie zaczyna od własnej pierwszej strony. Wpisane filtry pyta się, kiedy pisanie ustanie.
  void _narrow(VoidCallback change, {bool typed = false}) {
    setState(() {
      change();
      _page = 1;
    });
    if (typed) {
      _debounce(_ask);
    } else {
      _ask();
    }
  }

  List<String> get _known => ({for (final row in _rows ?? const <_Row>[]) ...row.deal.tags}.toList()..sort());

  Future<void> _edit(SavedDealSummary deal) => DealDetailsDialog.show(
    context,
    title: 'Edytuj zapisane rozdanie',
    name: deal.name,
    tags: deal.tags.join(' '),
    comment: deal.comment ?? '',
    submitLabel: 'Zapisz',
    onSubmit: (name, tags, comment) async {
      await context.read<Api>().updateSavedDeal(deal.id, {'name': name, 'tags': tags, 'comment': comment.isEmpty ? null : comment});
      await _ask();
    },
  );

  Future<void> _remove(SavedDealSummary deal) async {
    final api = context.read<Api>();
    final sure = await confirm(
      context,
      title: 'Usunąć rozdanie?',
      question: '„${deal.name}” zniknie razem z komentarzem, tagami i każdym udostępnieniem. Tego nie da się cofnąć.',
      confirmLabel: 'Usuń',
      confirmIcon: AppIcon.trash,
      danger: true,
    );
    if (!sure) {
      return;
    }
    await guarded(
      () async {
        await api.deleteSavedDeal(deal.id);
        await _ask();
      },
      setBusy: (busy) => mounted ? setState(() => _busy = busy) : null,
      setError: (error) => mounted ? setState(() => _error = error) : null,
      describe: describeError,
    );
  }

  Future<void> _drop(SharedDealSummary shared) async {
    final api = context.read<Api>();
    final sure = await confirm(
      context,
      title: 'Zrezygnować z rozdania?',
      question: '„${shared.deal.name}” zniknie z twojej listy. U ${shared.sharedBy} zostaje - to jego rozdanie.',
      confirmLabel: 'Zrezygnuj',
      confirmIcon: AppIcon.trash,
      danger: true,
    );
    if (!sure) {
      return;
    }
    await guarded(
      () async {
        await api.removeSharedDeal(shared.shareId);
        await _ask();
      },
      setBusy: (busy) => mounted ? setState(() => _busy = busy) : null,
      setError: (error) => mounted ? setState(() => _error = error) : null,
      describe: describeError,
    );
  }

  List<Widget> _actions(_Row row) => switch (widget.mode) {
    DealListMode.mine => [
      rowAction('Edytuj nazwę, tagi i komentarz', AppIcon.pencil, () => _edit(row.deal)),
      rowAction('Udostępnij znajomym', AppIcon.share, () => ShareDealDialog.show(context, row.deal)),
      rowAction('Usuń zapisane rozdanie', AppIcon.trash, () => _remove(row.deal), danger: true),
    ],
    DealListMode.shared => [rowAction('Zrezygnuj z tego udostępnienia', AppIcon.trash, () => _drop(row.shared!), danger: true)],
    DealListMode.picker => [rowAction('Rozegraj licytację od nowa - widzisz tylko swoje karty', AppIcon.play, () => widget.onReplay?.call(row.deal.id))],
  };

  String _emptyText() {
    if (_filters.narrowed) {
      return switch (widget.mode) {
        DealListMode.mine => 'Żadne zapisane rozdanie nie pasuje do tych warunków.',
        DealListMode.shared => 'Żadne udostępnione rozdanie nie pasuje do tych warunków.',
        DealListMode.picker => 'Żadne rozdanie nie pasuje do tych warunków.',
      };
    }
    return _source == DealSource.mine
        ? 'Nie masz jeszcze zapisanych rozdań. Zapisuje się je dyskietką na karcie rozdania - w symulacji albo w ćwiczeniu.'
        : 'Nikt nie udostępnił ci jeszcze żadnego rozdania.';
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    final pages = (_total / _pageSize).ceil().clamp(1, 1 << 30);

    return Column(
      children: [
        ToolBar(
          busy: _busy,
          status: rows == null ? (_busy ? 'Szukam…' : null) : '$_total ${dealWord(_total)}',
          error: _error,
          onDismissMessage: () => setState(() => _error = null),
          commands: [
            dealFilterCommand(
              context,
              value: _filters,
              known: _known,
              onChanged: (value) => _narrow(() => _filters = value, typed: true),
              source: widget.mode == DealListMode.picker ? _source : null,
              onSource: widget.mode == DealListMode.picker
                  ? (source) => _narrow(() {
                      _source = source;
                      _filters = SavedDealFilters(contract: _filters.contract, tags: _filters.tags, sharedBy: source == DealSource.shared ? '' : null);
                    })
                  : null,
            ),
            dealSortCommand(
              context,
              oldestFirst: _oldestFirst,
              onOldestFirst: (value) => _narrow(() => _oldestFirst = value),
              pageSize: _pageSize,
              onPageSize: (value) => _narrow(() => _pageSize = value),
            ),
          ],
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _ask,
            child: ListView(
              padding: const EdgeInsets.all(Space.s4),
              children: [
                if (widget.mode == DealListMode.picker)
                  const Padding(
                    padding: EdgeInsets.only(bottom: Space.s3),
                    child: Text(
                      'Stuknij rozdanie, żeby obejrzeć je ze wszystkimi kartami. Strzałką otworzysz je w trybie replay: widzisz wtedy tylko swoje karty i licytujesz je od nowa.',
                      style: TextStyle(fontSize: AppText.sm, color: AppColors.textMuted, height: 1.45),
                    ),
                  ),
                if (rows != null && rows.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: Space.s5),
                    child: Text(
                      _emptyText(),
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppColors.textMuted, fontSize: AppText.base),
                    ),
                  ),
                for (final row in rows ?? const <_Row>[])
                  Padding(
                    key: ValueKey(row.key),
                    padding: const EdgeInsets.only(bottom: Space.s3),
                    child: DealRow(deal: row.deal, extra: row.extra, actions: _actions(row), onOpen: () => widget.onOpen(row.deal.id)),
                  ),
                Pager(
                  page: _answered,
                  pages: pages,
                  busy: _busy,
                  onPage: (page) {
                    setState(() => _page = page);
                    _ask();
                  },
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

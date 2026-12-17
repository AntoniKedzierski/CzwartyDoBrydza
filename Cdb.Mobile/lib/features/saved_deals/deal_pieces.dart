import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api.dart';
import '../../core/api_client.dart';
import '../../core/models.dart';
import '../../ui/bridge.dart';
import '../../ui/controls.dart';
import '../../ui/icons.dart';
import '../../ui/theme.dart';
import '../../ui/toolbar.dart';

/// Części list zapisanych rozdań - wspólne dla własnych, udostępnionych i wyboru rozdania w analizie. Druga lista napisana od
/// nowa rozjechałaby się z tamtymi dwiema tego dnia, w którym ktoś dołoży trzeci filtr.

const pageSizes = [25, 50, 100, 200];

class SavedDealFilters {
  const SavedDealFilters({this.contract = '', this.tags = '', this.sharedBy});

  final String contract;
  final String tags;

  /// Tylko lista rozdań udostępnionych przez innych go ma.
  final String? sharedBy;

  int get activeCount => [contract, tags, sharedBy ?? ''].where((field) => field.trim().isNotEmpty).length;

  bool get narrowed => activeCount > 0;

  SavedDealFilters copyWith({String? contract, String? tags, String? sharedBy}) =>
      SavedDealFilters(contract: contract ?? this.contract, tags: tags ?? this.tags, sharedBy: sharedBy ?? this.sharedBy);
}

enum DealSource {
  mine('Moje rozdania'),
  shared('Udostępnione mi');

  const DealSource(this.label);

  final String label;
}

/// „rozdanie", „rozdania" albo „rozdań" - zależnie od liczby.
String dealWord(int count) {
  if (count == 1) {
    return 'rozdanie';
  }
  final tens = count % 100;
  final units = count % 10;
  return units >= 2 && units <= 4 && (tens < 12 || tens > 14) ? 'rozdania' : 'rozdań';
}

/// Słowo, które właśnie jest pisane - wszystko po ostatnim separatorze. Tylko przy nim podpowiedź może pomóc.
String lastTagWord(String tags) {
  final separator = [tags.lastIndexOf(' '), tags.lastIndexOf(','), tags.lastIndexOf(';')].reduce((left, right) => left > right ? left : right);
  return tags.substring(separator + 1);
}

/// Podpowiedzi tagów do pisanego słowa: pięć, od najczęściej używanego.
List<String> tagSuggestions(String tags, List<String> known) {
  final typed = lastTagWord(tags).toLowerCase();
  if (typed.isEmpty) {
    return const [];
  }
  final chosen = tags.toLowerCase().split(RegExp(r'[\s,;]+')).where((tag) => tag.isNotEmpty).toSet();
  return known.where((tag) => tag.startsWith(typed) && !chosen.contains(tag)).take(5).toList();
}

String completeTag(String tags, String tag) => '${tags.substring(0, tags.length - lastTagWord(tags).length)}$tag ';

/// Pole tagów z podpowiedziami pod spodem - jedno dla filtra i dla okna zapisu.
class TagField extends StatelessWidget {
  const TagField({super.key, required this.value, required this.known, required this.onChanged, this.enabled = true});

  final String value;
  final List<String> known;
  final ValueChanged<String> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final suggestions = tagSuggestions(value, known);
    return Field(
      label: 'Tagi',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextBox(value: value, placeholder: 'wtrącenie', enabled: enabled, onChanged: onChanged),
          if (suggestions.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: Space.s2),
              child: Wrap(
                spacing: Space.s2,
                runSpacing: Space.s2,
                children: [
                  for (final tag in suggestions)
                    AppButton(label: tag, icon: AppIcon.plus, size: ButtonSize.small, onPressed: () => onChanged(completeTag(value, tag))),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Komenda „Filtry" paska listy rozdań: arkusz z kontraktem, tagami i (dla udostępnionych) nazwą udostępniającego.
ToolCommand dealFilterCommand(
  BuildContext context, {
  required SavedDealFilters value,
  required List<String> known,
  required ValueChanged<SavedDealFilters> onChanged,
  DealSource? source,
  ValueChanged<DealSource>? onSource,
}) {
  return ToolCommand(
    label: 'Filtry',
    icon: AppIcon.filter,
    badges: [if (value.activeCount > 0) CountBadge(value.activeCount)],
    onPressed: () => showPanelSheet<void>(
      context,
      title: 'FILTRY',
      builder: (_) => _DealFilterSheet(initial: value, known: known, onChanged: onChanged, source: source, onSource: onSource),
    ),
  );
}

class _DealFilterSheet extends StatefulWidget {
  const _DealFilterSheet({required this.initial, required this.known, required this.onChanged, this.source, this.onSource});

  final SavedDealFilters initial;
  final List<String> known;
  final ValueChanged<SavedDealFilters> onChanged;
  final DealSource? source;
  final ValueChanged<DealSource>? onSource;

  @override
  State<_DealFilterSheet> createState() => _DealFilterSheetState();
}

class _DealFilterSheetState extends State<_DealFilterSheet> {
  late SavedDealFilters _value = widget.initial;
  late DealSource? _source = widget.source;

  void _change(SavedDealFilters next) {
    setState(() => _value = next);
    widget.onChanged(next);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (_source != null && widget.onSource != null)
        PanelSection(
          first: true,
          children: [
            Field(
              label: 'Lista',
              child: ComboBox<DealSource>(
                title: 'Lista',
                value: _source!,
                options: [for (final source in DealSource.values) ComboOption(value: source, label: source.label)],
                onChanged: (source) {
                  // Druga lista pyta o jedno pole więcej, więc pole przychodzi razem ze zmianą listy i razem z nią znika.
                  setState(() {
                    _source = source;
                    _value = SavedDealFilters(contract: _value.contract, tags: _value.tags, sharedBy: source == DealSource.shared ? '' : null);
                  });
                  widget.onSource!(source);
                },
              ),
            ),
          ],
        ),
      PanelSection(
        first: _source == null,
        children: [
          Field(
            label: 'Kontrakt',
            hint: 'Poziom, kolor albo jedno i drugie: NT, 1S, 1d. Kilka warunków oddziel przecinkiem.',
            child: TextBox(
              value: _value.contract,
              placeholder: '3NT',
              onChanged: (text) => _change(_value.copyWith(contract: text)),
            ),
          ),
        ],
      ),
      PanelSection(
        children: [
          TagField(
            value: _value.tags,
            known: widget.known,
            onChanged: (text) => _change(_value.copyWith(tags: text)),
          ),
        ],
      ),
      if (_value.sharedBy != null)
        PanelSection(
          children: [
            Field(
              label: 'Udostępnione przez',
              child: TextBox(
                value: _value.sharedBy!,
                placeholder: 'nazwa',
                onChanged: (text) => _change(_value.copyWith(sharedBy: text)),
              ),
            ),
          ],
        ),
    ],
  );
}

/// Kolejność listy i ile jej widać naraz.
ToolCommand dealSortCommand(
  BuildContext context, {
  required bool oldestFirst,
  required ValueChanged<bool> onOldestFirst,
  required int pageSize,
  required ValueChanged<int> onPageSize,
}) {
  return ToolCommand(
    label: 'Sortowanie',
    icon: AppIcon.sort,
    onPressed: () => showPanelSheet<void>(
      context,
      title: 'SORTOWANIE',
      builder: (_) => _DealSortSheet(oldestFirst: oldestFirst, onOldestFirst: onOldestFirst, pageSize: pageSize, onPageSize: onPageSize),
    ),
  );
}

class _DealSortSheet extends StatefulWidget {
  const _DealSortSheet({required this.oldestFirst, required this.onOldestFirst, required this.pageSize, required this.onPageSize});

  final bool oldestFirst;
  final ValueChanged<bool> onOldestFirst;
  final int pageSize;
  final ValueChanged<int> onPageSize;

  @override
  State<_DealSortSheet> createState() => _DealSortSheetState();
}

class _DealSortSheetState extends State<_DealSortSheet> {
  late bool _oldest = widget.oldestFirst;
  late int _size = widget.pageSize;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      PanelSection(
        first: true,
        children: [
          for (final (oldest, label) in [(false, 'Najnowsze pierwsze'), (true, 'Najstarsze pierwsze')])
            CheckRow(
              radio: true,
              value: _oldest == oldest,
              label: label,
              onChanged: (_) {
                setState(() => _oldest = oldest);
                widget.onOldestFirst(oldest);
              },
            ),
        ],
      ),
      PanelSection(
        children: [
          for (final size in pageSizes)
            CheckRow(
              radio: true,
              value: _size == size,
              label: '$size na stronie',
              onChanged: (_) {
                setState(() => _size = size);
                widget.onPageSize(size);
              },
            ),
        ],
      ),
    ],
  );
}

final _dateTime = DateFormat('dd.MM.yyyy, HH:mm');
final _date = DateFormat('dd.MM.yyyy');

String formatDateTime(DateTime? value) => value == null ? '—' : _dateTime.format(value);

String formatDate(DateTime? value) => value == null ? '—' : _date.format(value);

/// Jedno zapisane rozdanie: co zagrano, jak je nazwano i to, co lista pozwala z nim zrobić. Cały wiersz otwiera rozdanie;
/// komendy wiersza zatrzymują dotknięcie u siebie.
class DealRow extends StatelessWidget {
  const DealRow({super.key, required this.deal, required this.actions, this.extra, this.onOpen});

  final SavedDealSummary deal;
  final List<Widget> actions;
  final String? extra;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final played = deal.level != null && deal.color != null;

    return AppCard(
      onTap: onOpen,
      padding: const EdgeInsets.all(Space.s3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Pill(
            child: played
                ? BidText(color: deal.color, value: deal.level, fontSize: AppText.sm, textColor: AppColors.accent, bold: true)
                : Text(deal.contract, style: const TextStyle(color: AppColors.textMuted)),
          ),
          const SizedBox(width: Space.s3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  deal.name,
                  style: const TextStyle(fontSize: AppText.base, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(
                  '${formatDateTime(deal.savedUtc)} · rozdaje ${deal.dealer} · po partii ${vulnerabilityLabel(deal.vulnerability)}${extra ?? ''}',
                  style: const TextStyle(fontSize: AppText.xs, color: AppColors.textMuted),
                ),
                if (deal.tags.isNotEmpty) ...[
                  const SizedBox(height: Space.s2),
                  Wrap(
                    spacing: Space.s1,
                    runSpacing: Space.s1,
                    children: [
                      for (final tag in deal.tags)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(color: AppColors.surfaceHover, borderRadius: BorderRadius.circular(999)),
                          child: Text(
                            tag,
                            style: const TextStyle(fontSize: AppText.xs, color: AppColors.textMuted),
                          ),
                        ),
                    ],
                  ),
                ],
                if ((deal.comment ?? '').isNotEmpty) ...[
                  const SizedBox(height: Space.s2),
                  Text(
                    deal.comment!,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: AppText.sm, height: 1.4),
                  ),
                ],
                if (actions.isNotEmpty) ...[const SizedBox(height: Space.s2), Wrap(spacing: Space.s2, children: actions)],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Komenda wiersza listy: sama ikonka, nazwa w dymku i dla czytnika ekranu.
Widget rowAction(String label, AppIcon icon, VoidCallback onPressed, {bool danger = false}) =>
    AppButton(label: label, icon: icon, iconOnly: true, variant: danger ? ButtonVariant.danger : ButtonVariant.standard, onPressed: onPressed);

/// To, co w zapisanym rozdaniu wie tylko użytkownik: nazwa, tagi, komentarz. Jedno okno na zapis i na edycję - zadają te same
/// trzy pytania, a dwie kopie byłyby dwoma miejscami, w których pole tagów zaczyna się zachowywać inaczej.
class DealDetailsDialog extends StatefulWidget {
  const DealDetailsDialog({
    super.key,
    required this.title,
    required this.initialName,
    required this.initialTags,
    required this.initialComment,
    required this.submitLabel,
    required this.onSubmit,
    this.extraLabel,
    this.extraIcon,
    this.onExtra,
  });

  final String title;
  final String initialName;
  final String initialTags;
  final String initialComment;
  final String submitLabel;
  final Future<void> Function(String name, String tags, String comment) onSubmit;
  final String? extraLabel;
  final AppIcon? extraIcon;
  final Future<void> Function(String name, String tags, String comment)? onExtra;

  static Future<void> show(
    BuildContext context, {
    required String title,
    required String name,
    required String tags,
    required String comment,
    required String submitLabel,
    required Future<void> Function(String name, String tags, String comment) onSubmit,
    String? extraLabel,
    AppIcon? extraIcon,
    Future<void> Function(String name, String tags, String comment)? onExtra,
  }) => showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => DealDetailsDialog(
      title: title,
      initialName: name,
      initialTags: tags,
      initialComment: comment,
      submitLabel: submitLabel,
      onSubmit: onSubmit,
      extraLabel: extraLabel,
      extraIcon: extraIcon,
      onExtra: onExtra,
    ),
  );

  @override
  State<DealDetailsDialog> createState() => _DealDetailsDialogState();
}

class _DealDetailsDialogState extends State<DealDetailsDialog> {
  late String _name = widget.initialName;
  late String _tags = widget.initialTags;
  late String _comment = widget.initialComment;
  List<String> _known = const [];
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    // Własne słowa kluczowe, pobierane raz przy otwarciu. Nigdy nie ma ich wiele, więc filtruje się tutaj.
    context.read<Api>().listMyDealTags().then((tags) {
      if (mounted) {
        setState(() => _known = tags);
      }
    }, onError: (_) {});
  }

  Future<void> _submit(Future<void> Function(String name, String tags, String comment) action) async {
    if (_name.trim().isEmpty) {
      setState(() => _error = 'Nazwij rozdanie, żeby dało się je później odnaleźć.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action(_name.trim(), _tags, _comment.trim());
      if (mounted) {
        Navigator.of(context).pop();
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

  @override
  Widget build(BuildContext context) => InPanel(
    child: AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: Space.s4, vertical: Space.s5),
      title: Text(
        widget.title,
        style: const TextStyle(fontSize: AppText.lg, fontWeight: FontWeight.w700),
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, minWidth: 280),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ...spaced([
                Field(
                  label: 'Nazwa',
                  child: TextBox(value: _name, autofocus: true, selectAllOnFocus: true, enabled: !_busy, onChanged: (value) => setState(() => _name = value)),
                ),
                TagField(value: _tags, known: _known, enabled: !_busy, onChanged: (value) => setState(() => _tags = value)),
                Field(
                  label: 'Komentarz',
                  child: TextBox(value: _comment, maxLines: 4, enabled: !_busy, onChanged: (value) => _comment = value),
                ),
              ], Space.s3),
              if (_error != null) ...[const SizedBox(height: Space.s3), PanelNote(_error!, error: true)],
            ],
          ),
        ),
      ),
      actions: [
        Wrap(
          alignment: WrapAlignment.end,
          spacing: Space.s2,
          runSpacing: Space.s2,
          children: [
            AppButton(label: 'Odrzuć', icon: AppIcon.close, onPressed: _busy ? null : () => Navigator.of(context).pop()),
            if (widget.onExtra != null)
              AppButton(
                label: _busy ? 'Zapisuję…' : widget.extraLabel!,
                icon: widget.extraIcon,
                onPressed: _busy || _name.trim().isEmpty ? null : () => _submit(widget.onExtra!),
              ),
            AppButton(
              label: _busy ? 'Zapisuję…' : widget.submitLabel,
              icon: AppIcon.check,
              variant: ButtonVariant.primary,
              onPressed: _busy || _name.trim().isEmpty ? null : () => _submit(widget.onSubmit),
            ),
          ],
        ),
      ],
    ),
  );
}

/// Komu udostępnić rozdanie. Okno otwiera się na tym, co już jest prawdą, i oddaje cały zbiór.
class ShareDealDialog extends StatefulWidget {
  const ShareDealDialog({super.key, required this.deal});

  final SavedDealSummary deal;

  static Future<void> show(BuildContext context, SavedDealSummary deal) => showDialog<void>(
    context: context,
    builder: (_) => ShareDealDialog(deal: deal),
  );

  @override
  State<ShareDealDialog> createState() => _ShareDealDialogState();
}

class _ShareDealDialogState extends State<ShareDealDialog> {
  List<FriendSummary> _friends = const [];
  Set<String> _chosen = {};
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final api = context.read<Api>();
    Future.wait([api.listFriends(), api.getDealShares(widget.deal.id)]).then(
      (results) {
        if (mounted) {
          setState(() {
            _friends = (results[0] as FriendsView).friends;
            _chosen = (results[1] as List<String>).toSet();
            _loading = false;
          });
        }
      },
      onError: (Object reason) {
        if (mounted) {
          setState(() {
            _error = describeError(reason);
            _loading = false;
          });
        }
      },
    );
  }

  Future<void> _share() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await context.read<Api>().setDealShares(widget.deal.id, _chosen.toList());
      if (mounted) {
        Navigator.of(context).pop();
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

  @override
  Widget build(BuildContext context) => InPanel(
    child: AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: Space.s4, vertical: Space.s5),
      title: const Text(
        'Komu udostępnić?',
        style: TextStyle(fontSize: AppText.lg, fontWeight: FontWeight.w700),
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, minWidth: 280),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('„${widget.deal.name}” zobaczą wybrani znajomi na swojej liście udostępnionych rozdań.', style: const TextStyle(fontSize: AppText.sm)),
              const SizedBox(height: Space.s3),
              if (_loading) const PanelNote('Wczytuję znajomych…'),
              if (!_loading && _friends.isEmpty) const PanelNote('Nie masz jeszcze znajomych. Zaproś kogoś w menu „Znajomi”.'),
              for (final friend in _friends)
                CheckRow(
                  value: _chosen.contains(friend.userId),
                  label: friend.name,
                  enabled: !_busy,
                  onChanged: (_) => setState(() {
                    if (!_chosen.remove(friend.userId)) {
                      _chosen.add(friend.userId);
                    }
                  }),
                ),
              if (_error != null) ...[const SizedBox(height: Space.s3), PanelNote(_error!, error: true)],
            ],
          ),
        ),
      ),
      actions: [
        Wrap(
          alignment: WrapAlignment.end,
          spacing: Space.s2,
          children: [
            AppButton(label: 'Odrzuć', icon: AppIcon.close, onPressed: _busy ? null : () => Navigator.of(context).pop()),
            AppButton(
              label: _busy ? 'Zapisuję…' : 'Udostępnij',
              icon: AppIcon.check,
              variant: ButtonVariant.primary,
              onPressed: _busy || _loading ? null : _share,
            ),
          ],
        ),
      ],
    ),
  );
}

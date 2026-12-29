import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api.dart';
import '../../core/api_client.dart';
import '../../core/models.dart';
import '../../core/session.dart';
import '../../shell/navigation.dart';
import '../../ui/controls.dart';
import '../../ui/icons.dart';
import '../../ui/theme.dart';
import '../../ui/toolbar.dart';
import '../practice/pickers.dart';
import 'editor.dart';
import 'model.dart';
import 'rules.dart';
import 'state.dart';
import 'tree_view.dart';

/// Poniżej tej szerokości drzewo i edytor przestają być dwoma panelami i stają się jednym ekranem: drzewo ma ekran, a edytor
/// przychodzi nad nie, kiedy się o niego poprosi.
const _narrowWidth = 900.0;

class ShortcutGroup {
  const ShortcutGroup(this.title, this.shortcuts);

  final String title;
  final List<(String, String)> shortcuts;
}

/// Każde polecenie klawiaturowe edytora, tak jak je pokazujemy. Co dokłada się do obsługi klawiszy, dokłada się i tutaj.
const shortcutGroups = [
  ShortcutGroup('Odzywki', [
    ('Ctrl + Shift + A', 'Dodaj odzywkę obok zaznaczonej'),
    ('Ctrl + Shift + D', 'Powiel zaznaczoną odzywkę'),
    ('Ctrl + Shift + F', 'Pokaż zaznaczoną odzywkę w drzewie'),
  ]),
  ShortcutGroup('Schowek', [
    ('Ctrl + C', 'Kopiuj odzywkę'),
    ('Ctrl + X', 'Wytnij odzywkę'),
    ('Ctrl + V', 'Wklej odzywkę'),
    ('Alt + C', 'Kopiuj same odzywki podrzędne'),
    ('Ctrl + Shift + X', 'Wytnij same odzywki podrzędne'),
  ]),
  ShortcutGroup('System', [('Ctrl + Shift + S', 'Zapisz'), ('Ctrl + Shift + V', 'Zapisz i sprawdź')]),
];

/// Drzewo odzywek, edytor jednej z nich, pasek komend i wynik walidacji - całe narzędzie do systemu.
///
/// Stoi w dwóch miejscach: jako własne narzędzie i jako lewa kolumna podzielonego widoku analizy. Tam system narzuca widok
/// (`imposedSystemId`), więc tutaj nie wybiera się innego.
class SystemWorkspace extends StatefulWidget {
  const SystemWorkspace({super.key, this.imposedSystemId, this.requestedSystemId, this.onDirtyChange});

  final String? imposedSystemId;

  /// System do otwarcia przy wejściu - z „Otwórz" w zarządzaniu systemami.
  final String? requestedSystemId;
  final ValueChanged<bool>? onDirtyChange;

  @override
  State<SystemWorkspace> createState() => _SystemWorkspaceState();
}

class _SystemWorkspaceState extends State<SystemWorkspace> {
  final _store = ValueNotifier<BrowserState>(BrowserState.initial());
  List<BiddingSystemSummary> _savedSystems = const [];
  bool _busy = false;
  String? _error;
  String? _notice;
  double _editorWidth = 460;
  int _conditionFocus = 0;
  int _revealKey = 0;
  bool _guarded = false;
  final _keyboard = FocusNode(debugLabel: 'bidding-browser');

  BrowserState get _state => _store.value;

  bool get _embedded => widget.imposedSystemId != null;

  @override
  void initState() {
    super.initState();
    _store.addListener(_changed);
    _refreshSystems().catchError((Object reason) {
      if (mounted) {
        setState(() => _error = describeError(reason));
      }
      return const <BiddingSystemSummary>[];
    });
    final opening = widget.imposedSystemId ?? widget.requestedSystemId;
    if (opening != null) {
      _run(() async => _load(opening));
    }
  }

  @override
  void dispose() {
    _store.removeListener(_changed);
    clearLeaveGuard(_confirmLeave);
    _store.dispose();
    _keyboard.dispose();
    super.dispose();
  }

  void _changed() {
    final dirty = _state.dirty;
    widget.onDirtyChange?.call(dirty);
    if (dirty && !_guarded) {
      setLeaveGuard(_confirmLeave);
    } else if (!dirty && _guarded) {
      clearLeaveGuard(_confirmLeave);
    }
    _guarded = dirty;
    setState(() {});
  }

  void _dispatch(BrowserState Function(BrowserState state) action) => _store.value = action(_state);

  Future<bool> _confirmLeave() async {
    if (!_state.dirty) {
      return true;
    }
    return confirm(
      context,
      title: 'Niezapisane zmiany',
      question: 'W tym systemie są zmiany, których nie zapisano na serwerze. Jeśli opuścisz ten widok, przepadną.',
      cancelLabel: 'Zostań',
      confirmLabel: 'Opuść bez zapisywania',
      confirmIcon: AppIcon.close,
      danger: true,
    );
  }

  Future<List<BiddingSystemSummary>> _refreshSystems() async {
    final systems = await context.read<Api>().listSystems();
    if (mounted) {
      setState(() => _savedSystems = systems);
    }
    return systems;
  }

  Future<void> _run(Future<void> Function() operation) async {
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    try {
      await operation();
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

  Future<void> _load(String id) async {
    final json = await context.read<Api>().getSystem(id);
    _dispatch((state) => state.loadSystem(normalizeSystem(json), id));
  }

  bool get _isAdmin => context.read<AuthController>().user?.isAdmin ?? false;

  BiddingSystemSummary? get _current => _savedSystems.where((system) => system.id == _state.systemId).firstOrNull;

  /// Sam zapis, wspólny dla „Zapisz" i „Zapisz i sprawdź". System bez id nigdy nie był zapisany, więc zapis go tworzy.
  Future<BiddingSystemSummary> _persist() async {
    final api = context.read<Api>();
    final state = _state;
    final summary = state.systemId == null
        ? await api.createSystem(state.system.systemName, state.system.toJson())
        : await api.saveSystem(state.systemId!, state.system.toJson());
    _dispatch((current) => current.markSaved(summary.id));
    await _refreshSystems();
    return summary;
  }

  Future<void> _save() {
    final admin = _isAdmin;
    return _run(() async {
      final created = _state.systemId == null;
      final summary = await _persist();
      setState(() => _notice = created && admin ? 'Zapisano „${summary.name}” jako system wzorcowy.' : 'Zapisano „${summary.name}”.');
    });
  }

  /// Jeden gest, jedna operacja: nieudany zapis nie może być mimo to sprawdzany.
  Future<void> _saveAndValidate() {
    final api = context.read<Api>();
    return _run(() async {
      final summary = await _persist();
      final issues = await api.validateSystem(_state.system.toJson());
      _dispatch((state) => state.setIssues(issues));
      setState(() => _notice = 'Zapisano „${summary.name}” i sprawdzono system.');
    });
  }

  Future<void> _validate() => _run(() async {
    final issues = await context.read<Api>().validateSystem(_state.system.toJson());
    _dispatch((state) => state.setIssues(issues));
  });

  Future<void> _loadSystem(String id) async {
    if (await _confirmLeave()) {
      await _run(() => _load(id));
    }
  }

  /// Nowy system pod nadaną nazwą. Nazwa jest ustalana tutaj i potem nie jest oferowana do zmiany.
  Future<void> _create(String name) async {
    final admin = _isAdmin;
    if (!await _confirmLeave()) {
      return;
    }
    _dispatch((state) => state.loadSystem(createEmptySystem(name), null));
    setState(
      () =>
          _notice = admin ? 'Nowy system „$name”. Zapisz, aby dodać go jako system wzorcowy.' : 'Nowy system „$name”. Zapisz, aby dodać go do swoich systemów.',
    );
  }

  /// Zaimportowane drzewo jest nowym systemem, dopóki nie zostanie zapisane - celowo przychodzi bez id.
  Future<void> _import() async {
    if (!await _confirmLeave()) {
      return;
    }
    final admin = _isAdmin;
    await _run(() async {
      final files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: const ['json']);
      if (files.isEmpty) {
        return;
      }
      final text = utf8.decode(await files.first.readAsBytes());
      final json = Map<String, dynamic>.from(jsonDecode(text) as Map);
      _dispatch((state) => state.loadSystem(normalizeSystem(json), null));
      setState(() => _notice = admin ? 'Zaimportowano. Zapisz, aby dodać go jako system wzorcowy.' : 'Zaimportowano. Zapisz, aby dodać go do swoich systemów.');
    });
  }

  Future<void> _export() => _run(() async {
    final bytes = Uint8List.fromList(utf8.encode(const JsonEncoder.withIndent('  ').convert(_state.system.toJson())));
    await FilePicker.saveFile(fileName: '${_state.system.systemName}.json', bytes: bytes, mimeType: 'application/json');
  });

  Future<void> _refork() async {
    final current = _current;
    if (current == null) {
      return;
    }
    final sure = await confirm(
      context,
      title: 'Pobrać zmiany?',
      question: 'Pobrać nową wersję „${current.forkedFromName}”? Twoje zmiany w tej kopii zostaną nadpisane.',
      confirmLabel: 'Pobierz zmiany',
      confirmIcon: AppIcon.download,
      danger: true,
    );
    if (!sure || !mounted) {
      return;
    }
    final api = context.read<Api>();
    await _run(() async {
      await api.refork(current.id);
      await _load(current.id);
      await _refreshSystems();
      setState(() => _notice = 'Kopia została zaktualizowana do bieżącej wersji wzorca.');
    });
  }

  Future<void> _removeUnreachable() async {
    final result = removeUnreachable(_state.system, _state.selection);
    final summary = summariseCleanup(result);
    if (summary == null) {
      setState(() => _notice = 'Nie znaleziono nic do wyczyszczenia.');
      return;
    }
    final sure = await confirm(
      context,
      title: 'Wyczyścić nieosiągalne?',
      question: 'Wyczyścić: $summary? Tej operacji nie można cofnąć.',
      confirmLabel: 'Wyczyść',
      confirmIcon: AppIcon.broom,
      danger: true,
    );
    if (sure) {
      _dispatch((state) => state.replaceSystem(result.system));
      setState(() => _notice = 'Wyczyszczono: $summary.');
    }
  }

  /// Dodanie odzywki oddaje kursor „Znaczeniu", które wypełnia się jako następne.
  void _addAndDescribe(BrowserState Function(BrowserState state) action) {
    _dispatch(action);
    setState(() => _conditionFocus++);
  }

  Map<ValidationIssue, NodePath> _issueTargets() {
    final targets = <ValidationIssue, NodePath>{};
    for (final issue in _state.issues ?? const <ValidationIssue>[]) {
      final target = findNodeById(_state.system, issue.nodeId) ?? resolveIssuePath(_state.system, issue.path);
      if (target != null) {
        targets[issue] = target;
      }
    }
    return targets;
  }

  /// Naprawa wyliczona przez walidator, zastosowana do odzywki, której dotyczy - zaznaczanej po drodze, żeby zmiana działa się
  /// na oczach autora.
  void _repair(ValidationIssue issue, NodePath target, Json? Function(BidNode node) patchFor) {
    final node = getNode(_state.system, target);
    final patch = node == null ? null : patchFor(node);
    if (patch == null) {
      return;
    }
    _dispatch((state) => state.select(target).updateNode(patch).setIssues((state.issues ?? const []).where((candidate) => candidate != issue).toList()));
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) {
      return KeyEventResult.ignored;
    }
    final keyboard = HardwareKeyboard.instance;
    final key = event.logicalKey;

    // Alt, a nie Ctrl+Shift; bez Ctrl, bo AltGr na polskiej klawiaturze zgłasza się jako Ctrl+Alt (AltGr+C to „ć").
    if (keyboard.isAltPressed && !keyboard.isControlPressed) {
      if (key == LogicalKeyboardKey.keyC) {
        _dispatch((state) => state.copyChildren());
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    if (!keyboard.isControlPressed) {
      return KeyEventResult.ignored;
    }

    // Ctrl+Shift działa także w polu tekstowym: opisanie jednej odzywki i dodanie następnej to jeden ciąg pracy.
    if (keyboard.isShiftPressed) {
      final action = <LogicalKeyboardKey, VoidCallback>{
        LogicalKeyboardKey.keyA: () => _addAndDescribe((state) => state.addSibling()),
        LogicalKeyboardKey.keyD: () => _addAndDescribe((state) => state.duplicate()),
        LogicalKeyboardKey.keyS: _save,
        LogicalKeyboardKey.keyV: _saveAndValidate,
        LogicalKeyboardKey.keyF: () => setState(() => _revealKey++),
        LogicalKeyboardKey.keyX: () => _dispatch((state) => state.cutChildren()),
      }[key];
      if (action == null) {
        return KeyEventResult.ignored;
      }
      action();
      return KeyEventResult.handled;
    }

    // W polu tekstowym wygrywa jego własne kopiuj, wytnij i wklej.
    if (FocusManager.instance.primaryFocus?.context?.widget is EditableText) {
      return KeyEventResult.ignored;
    }
    if (key == LogicalKeyboardKey.keyC) {
      _dispatch((state) => state.copy());
    } else if (key == LogicalKeyboardKey.keyV) {
      _dispatch((state) => state.paste());
    } else if (key == LogicalKeyboardKey.keyX) {
      _dispatch((state) => state.cut());
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  Widget _editor({ScrollController? scrollController}) {
    final state = _state;
    final selection = state.selection;
    return BidEditorPanel(
      node: getNode(state.system, selection),
      rootName: selection == null || selection.rootIndex >= state.system.roots.length ? null : state.system.roots[selection.rootIndex].name,
      focusConditionKey: _conditionFocus,
      inherited: inheritedRanges(state.system, selection),
      ancestors: ancestorNodes(state.system, selection),
      system: state.system,
      scrollController: scrollController,
      // To samo, co stuknięcie w wynik walidacji: zaznacz odzywkę i pokaż ją, choćby leżała w innej gałęzi.
      onGoTo: (target) {
        _dispatch((current) => current.select(target));
        setState(() => _revealKey++);
      },
      onChange: (patch) => _dispatch((current) => current.updateNode(patch)),
    );
  }

  /// Edytor nad drzewem - na wąskim ekranie jedyna droga do niego. Przeciągnięcie w dół go chowa.
  void _openEditor(NodePath target) {
    _dispatch((state) => state.select(target));
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.92,
        minChildSize: 0.4,
        maxChildSize: 1,
        builder: (_, scrollController) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.s4, 0, Space.s4, Space.s2),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Edycja odzywki',
                      style: TextStyle(fontSize: AppText.base, fontWeight: FontWeight.w700),
                    ),
                  ),
                  AppButton(label: 'Gotowe', icon: AppIcon.check, size: ButtonSize.small, onPressed: () => Navigator.of(sheetContext).pop()),
                ],
              ),
            ),
            Divider(height: 1, color: AppColors.borderSubtle),
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(bottom: MediaQuery.of(sheetContext).viewInsets.bottom),
                child: ValueListenableBuilder<BrowserState>(
                  valueListenable: _store,
                  builder: (_, _, _) => _editor(scrollController: scrollController),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _openSystemMenu() {
    var name = '';
    final locked = _embedded;
    showPanelSheet<void>(
      context,
      title: 'SYSTEM',
      builder: (sheetContext) => StatefulBuilder(
        builder: (_, setSheet) {
          void close(VoidCallback action) {
            Navigator.of(sheetContext).pop();
            action();
          }

          Future<void> create() async {
            final trimmed = name.trim();
            if (trimmed.isNotEmpty) {
              Navigator.of(sheetContext).pop();
              await _create(trimmed);
            }
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PanelSection(
                first: true,
                children: [
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: 'Edytujesz  ',
                          style: TextStyle(color: AppColors.textMuted),
                        ),
                        TextSpan(
                          text: _state.system.systemName,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  ),
                  SystemPicker(
                    systems: _savedSystems,
                    systemId: _state.systemId ?? '',
                    enabled: !_busy && !locked,
                    placeholder: 'Wczytaj system…',
                    note: (system) => '${system.bidCount}',
                    onChanged: (id) => close(() => _loadSystem(id)),
                  ),
                  if (locked)
                    const PanelNote(
                      'System wybierasz w „Ustawieniach” analizy - to ten sam system, którym licytują boty. Tutaj można go tylko edytować i sprawdzać.',
                    ),
                ],
              ),
              PanelSection(
                children: [
                  Field(
                    label: 'Nowy system',
                    child: TextBox(
                      value: name,
                      placeholder: 'Nazwa',
                      enabled: !_busy && !locked,
                      onChanged: (text) => setSheet(() => name = text),
                      onSubmit: create,
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: AppButton(label: 'Utwórz', icon: AppIcon.plus, onPressed: _busy || locked || name.trim().isEmpty ? null : create),
                  ),
                ],
              ),
              PanelSection(
                children: [
                  Wrap(
                    spacing: Space.s2,
                    runSpacing: Space.s2,
                    children: [
                      AppButton(label: 'Sprawdź', icon: AppIcon.check, onPressed: _busy ? null : () => close(_validate)),
                      AppButton(label: 'Zapisz i sprawdź', icon: AppIcon.save, onPressed: _busy ? null : () => close(_saveAndValidate)),
                      AppButton(label: 'Eksportuj JSON', icon: AppIcon.download, onPressed: locked ? null : () => close(_export)),
                      AppButton(label: 'Importuj JSON', icon: AppIcon.upload, onPressed: locked ? null : () => close(_import)),
                    ],
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  /// Ustalenia, na które nie ma miejsca w drzewie odzywek. Pokazuje je podsumowanie systemu.
  Future<void> _openDetails() async {
    final details = _state.system.details;
    Widget field(String key, String label, String placeholder, {int maxLines = 1, String? hint}) => Field(
      label: label,
      hint: hint,
      child: TextBox(value: asStr(details[key]) ?? '', placeholder: placeholder, maxLines: maxLines, onChanged: (text) => details[key] = text),
    );

    final confirmed = await showAppDialog<bool>(
      context,
      title: 'Szczegóły systemu',
      builder: (_) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Space.s3,
        children: [
          field(
            'responses',
            'Odpowiedzi',
            'Czwarty kolor: forsuje',
            maxLines: 4,
            hint: 'Jedno ustalenie w wierszu. To, co stoi przed dwukropkiem, jest jego nazwą.',
          ),
          field('leads', 'Wist', 'odmienny'),
          field('discards', 'Zrzutki', 'ilościowe'),
        ],
      ),
      actions: (dialogContext) => [
        AppButton(label: 'Anuluj', icon: AppIcon.close, onPressed: () => Navigator.of(dialogContext).pop(false)),
        AppButton(label: 'Gotowe', icon: AppIcon.check, variant: ButtonVariant.primary, onPressed: () => Navigator.of(dialogContext).pop(true)),
      ],
    );
    if (confirmed == true) {
      _dispatch((state) => state.replaceSystem(state.system.withDetails(details)));
    }
  }

  void _openBranchMenu() {
    final canEdit = getNode(_state.system, _state.selection) != null;
    final hasClipboard = _state.clipboard != null && _state.selection != null;

    showPanelSheet<void>(
      context,
      title: 'GAŁĄŹ',
      builder: (sheetContext) {
        MenuRow row(AppIcon icon, String label, VoidCallback action, {bool enabled = true}) => MenuRow(
          icon: icon,
          label: label,
          enabled: enabled,
          onTap: () {
            Navigator.of(sheetContext).pop();
            action();
          },
        );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PanelSection(
              first: true,
              children: [
                row(AppIcon.plus, 'Dodaj odzywkę obok', () => _addAndDescribe((state) => state.addSibling()), enabled: canEdit),
                row(AppIcon.layers, 'Powiel odzywkę', () => _addAndDescribe((state) => state.duplicate()), enabled: canEdit),
                row(AppIcon.arrowUp, 'Przenieś w górę', () => _dispatch((state) => state.moveUp()), enabled: canEdit),
                row(AppIcon.arrowDown, 'Przenieś w dół', () => _dispatch((state) => state.moveDown()), enabled: canEdit),
                row(AppIcon.sort, 'Sortuj', () => _dispatch((state) => state.sort())),
                // W folderze najpierw według wtrącenia (najniższego), potem według odzywki - wszystko po tym samym wtrąceniu stoi razem.
                row(AppIcon.layers, 'Sortuj wg wtrąceń', () => _dispatch((state) => state.sort(byInterjection: true))),
                // W zaznaczonej gałęzi (bez zaznaczenia - w całym systemie): usuwa odzywki sprzeczne z tym, co gracz już obiecał, i
                // czyści górne limity powyżej obiecanych. Dolnych nie rusza.
                row(AppIcon.broom, 'Wyczyść nieosiągalne', _removeUnreachable),
              ],
            ),
            PanelSection(
              title: 'Schowek',
              children: [
                row(AppIcon.layers, 'Kopiuj odzywkę', () => _dispatch((state) => state.copy()), enabled: canEdit),
                row(AppIcon.close, 'Wytnij odzywkę', () => _dispatch((state) => state.cut()), enabled: canEdit),
                row(AppIcon.download, 'Wklej odzywkę', () => _dispatch((state) => state.paste()), enabled: hasClipboard),
                row(AppIcon.branch, 'Kopiuj odzywki podrzędne', () => _dispatch((state) => state.copyChildren()), enabled: _state.selection != null),
                row(AppIcon.branch, 'Wytnij odzywki podrzędne', () => _dispatch((state) => state.cutChildren()), enabled: _state.selection != null),
              ],
            ),
            PanelSection(children: [row(AppIcon.search, 'Pokaż zaznaczoną w drzewie', () => setState(() => _revealKey++), enabled: _state.selection != null)]),
          ],
        );
      },
    );
  }

  void _openShortcuts() => showPanelSheet<void>(
    context,
    title: 'SKRÓTY KLAWISZOWE',
    builder: (_) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var index = 0; index < shortcutGroups.length; index++)
          PanelSection(
            first: index == 0,
            title: shortcutGroups[index].title,
            children: [
              for (final (keys, what) in shortcutGroups[index].shortcuts)
                Row(
                  children: [
                    Container(
                      width: 140,
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                      decoration: squircleBox(
                        side: BorderSide(color: AppColors.borderStrong),
                        radius: Radii.xs,
                      ),
                      child: Text(keys, style: const TextStyle(fontFamily: 'monospace')),
                    ),
                    const SizedBox(width: Space.s3),
                    Expanded(child: Text(what)),
                  ],
                ),
            ],
          ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final state = _state;
    final current = _current;
    final canEdit = getNode(state.system, state.selection) != null;

    return PopScope(
      canPop: !state.dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (!didPop && await _confirmLeave() && context.mounted) {
          clearLeaveGuard(_confirmLeave);
          _guarded = false;
          Navigator.of(context).pop();
        }
      },
      child: Focus(
        focusNode: _keyboard,
        autofocus: true,
        onKeyEvent: _onKey,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final narrow = constraints.maxWidth < _narrowWidth;
            final issues = state.issues;
            final targets = _issueTargets();

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Tylko kopia może zostać w tyle za wzorcem, i tylko jej właściciel dostaje propozycję aktualizacji.
                if (current?.seedUpdateAvailable == true)
                  Container(
                    color: AppColors.surfaceOverlay,
                    padding: const EdgeInsets.all(Space.s3),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'System wzorcowy „${current!.forkedFromName}” został zmieniony po utworzeniu tej kopii.',
                            style: const TextStyle(fontSize: AppText.sm),
                          ),
                        ),
                        const SizedBox(width: Space.s2),
                        AppButton(label: 'Pobierz zmiany', icon: AppIcon.download, size: ButtonSize.small, onPressed: _busy ? null : _refork),
                      ],
                    ),
                  ),
                ToolBar(
                  busy: _busy,
                  status: _busy ? 'Pracuję…' : null,
                  error: _error,
                  message: _notice,
                  onDismissMessage: () => setState(() {
                    _error = null;
                    _notice = null;
                  }),
                  commands: [
                    ToolCommand(
                      label: state.systemId == null ? 'System' : state.system.systemName,
                      icon: AppIcon.layers,
                      keep: Keep.always,
                      onPressed: _openSystemMenu,
                    ),
                    ToolCommand(
                      label: 'Dodaj',
                      icon: AppIcon.plus,
                      onPressed: state.selection == null ? null : () => _addAndDescribe((current) => current.addBid()),
                    ),
                    ToolCommand(label: 'Usuń', icon: AppIcon.trash, onPressed: canEdit ? () => _dispatch((current) => current.deleteBid()) : null),
                    ToolCommand(label: 'Gałąź', icon: AppIcon.branch, onPressed: _openBranchMenu),
                    ToolCommand(label: 'Szczegóły', icon: AppIcon.text, onPressed: _openDetails),
                    // Jedyna komenda, która pisze na serwer, wygląda, jakby to robiła - i jako ostatnia oddaje słowo.
                    ToolCommand(
                      label: state.dirty ? 'Zapisz *' : 'Zapisz',
                      icon: AppIcon.save,
                      variant: ButtonVariant.primary,
                      keep: Keep.longer,
                      onPressed: _busy ? null : _save,
                    ),
                    // Spis skrótów na ekranie bez klawiatury nie prowadzi do niczego, co dałoby się zrobić.
                    if (constraints.maxWidth >= 720) ToolCommand(label: 'Skróty', icon: AppIcon.help, onPressed: _openShortcuts),
                  ],
                ),
                if (narrow)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(Space.s4, Space.s2, Space.s4, 0),
                    child: Text(
                      'Przytrzymaj odzywkę albo stuknij ołówek przy zaznaczonej, aby ją edytować.',
                      style: TextStyle(fontSize: AppText.xs, color: AppColors.textMuted),
                    ),
                  ),
                Expanded(
                  child: narrow
                      ? BidTreeView(
                          system: state.system,
                          selection: state.selection,
                          revealKey: _revealKey,
                          onSelect: (target) => _dispatch((current) => current.select(target)),
                          onEdit: _openEditor,
                        )
                      : Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              child: BidTreeView(
                                system: state.system,
                                selection: state.selection,
                                revealKey: _revealKey,
                                onSelect: (target) => _dispatch((current) => current.select(target)),
                              ),
                            ),
                            GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onHorizontalDragUpdate: (details) =>
                                  setState(() => _editorWidth = (_editorWidth - details.delta.dx).clamp(320, constraints.maxWidth - 360)),
                              child: MouseRegion(
                                cursor: SystemMouseCursors.resizeColumn,
                                child: Container(
                                  width: 12,
                                  color: AppColors.surfaceBase,
                                  child: VerticalDivider(width: 12, color: AppColors.borderSubtle),
                                ),
                              ),
                            ),
                            SizedBox(
                              width: _editorWidth,
                              child: ColoredBox(color: AppColors.surfaceRaised, child: _editor()),
                            ),
                          ],
                        ),
                ),
                if (issues != null)
                  ValidationPanel(
                    issues: issues,
                    targets: targets,
                    onSelect: (issue) {
                      final target = targets[issue];
                      if (target != null) {
                        _dispatch((current) => current.select(target));
                        setState(() => _revealKey++);
                      }
                    },
                    onRepairRanges: (issue) {
                      final repair = issue.repair;
                      final target = targets[issue];
                      if (repair == null || target == null) {
                        return;
                      }
                      _repair(issue, target, (node) {
                        final field = repair['field'] as String;
                        final currentRange = node.fields[field] is Map ? Map<String, dynamic>.from(node.fields[field] as Map) : <String, dynamic>{};
                        return {
                          field: {...currentRange, repair['bound'] as String: asInt(repair['value'])},
                        };
                      });
                    },
                    onRepairCondition: (issue) {
                      final target = targets[issue];
                      final text = issue.conditionRepair;
                      if (target != null && text != null && text.isNotEmpty) {
                        _repair(issue, target, (_) => {'condition': text});
                      }
                    },
                    onClose: () => _dispatch((current) => current.setIssues(null)),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

const _severityLabels = {'Info': 'Info', 'Warning': 'Ostrzeżenie', 'Error': 'Błąd'};

class ValidationPanel extends StatelessWidget {
  const ValidationPanel({
    super.key,
    required this.issues,
    required this.targets,
    required this.onSelect,
    required this.onRepairRanges,
    required this.onRepairCondition,
    required this.onClose,
  });

  final List<ValidationIssue> issues;

  /// Gdzie dziś stoi odzywka każdego problemu. Usunięta po walidacji - problemu nie ma w mapie i wiersz jest wygaszony.
  final Map<ValidationIssue, NodePath> targets;
  final ValueChanged<ValidationIssue> onSelect;
  final ValueChanged<ValidationIssue> onRepairRanges;
  final ValueChanged<ValidationIssue> onRepairCondition;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.of(context).size.height;

    return Container(
      constraints: BoxConstraints(maxHeight: height * 0.4),
      decoration: BoxDecoration(
        color: AppColors.surfaceRaised,
        border: Border(top: BorderSide(color: AppColors.borderStrong)),
      ),
      child: InPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(Space.s4, Space.s2, Space.s3, Space.s2),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Wynik walidacji ${issues.isEmpty ? '- brak problemów.' : '- ${issues.length} problem(ów).'}',
                      style: const TextStyle(fontSize: InPanel.fontSize, fontWeight: FontWeight.w700),
                    ),
                  ),
                  AppButton(label: 'Zamknij', icon: AppIcon.close, onPressed: onClose),
                ],
              ),
            ),
            Divider(height: 1, color: AppColors.borderSubtle),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.all(Space.s3),
                itemCount: issues.length,
                separatorBuilder: (_, _) => const SizedBox(height: Space.s2),
                itemBuilder: (_, index) {
                  final issue = issues[index];
                  final stale = !targets.containsKey(issue);
                  final color = switch (issue.severity) {
                    'Error' => AppColors.danger,
                    'Warning' => AppColors.amberFlame,
                    _ => AppColors.accent,
                  };

                  return Opacity(
                    opacity: stale ? 0.5 : 1,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Tooltip(
                          message: stale ? 'Ta odzywka została usunięta po walidacji. Sprawdź system ponownie.' : 'Pokaż odzywkę w drzewku',
                          child: InkWell(
                            customBorder: squircle(Radii.sm),
                            onTap: stale ? null : () => onSelect(issue),
                            child: Container(
                              padding: const EdgeInsets.all(Space.s2),
                              decoration: BoxDecoration(
                                border: Border(left: BorderSide(color: color, width: 3)),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _severityLabels[issue.severity] ?? issue.severity,
                                    style: TextStyle(fontWeight: FontWeight.w700, color: color),
                                  ),
                                  Text(issue.message),
                                  Text(issue.path, style: TextStyle(color: AppColors.textMuted)),
                                  if (issue.conventionContext != null) Text(issue.conventionContext!, style: TextStyle(color: AppColors.accentBright)),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: Space.s1),
                        // Dwie naprawy stoją po przeciwnych stronach tej samej niezgody, więc dostępna bywa najwyżej jedna.
                        Wrap(
                          spacing: Space.s2,
                          runSpacing: Space.s2,
                          children: [
                            AppButton(
                              label: 'Napraw warunek',
                              icon: AppIcon.check,
                              onPressed: stale || issue.repair == null ? null : () => onRepairRanges(issue),
                            ),
                            AppButton(
                              label: 'Napraw opis',
                              icon: AppIcon.pencil,
                              onPressed: stale || (issue.conditionRepair ?? '').isEmpty ? null : () => onRepairCondition(issue),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

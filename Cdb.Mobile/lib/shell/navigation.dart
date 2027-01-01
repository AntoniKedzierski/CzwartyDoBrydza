import 'package:material_ui/material_ui.dart';

import '../ui/suits.dart';

import '../core/api_client.dart';
import '../ui/controls.dart';
import '../ui/icons.dart';

/// Klucz nawigatora aplikacji - powłoka (zaproszenia, wylogowanie) musi sięgać do niego spoza tras.
final navigatorKey = GlobalKey<NavigatorState>();

/// Mówi widokowi pod spodem, że znów go widać. Obserwuje tylko strony - panel ani okno niczego nie zasłaniają na dobre.
final pageObserver = RouteObserver<PageRoute<dynamic>>();

/// Pytanie zadawane przed opuszczeniem widoku z niezapisanym stanem: edytor systemu z niezapisanymi zmianami, stół we dwoje.
/// Jeden naraz - widok rejestruje je, kiedy ma o co pytać, i zdejmuje, kiedy przestaje.
typedef LeaveGuard = Future<bool> Function();

LeaveGuard? _guard;

void setLeaveGuard(LeaveGuard? guard) => _guard = guard;

void clearLeaveGuard(LeaveGuard guard) {
  if (identical(_guard, guard)) {
    _guard = null;
  }
}

Future<bool> mayLeave() async {
  final guard = _guard;
  return guard == null || await guard();
}

Route<T> pageRoute<T>(Widget page, String name) => MaterialPageRoute<T>(
  builder: (_) => page,
  settings: RouteSettings(name: name),
);

/// Przejście do miejsca z nawigacji (szuflada, start): ekran startowy zostaje pod spodem, wszystko inne jest zastępowane, więc
/// „wstecz" zawsze wraca na start, a nie przez całą historię klikania.
Future<void> goTo(Widget page, String name) async {
  if (!await mayLeave()) {
    return;
  }
  final navigator = navigatorKey.currentState;
  if (navigator == null) {
    return;
  }
  // Pytanie już padło - strażnik nie może zatrzymać przejścia drugi raz.
  _guard = null;
  await navigator.pushAndRemoveUntil(pageRoute<void>(page, name), (route) => route.isFirst);
}

/// Na ekran startowy - po zakończeniu sesji, po wyjściu z ćwiczenia.
Future<void> goHome() async {
  if (!await mayLeave()) {
    return;
  }
  _guard = null;
  navigatorKey.currentState?.popUntil((route) => route.isFirst);
}

/// Szczegół otwierany z listy - wraca się z niego strzałką do listy.
Future<T?> openDetail<T>(BuildContext context, Widget page, String name) => Navigator.of(context).push<T>(pageRoute<T>(page, name));

/// Wykonuje komendę z miejsca, które nie ma gdzie napisać o błędzie: niepowodzenie mówi o sobie oknem.
Future<bool> attempt(BuildContext context, Future<void> Function() operation) async {
  try {
    await operation();
    return true;
  } catch (reason) {
    if (context.mounted) {
      await showAppDialog<void>(
        context,
        title: 'Nie udało się',
        builder: (_) => SuitedText(describeError(reason)),
        actions: (dialogContext) => [AppButton(label: 'Zamknij', icon: AppIcon.close, onPressed: () => Navigator.of(dialogContext).pop())],
      );
    }
    return false;
  }
}

String? currentRouteName() {
  String? name;
  navigatorKey.currentState?.popUntil((route) {
    name = route.settings.name;
    return true;
  });
  return name;
}

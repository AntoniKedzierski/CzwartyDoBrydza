import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:signalr_netcore/ihub_protocol.dart';
import 'package:signalr_netcore/signalr_client.dart';

import 'api.dart';
import 'api_client.dart';
import 'models.dart';

/// Kto jest zalogowany. Logowanie jest na stałe: zapamiętany użytkownik wchodzi od razu, a wylogowuje go tylko wylogowanie albo
/// odpowiedź serwera, że sesji już nie ma - nigdy brak sieci.
class AuthController extends ChangeNotifier {
  AuthController(this.api) {
    api.client.onUnauthorized = () {
      if (_user != null) {
        _setUser(null);
      }
    };
    final remembered = api.client.rememberedUser;
    if (remembered != null) {
      _user = CurrentUser(remembered);
      _loading = false;
    }
    restored = _restore();
  }

  final Api api;

  /// Koniec sprawdzania sesji na starcie: przedtem zapamiętane ciasteczko może już nic nie znaczyć.
  late final Future<void> restored;

  CurrentUser? _user;
  bool _loading = true;
  String? _startupError;

  CurrentUser? get user => _user;

  /// Prawda do pierwszej odpowiedzi `me`, żeby nie odsyłać zalogowanego do ekranu logowania.
  bool get loading => _loading;

  /// Serwer nie odpowiedział na starcie - ekran logowania mówi o tym, zamiast udawać, że po prostu nikt nie jest zalogowany.
  String? get startupError => _startupError;

  void _setUser(CurrentUser? user) {
    _user = user;
    if (user != null) {
      _startupError = null;
    }
    unawaited(api.client.rememberUser(user?.json));
    notifyListeners();
  }

  Future<void> _restore() async {
    CurrentUser? user;
    try {
      user = await api.currentUser();
      // Uruchomiona z edytora aplikacja zawsze startuje jako administrator z `appsettings.Debug.json`. Produkcji to nie dotyczy.
      if (kDebugMode && !api.client.isProduction && user?.isAdmin != true) {
        user = await api.login('admin', 'admin');
      }
    } catch (reason) {
      _startupError = describeError(reason);
      user ??= _user;
    }
    _loading = false;
    _setUser(user);
  }

  Future<void> retry() async {
    _loading = true;
    notifyListeners();
    await _restore();
  }

  Future<void> login(String username, String password) async => _setUser(await api.login(username, password));

  Future<void> register(String username, String password, String? displayName) async => _setUser(await api.register(username, password, displayName));

  /// Nic się nie traci przez wylogowanie i ponowne zalogowanie, więc nic się nie zyskuje na pytaniu - i nic nie zatrzymuje
  /// wylogowania, nawet serwer, który nie odpowiada.
  Future<void> logout() async {
    try {
      await api.logout();
    } catch (_) {
      // Wylogowanie lokalne i tak się odbywa.
    }
    _setUser(null);
  }

  void applyUser(CurrentUser user) => _setUser(user);
}

enum ConnectionStatus { connecting, connected, disconnected }

/// `null` w argumentach wywołania huba - lista argumentów pakietu nie przyjmuje go wprost, a JSON i tak zapisze `null`.
class _JsonNull {
  const _JsonNull();

  dynamic toJson() => null;
}

/// Jedno połączenie z hubem dla całej aplikacji, otwarte, póki ktoś jest zalogowany.
///
/// Zamknięcie go nie jest kosmetyką: serwer traktuje zamknięte połączenie jako wyjście gracza, co kończy sesję we dwoje. Dlatego
/// jest jedno na aplikację, a nie jedno na widok - widok z własnym kończyłby sesję przy każdym spojrzeniu gdzie indziej.
class RealtimeController extends ChangeNotifier {
  RealtimeController(this.api, this.auth) {
    auth.addListener(_followUser);
    _followUser();
  }

  final Api api;
  final AuthController auth;

  HubConnection? _hub;
  String? _userId;
  int _generation = 0;
  Timer? _retry;

  ConnectionStatus connection = ConnectionStatus.connecting;
  FriendsView? friends;
  List<DuoInvitation> invitations = [];
  DuoTableState? table;
  DuoEnded? ended;
  String? notice;

  List<TrioInvitation> trioInvitations = [];
  TrioState? trio;

  /// Ostatni stan stołu, którego już nie ma, i powód - żeby było widać, ile kto zdobył.
  ({String message, TrioState last})? trioEnded;

  void _followUser() {
    final userId = auth.user?.id;
    if (userId == _userId) {
      return;
    }

    _userId = userId;
    unawaited(_stop());
    if (userId != null) {
      unawaited(_start());
    }
  }

  Future<void> _stop() async {
    _generation++;
    _retry?.cancel();
    final hub = _hub;
    _hub = null;

    // Wylogowanie zabiera połączenie razem ze wszystkim, co niosło, żeby następne konto do niczego z tego nie weszło.
    connection = ConnectionStatus.connecting;
    friends = null;
    invitations = [];
    table = null;
    ended = null;
    notice = null;
    trioInvitations = [];
    trio = null;
    trioEnded = null;
    notifyListeners();

    if (hub != null) {
      try {
        await hub.stop();
      } catch (_) {
        // Zamykane i tak.
      }
    }
  }

  /// Zalogowany zostaje zalogowany także bez sieci, więc połączenie musi samo wrócić, kiedy wróci serwer.
  void _lostConnection() {
    connection = ConnectionStatus.disconnected;
    notifyListeners();
    _retry?.cancel();
    _retry = Timer(const Duration(seconds: 15), () => unawaited(_start()));
  }

  Future<void> _start() async {
    final generation = ++_generation;
    final headers = MessageHeaders();
    final cookie = api.client.cookieHeader;
    if (cookie != null) {
      headers.setHeaderValue('Cookie', cookie);
    }

    final hub = HubConnectionBuilder()
        .withUrl('${api.client.server}/hubs/table', options: HttpConnectionOptions(headers: headers, requestTimeout: 20000))
        .withAutomaticReconnect(retryDelays: [0, 2000, 5000, 10000])
        .build();

    bool current() => generation == _generation;

    hub.on('friendsChanged', (_) {
      if (current()) {
        unawaited(refreshFriends());
      }
    });

    // Zmieniło się jedno pole jednej pozycji, więc lista jest łatana na miejscu, a nie pobierana od nowa.
    hub.on('presenceChanged', (arguments) {
      final view = friends;
      if (!current() || view == null || arguments == null || arguments.length < 2) {
        return;
      }
      final userId = arguments[0].toString();
      final presence = arguments[1].toString();
      friends = FriendsView(
        view.friends.map((friend) => friend.userId == userId ? friend.withPresence(presence) : friend).toList(),
        view.incoming,
        view.outgoing,
      );
      notifyListeners();
    });

    hub.on('tableInvitation', (arguments) {
      if (!current() || arguments == null || arguments.isEmpty || arguments[0] is! Map) {
        return;
      }
      final invitation = DuoInvitation(Map<String, dynamic>.from(arguments[0] as Map));
      invitations = [...invitations.where((candidate) => candidate.id != invitation.id), invitation];
      notifyListeners();
    });

    hub.on('tableInvitationWithdrawn', (arguments) {
      if (!current() || arguments == null || arguments.isEmpty) {
        return;
      }
      final id = arguments[0].toString();
      invitations = invitations.where((candidate) => candidate.id != id).toList();
      if (arguments.length > 1 && arguments[1] != null) {
        notice = arguments[1].toString();
      }
      notifyListeners();
    });

    hub.on('table', (arguments) {
      if (!current() || arguments == null || arguments.isEmpty || arguments[0] is! Map) {
        return;
      }
      table = DuoTableState(Map<String, dynamic>.from(arguments[0] as Map));
      ended = null;
      notice = null;
      notifyListeners();
    });

    hub.on('tableNotice', (arguments) {
      if (!current() || arguments == null || arguments.isEmpty || arguments[0] is! Map) {
        return;
      }
      notice = (arguments[0] as Map)['message']?.toString();
      notifyListeners();
    });

    hub.on('tableEnded', (arguments) {
      if (!current() || arguments == null || arguments.isEmpty || arguments[0] is! Map) {
        return;
      }
      table = null;
      notice = null;
      ended = DuoEnded(Map<String, dynamic>.from(arguments[0] as Map));
      notifyListeners();
    });

    void on(String event, void Function(List<Object?> arguments) handle) => hub.on(event, (arguments) {
      if (current() && arguments != null && arguments.isNotEmpty) {
        handle(arguments);
        notifyListeners();
      }
    });

    on('trio', (arguments) => _receiveTrio(TrioState(Map<String, dynamic>.from(arguments[0]! as Map))));
    on('trioInvitation', (arguments) {
      final invitation = TrioInvitation(Map<String, dynamic>.from(arguments[0]! as Map));
      trioInvitations = [...trioInvitations.where((candidate) => candidate.sessionId != invitation.sessionId), invitation];
    });
    on('trioInvitationWithdrawn', (arguments) {
      trioInvitations = trioInvitations.where((candidate) => candidate.id != arguments[0].toString()).toList();
    });
    on('trioNotice', (arguments) => notice = arguments[0].toString());
    on('trioLeft', (arguments) {
      if (trio?.sessionId == arguments[0].toString()) {
        trio = null;
      }
    });
    on('trioEnded', (arguments) {
      final ended = Map<String, dynamic>.from(arguments[0]! as Map);
      final last = trio;
      if (last != null && last.sessionId == ended['sessionId']) {
        trio = null;
        trioEnded = (message: asStr(ended['message']) ?? '', last: last);
      }
    });

    hub.onreconnecting(({error}) {
      if (current()) {
        connection = ConnectionStatus.connecting;
        notifyListeners();
      }
    });
    hub.onreconnected(({connectionId}) {
      if (current()) {
        connection = ConnectionStatus.connected;
        notifyListeners();
        unawaited(_catchUp(current));
      }
    });
    hub.onclose(({error}) {
      if (current()) {
        _lostConnection();
      }
    });

    _hub = hub;

    try {
      await hub.start();
    } catch (_) {
      if (current()) {
        _lostConnection();
      }
      return;
    }

    if (!current()) {
      return;
    }

    connection = ConnectionStatus.connected;
    notifyListeners();

    await _catchUp(current);
  }

  /// To, co przyszło, kiedy aplikacja nie była połączona.
  Future<void> _catchUp(bool Function() current) async {
    try {
      await refreshFriends();
      final waiting = await api.listTableInvitations();
      final seated = await api.getTable();
      final trioWaiting = await api.listTrioInvitations();
      final playing = await api.getTrio();
      if (current()) {
        invitations = waiting;
        table = seated;
        trioInvitations = trioWaiting;
        if (playing == null) {
          trio = null;
        } else {
          _receiveTrio(playing);
        }
        notifyListeners();
      }
    } catch (_) {
      // Lista znajomych odświeży się przy następnym zdarzeniu z huba.
    }
  }

  Future<void> refreshFriends() async {
    final loaded = await api.listFriends();
    friends = loaded;
    notifyListeners();
  }

  /// Wywołanie przy zerwanym połączeniu kończy się czytelnym komunikatem, a nie wyjątkiem z biblioteki.
  Future<Object?> _invoke(String method, [List<Object?> arguments = const []]) {
    final hub = _hub;
    if (hub == null || hub.state != HubConnectionState.Connected) {
      return Future.error(Exception('Brak połączenia z serwerem. Odczekaj chwilę i spróbuj ponownie.'));
    }
    return hub.invoke(method, args: arguments.map((argument) => argument ?? const _JsonNull()).toList());
  }

  /// Odpowiedź na zaproszenie zdejmuje je z ekranu od razu; nieudana przywraca je, żeby nie znikło coś, na co nie odpowiedziano.
  Future<void> _answer(String method, String invitationId) async {
    final removed = invitations.where((candidate) => candidate.id == invitationId).firstOrNull;
    invitations = invitations.where((candidate) => candidate.id != invitationId).toList();
    notifyListeners();

    try {
      await _invoke(method, [invitationId]);
    } catch (_) {
      if (removed != null && !invitations.any((candidate) => candidate.id == removed.id)) {
        invitations = [...invitations, removed];
        notifyListeners();
      }
      rethrow;
    }
  }

  void _receiveTrio(TrioState state) {
    final last = trio;
    if (last == null || last.sessionId != state.sessionId || state.version >= last.version) {
      trio = state;
      trioEnded = null;
    }
  }

  /// Zakłada stół do gry we troje; bot gra na nim systemem `systemId`.
  Future<void> createTrio(int rounds, String? systemId) async {
    await tellTrio('CreateTrio', [rounds]);
    if (systemId != null) {
      try {
        await tellTrio('ChooseTrioSystem', [systemId]);
      } catch (_) {
        // Stół już stoi, a system wybiera się przy nim jeszcze raz.
      }
    }
  }

  Future<void> tellTrio(String command, [List<Object?> arguments = const []]) {
    notice = null;
    return _invoke(command, arguments);
  }

  Future<void> answerTrioInvitation(String id, {required bool accept}) async {
    final removed = trioInvitations.where((candidate) => candidate.id == id).firstOrNull;
    trioInvitations = trioInvitations.where((candidate) => candidate.id != id).toList();
    notifyListeners();
    try {
      await _invoke(accept ? 'AcceptTrioInvitation' : 'DeclineTrioInvitation', [id]);
    } catch (_) {
      if (removed != null) {
        trioInvitations = [...trioInvitations, removed];
        notifyListeners();
      }
      rethrow;
    }
  }

  void clearTrioEnded() {
    trioEnded = null;
    notifyListeners();
  }

  void clearEnded() {
    ended = null;
    notifyListeners();
  }

  Future<void> inviteToTable(String friendUserId, Json settings) => _invoke('InviteToTable', [friendUserId, settings]);
  Future<void> acceptTableInvitation(String id) => _answer('AcceptTableInvitation', id);
  Future<void> declineTableInvitation(String id) => _answer('DeclineTableInvitation', id);
  Future<void> bid(String type, String color, int? value) => _invoke('Bid', [type, color, value]);

  Future<PracticeHint> requestHint() async {
    final answer = await _invoke('Hint');
    return PracticeHint(answer is Map ? Map<String, dynamic>.from(answer) : {});
  }

  Future<void> nextDeal() => _invoke('NextDeal');
  Future<void> endTable() => _invoke('EndTable');

  @override
  void dispose() {
    auth.removeListener(_followUser);
    unawaited(_stop());
    super.dispose();
  }
}

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:signalr_netcore/ihub_protocol.dart';
import 'package:signalr_netcore/signalr_client.dart';

import 'api.dart';
import 'api_client.dart';
import 'models.dart';

/// Kto jest zalogowany. Sesją jest ciasteczko, więc na starcie pytamy serwer, kim jesteśmy.
class AuthController extends ChangeNotifier {
  AuthController(this.api) {
    api.client.onUnauthorized = () {
      if (_user != null) {
        _user = null;
        notifyListeners();
      }
    };
    unawaited(_restore());
  }

  final Api api;

  CurrentUser? _user;
  bool _loading = true;
  String? _startupError;

  CurrentUser? get user => _user;

  /// Prawda do pierwszej odpowiedzi `me`, żeby nie odsyłać zalogowanego do ekranu logowania.
  bool get loading => _loading;

  /// Serwer nie odpowiedział na starcie - ekran logowania mówi o tym, zamiast udawać, że po prostu nikt nie jest zalogowany.
  String? get startupError => _startupError;

  Future<void> _restore() async {
    try {
      _user = await api.currentUser();
      _startupError = null;
    } catch (reason) {
      _user = null;
      _startupError = describeError(reason);
    }
    _loading = false;
    notifyListeners();
  }

  Future<void> retry() async {
    _loading = true;
    notifyListeners();
    await _restore();
  }

  Future<void> login(String username, String password) async {
    _user = await api.login(username, password);
    _startupError = null;
    notifyListeners();
  }

  Future<void> register(String username, String password, String? displayName) async {
    _user = await api.register(username, password, displayName);
    _startupError = null;
    notifyListeners();
  }

  /// Nic się nie traci przez wylogowanie i ponowne zalogowanie, więc nic się nie zyskuje na pytaniu - i nic nie zatrzymuje
  /// wylogowania, nawet serwer, który nie odpowiada.
  Future<void> logout() async {
    try {
      await api.logout();
    } catch (_) {
      // Wylogowanie lokalne i tak się odbywa.
    }
    _user = null;
    notifyListeners();
  }

  void applyUser(CurrentUser user) {
    _user = user;
    notifyListeners();
  }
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

  ConnectionStatus connection = ConnectionStatus.connecting;
  FriendsView? friends;
  List<DuoInvitation> invitations = [];
  DuoTableState? table;
  DuoEnded? ended;
  String? notice;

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
    final hub = _hub;
    _hub = null;

    // Wylogowanie zabiera połączenie razem ze wszystkim, co niosło, żeby następne konto do niczego z tego nie weszło.
    connection = ConnectionStatus.connecting;
    friends = null;
    invitations = [];
    table = null;
    ended = null;
    notice = null;
    notifyListeners();

    if (hub != null) {
      try {
        await hub.stop();
      } catch (_) {
        // Zamykane i tak.
      }
    }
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
      }
    });
    hub.onclose(({error}) {
      if (current()) {
        connection = ConnectionStatus.disconnected;
        notifyListeners();
      }
    });

    _hub = hub;

    try {
      await hub.start();
    } catch (_) {
      if (current()) {
        connection = ConnectionStatus.disconnected;
        notifyListeners();
      }
      return;
    }

    if (!current()) {
      return;
    }

    connection = ConnectionStatus.connected;
    notifyListeners();

    // To, co przyszło, zanim aplikacja się połączyła.
    try {
      await refreshFriends();
      final waiting = await api.listTableInvitations();
      final seated = await api.getTable();
      if (current()) {
        invitations = waiting;
        table = seated;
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

import 'dart:convert';

import 'package:cdb_client/core/api.dart';
import 'package:cdb_client/core/api_client.dart';
import 'package:cdb_client/core/session.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Logowanie na stałe: co je kończy, a co nie. Testy biegną w trybie debug, więc obejmują też automatycznego administratora.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const admin = {'id': 'a', 'username': 'admin', 'displayName': null, 'isAdmin': true};
  const player = {'id': 'p', 'username': 'ania', 'displayName': 'Ania', 'isAdmin': false};

  http.Response json(Object body) => http.Response(jsonEncode(body), 200);

  Future<AuthController> start(MockClientHandler server) async {
    final auth = AuthController(Api(await ApiClient.create(httpClient: MockClient(server))));
    await pumpEventQueue();
    return auth;
  }

  Future<http.Response> down(http.Request _) async => throw http.ClientException('brak sieci');

  MockClientHandler signedInAs(Map<String, Object?>? user, {bool acceptsAdmin = true}) =>
      (request) async => switch (request.url.path) {
        '/app/api/auth/me' => user == null ? http.Response('', 401) : json(user),
        '/app/api/auth/csrf' => json({'token': 't'}),
        '/app/api/auth/login' when acceptsAdmin && request.body == jsonEncode({'username': 'admin', 'password': 'admin'}) => json(admin),
        _ => http.Response('Nie ma', 404),
      };

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('w trybie dev aplikacja startuje jako administrator', () async {
    expect((await start(signedInAs(null))).user?.username, 'admin');
    expect((await start(signedInAs(player))).user?.username, 'admin');
  });

  test('brak serwera nie wylogowuje zapamiętanego', () async {
    await start(signedInAs(admin));
    final auth = await start(down);
    expect(auth.loading, isFalse);
    expect(auth.user?.username, 'admin');
  });

  test('wygasła sesja i wylogowanie zapominają użytkownika', () async {
    await start(signedInAs(admin));
    expect((await start(signedInAs(null, acceptsAdmin: false))).user, isNull);
    expect((await start(down)).user, isNull);

    final auth = await start(signedInAs(admin));
    await auth.logout();
    expect((await start(down)).user, isNull);
  });
}

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cdb_client/core/api.dart';
import 'package:cdb_client/core/api_client.dart';
import 'package:cdb_client/core/models.dart';
import 'package:cdb_client/core/session.dart';
import 'package:cdb_client/features/account/login_page.dart';
import 'package:cdb_client/features/analyzer/analyzer_page.dart';
import 'package:cdb_client/features/bidding/bidding_page.dart';
import 'package:cdb_client/features/bidding/manage_systems_page.dart';
import 'package:cdb_client/features/duo/duo_page.dart';
import 'package:cdb_client/features/home/home_page.dart';
import 'package:cdb_client/features/practice/practice_page.dart';
import 'package:cdb_client/features/preview/preview_page.dart';
import 'package:cdb_client/features/preview/tree_layout.dart';
import 'package:cdb_client/features/preview/tree_painter.dart';
import 'package:cdb_client/features/preview/tree_scene.dart';
import 'package:cdb_client/features/saved_deals/saved_deals_page.dart';
import 'package:cdb_client/features/saved_deals/shared_deals_page.dart';
import 'package:cdb_client/features/simulation/logic.dart';
import 'package:cdb_client/features/simulation/simulation_page.dart';
import 'package:cdb_client/features/trio/trio_page.dart';
import 'package:cdb_client/shell/navigation.dart';
import 'package:cdb_client/ui/settings.dart';
import 'package:cdb_client/ui/suits.dart';
import 'package:cdb_client/ui/theme.dart';
import 'package:cdb_client/ui/tiles.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Ekrany na telefonie (360 × 780) z podstawionym serwerem: każdy ma się narysować bez błędu układu i przejść główną ścieżkę.

Map<String, dynamic> _bid(String bidder, String type, String color, int? value, String label, {String? nodeId, String? explanation}) => {
  'index': 0,
  'bidder': bidder,
  'type': type,
  'color': color,
  'value': value,
  'isFromSystem': nodeId != null,
  'label': label,
  'explanation': explanation,
  'nodeId': nodeId,
};

Map<String, dynamic> _deal() {
  final generated = generateDeals(1, 'widget');
  final hands = [
    for (final hand in generated.first['hands'] as List)
      {...(hand as Map<String, dynamic>), 'points': 10, 'pointsNt': 11, 'spades': 4, 'hearts': 3, 'diamonds': 3, 'clubs': 3},
  ];
  return {
    'index': 0,
    'dealer': 'North',
    'hands': hands,
    'bidding': [
      _bid('North', 'Submit', 'Clubs', 1, '1♣', nodeId: 'o1', explanation: '12-14 PC'),
      _bid('East', 'Submit', 'Diamonds', 1, '1♦'),
      _bid('South', 'Submit', 'Hearts', 1, '1♥', nodeId: 'r1'),
      _bid('West', 'Double', 'NoColor', null, 'X'),
      _bid('North', 'Submit', 'Hearts', 4, '4♥', nodeId: 'r2'),
      _bid('East', 'Pass', 'NoColor', null, 'Pas'),
      _bid('South', 'Pass', 'NoColor', null, 'Pas'),
      _bid('West', 'Pass', 'NoColor', null, 'Pas'),
    ],
    'contract': {
      'passed': false,
      'declarer': 'North',
      'value': 4,
      'color': 'Hearts',
      'isDoubled': false,
      'isRedoubled': false,
      'label': '4♥',
      'pairPoints': 25,
      'trumpCount': 8,
    },
    'error': null,
  };
}

const _summary = {
  'id': 's1',
  'name': 'WJ Jassem z bardzo długą nazwą systemu',
  'rootCount': 4,
  'bidCount': 5,
  'modifiedUtc': '2026-12-01T10:00:00Z',
  'isSeed': false,
  'forkedFromId': 'seed',
  'forkedFromName': 'WJ Jassem',
  'seedUpdateAvailable': true,
};

final _system = {
  'systemName': 'WJ Jassem',
  'roots': [
    {
      'name': 'Otwarcia',
      'bids': [
        {
          'nodeId': 'o1',
          'type': 'Submit',
          'color': 'Clubs',
          'value': 1,
          'condition': '12-14 PC, zrównoważona albo 5+ tr',
          'openerBid': true,
          'pointsRange': {'lower': 12, 'upper': 14},
          'nextBids': [
            {
              'nodeId': 'r1',
              'type': 'Submit',
              'color': 'Hearts',
              'value': 1,
              'condition': '4+ ki, 6+ PC',
              'convention': 'Transfer',
              'openerBid': false,
              'gameForcing': true,
              'interjections': [
                {'type': 'Submit', 'color': 'Diamonds', 'value': 1},
              ],
              'nextBids': [],
            },
            {'nodeId': 'r3', 'type': 'Submit', 'color': 'NoTrump', 'value': 1, 'condition': '6-10 PC', 'openerBid': false, 'nextBids': []},
          ],
        },
        {'nodeId': 'o2', 'type': 'Submit', 'color': 'NoTrump', 'value': 1, 'condition': '15-17 PC', 'convention': 'Stayman', 'openerBid': true, 'nextBids': []},
      ],
    },
    {
      'name': 'Obrona',
      'bids': [
        {
          'nodeId': 'd1',
          'type': 'Double',
          'color': 'NoColor',
          'value': null,
          'condition': 'wywoławcza',
          'openerBid': true,
          'interjections': [
            {'type': 'Submit', 'color': 'Clubs', 'value': 1},
          ],
          'nextBids': [],
        },
      ],
    },
    {'name': 'Konwencje', 'bids': []},
    {'name': 'Reguły', 'bids': []},
  ],
};

Map<String, dynamic> _savedSummary() => {
  'id': 'd1',
  'name': '4♥ N · rozdanie 1',
  'contract': '4♥ N',
  'level': 4,
  'color': 'Hearts',
  'declarer': 'North',
  'tags': ['wtrącenie', 'końcówka'],
  'comment': 'Ciekawe rozdanie do omówienia z partnerem.',
  'dealer': 'North',
  'vulnerability': 'NorthSouth',
  'savedUtc': '2026-12-02T18:30:00Z',
};

Map<String, dynamic> _practice({bool finished = false}) => {
  'state': 'opaque',
  'dealIndex': 0,
  'dealer': 'North',
  'vulnerability': 'None',
  'player': 'South',
  'playerHand': (_deal()['hands'] as List)[2],
  'bidding': (_deal()['bidding'] as List).take(2).toList(),
  'warnings': [
    {
      'bidIndex': 1,
      'bid': {'type': 'Submit', 'color': 'Hearts', 'value': 1, 'label': '1♥'},
      'promised': '4+ ki, 6+ PC',
      'suggested': {'type': 'Pass', 'color': 'NoColor', 'value': null, 'label': 'Pas'},
      'suggestedMeaning': 'za mało punktów',
    },
  ],
  'playerToBid': true,
  'legal': {
    'minimumLevel': {'Clubs': 2, 'Diamonds': 2, 'Hearts': 1, 'Spades': 1, 'NoTrump': 1},
    'canDouble': true,
    'canRedouble': false,
  },
  'finished': finished,
  'result': finished ? _deal() : null,
  'error': null,
};

Map<String, dynamic> _call(String color, int value) => {'type': 'Submit', 'color': color, 'value': value};

final _digest = {
  'systemId': 's1',
  'name': 'WJ Jassem',
  'summary': 'Trefl wieloznaczny, starsze od pięciu kart',
  'openings': [
    {
      'calls': [_call('Clubs', 1)],
      'meanings': ['12-14 PC, zrównoważona', '18+ PC'],
    },
    {
      'calls': [_call('Diamonds', 1)],
      'meanings': ['12-17 PC, 4+ kart'],
    },
    {
      'calls': [_call('Hearts', 1)],
      'meanings': ['12-17 PC, 5+ kart'],
    },
  ],
  'sections': [
    {
      'title': 'Otwarcia na wysokości trzech',
      'cards': [
        {
          'calls': [_call('Clubs', 3), _call('Hearts', 3)],
          'title': 'Blok',
          'meanings': ['0-11 PC, 7+ kart w kolorze'],
        },
        {
          'calls': [
            {'type': 'Pass', 'color': 'NoColor'},
          ],
          'title': 'Lambda',
          'meanings': ['0-7 PC albo 13+ PC, i jeszcze tyle słów, żeby na pewno zajęły więcej niż jedną linijkę karty'],
        },
      ],
      'tags': [],
    },
    {
      'title': 'Konwencje',
      'cards': [],
      'tags': ['Stayman', 'Transfer'],
    },
  ],
};

Map<String, dynamic> _friend(String name, String presence) => {'friendshipId': 'f-$name', 'userId': 'u-$name', 'username': name, 'presence': presence};

/// Stół we troje w danej fazie, widziany przez gospodarza. Tak jak serwer pomija to, czego nie ma.
Map<String, dynamic> _trio(String phase, {bool ready = false, int number = 1}) {
  final deal = _deal();
  final contract = deal['contract'];
  return {
    'sessionId': 't1',
    'version': 1,
    'phase': phase,
    'rounds': 3,
    'you': 0,
    'players': [
      {
        'userId': 'u0',
        'name': 'Antoni z długim nazwiskiem',
        'isHost': true,
        'connected': true,
        'ready': ready,
        'systemId': 's1',
        'systemName': 'WJ Jassem',
        'points': 5,
      },
      {'userId': 'u1', 'name': 'Ania', 'isHost': false, 'connected': true, 'ready': false, 'points': -5},
      {'userId': 'u2', 'name': 'Marek', 'isHost': false, 'connected': false, 'ready': false, 'points': 0},
      if (phase != 'Lobby') {'name': 'Bot', 'isHost': false, 'connected': true, 'ready': true, 'points': 0},
    ].take(phase == 'Lobby' ? 2 : 4).toList(),
    'invited': [
      if (phase == 'Lobby') {'id': 'i1', 'sessionId': 't1', 'fromUserId': 'u0', 'fromName': 'Antoni', 'toUserId': 'u2', 'toName': 'Marek', 'rounds': 3},
    ],
    if (phase != 'Lobby')
      'deal': {
        'number': number,
        'dealer': 'North',
        'vulnerability': 'None',
        'players': [0, 1, 2, 3],
        if (phase != 'Cards' || ready) 'hand': (deal['hands'] as List).first,
        'bidding': phase == 'Cards' ? <Object>[] : (deal['bidding'] as List).take(phase == 'Auction' ? 4 : 8).toList(),
        if (phase == 'Auction') ...{'waiting': 'North', 'legal': _practice()['legal']},
        if (phase == 'Play' || phase == 'Result')
          'play': {
            'contract': contract,
            'declarer': 'North',
            'dummy': 'South',
            'leader': 'East',
            'lead': {'value': 'Ace', 'color': 'Spades', 'label': 'A♠'},
            'moved': 2,
            'movedTo': 'West',
            'players': [0, 1, 3, 2],
          },
        if (phase == 'Result')
          'result': {
            'deal': deal,
            'tricks': 9,
            'solvedTricks': 10,
            'score': -50,
            'solvedScore': 420,
            'parScore': 420,
            'parContracts': ['4♥ N'],
            'points': [
              for (var player = 0; player < 4; player++) {'auction': 0, 'play': player.isEven ? -10 : 10},
            ],
          },
      },
    'history': [
      if (phase != 'Lobby')
        {
          'number': 1,
          'contract': contract,
          'tricks': 9,
          'points': [5, -5, 0, 0],
        },
    ],
  };
}

http.Response _json(Object body, [int status = 200]) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status, headers: {'content-type': 'application/json; charset=utf-8'});

final _server = MockClient((request) async {
  final path = request.url.path;
  final method = request.method;
  if (path == '/app/api/auth/me') {
    return http.Response('', 401);
  }
  if (path == '/app/api/auth/csrf') {
    return _json({'token': 't'});
  }
  if (path == '/app/api/bidding-systems' && method == 'GET') {
    return _json([_summary]);
  }
  if (path == '/app/api/bidding-systems/seeds') {
    return _json([
      {..._summary, 'id': 'seed', 'name': 'WJ Jassem', 'isSeed': true, 'forkedFromId': null, 'forkedFromName': null, 'seedUpdateAvailable': false},
    ]);
  }
  if (path == '/app/api/bidding-systems/s1/digest') {
    return _json(_digest);
  }
  if (path == '/app/api/bidding-systems/s1') {
    return _json(_system);
  }
  if (path == '/app/api/bidding-systems/validate') {
    return _json([
      {
        'severity': 'Warning',
        'message': 'Opis mówi 6+ PC, a zakres nie.',
        'path': 'Otwarcia > 1♣ > 1♥',
        'nodeId': 'r1',
        'repair': {'field': 'pointsRange', 'bound': 'lower', 'value': 6},
      },
    ]);
  }
  if (path == '/app/api/deals' && method == 'GET') {
    return _json({
      'deals': [_savedSummary()],
      'total': 120,
      'page': 1,
      'pageSize': 50,
    });
  }
  if (path == '/app/api/deals/shared') {
    return _json({
      'deals': [
        {'shareId': 'sh1', 'deal': _savedSummary(), 'sharedBy': 'Ania', 'sharedUtc': '2026-12-03T10:00:00Z'},
      ],
      'total': 1,
      'page': 1,
      'pageSize': 50,
    });
  }
  if (path == '/app/api/deals/tags') {
    return _json([
      {'tag': 'wtrącenie', 'count': 3},
    ]);
  }
  if (path == '/app/api/deals/d1') {
    return _json({'summary': _savedSummary(), 'deal': _deal()});
  }
  if (path == '/app/api/friends') {
    return _json({
      'friends': [_friend('Ania', 'Online'), _friend('Bartek', 'Offline')],
      'incoming': [_friend('Celina', 'Offline')],
      'outgoing': [_friend('Darek', 'Offline')],
    });
  }
  if (path == '/app/api/simulation/bidding') {
    return _json({
      'systemName': 'WJ Jassem',
      'dealCount': 1,
      'failedCount': 0,
      'deals': [_deal()],
    });
  }
  if (path == '/app/api/practice/deal') {
    return _json(_practice());
  }
  if (path == '/app/api/practice/bid') {
    return _json(_practice(finished: true));
  }
  if (path == '/app/api/analysis/dds') {
    return _json({
      'dealer': 'North',
      'vulnerability': 'None',
      'table': [
        for (final position in ['North', 'East', 'South', 'West'])
          for (final color in ['Clubs', 'Diamonds', 'Hearts', 'Spades', 'NoTrump']) {'declarer': position, 'color': color, 'tricks': 9, 'level': 3, 'down': 0},
      ],
      'parScore': 420,
      'parPair': 'NorthSouth',
      'best': null,
      'parContracts': [],
      'bestNs': {
        'pair': 'NorthSouth',
        'declarer': 'North',
        'level': 4,
        'color': 'Hearts',
        'tricks': 10,
        'score': 420,
        'isSacrifice': false,
        'isDefence': false,
        'label': '4♥',
      },
      'bestEw': null,
      'diffNs': {'pair': 'NorthSouth', 'points': 0, 'reason': 'None'},
      'diffEw': null,
      'played': null,
    });
  }
  return http.Response('Nie ma: $method $path', 404);
});

/// Domyślne pismo testów ma każdy znak szeroki na em, więc nic by się nie mieściło.
Future<void> _loadFonts() async {
  for (final (family, file) in [
    ('Inconsolata', 'Inconsolata-Variable'),
    ('Kode Mono', 'KodeMono-Variable'),
    ('Suits Inconsolata', 'Suits-Inconsolata'),
    ('Suits KodeMono', 'Suits-KodeMono'),
  ]) {
    final bytes = File('assets/fonts/$file.ttf').readAsBytesSync();
    await (FontLoader(family)..addFont(Future.value(ByteData.view(bytes.buffer)))).load();
  }
}

Future<void> _pumpPage(WidgetTester tester, Widget page, {AppFont font = AppFont.kodeMono, bool light = false}) async {
  tester.view.physicalSize = const Size(360, 780);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  SharedPreferences.setMockInitialValues({'cdb.font': font.name, 'cdb.light': light});
  final api = Api(await ApiClient.create(httpClient: _server));
  final auth = AuthController(api);
  final settings = AppSettings(await SharedPreferences.getInstance());

  await tester.pumpWidget(
    MultiProvider(
      providers: [
        Provider<Api>.value(value: api),
        ChangeNotifierProvider<AppSettings>.value(value: settings),
        ChangeNotifierProvider<AuthController>.value(value: auth),
        ChangeNotifierProvider<RealtimeController>(create: (_) => RealtimeController(api, auth)),
      ],
      child: Consumer<AppSettings>(
        builder: (_, settings, _) => MaterialApp(
          theme: buildTheme(font: settings.font, light: settings.light),
          themeAnimationStyle: AnimationStyle.noAnimation,
          navigatorKey: navigatorKey,
          home: page,
        ),
      ),
    ),
  );
  await _settle(tester);
}

/// Bez huba w teście listę znajomych trzeba pobrać samemu.
Future<void> _loadFriends(WidgetTester tester) async {
  final realtime = tester.element(find.byType(HomePage)).read<RealtimeController>();
  await tester.runAsync(realtime.refreshFriends);
  await _settle(tester);
}

/// Pokazuje element: zbudowany, ale poza ekranem - przewija do niego; jeszcze niezbudowany (leniwa lista) - przewija, aż powstanie.
Future<void> _reveal(WidgetTester tester, Finder finder, Finder scrollable) async {
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(finder, 200, scrollable: scrollable);
  }
  await tester.ensureVisible(finder.first);
  await tester.pump(const Duration(milliseconds: 300));
}

/// Kółka kręcą się bez końca, więc „poczekaj, aż wszystko stanie" nie ma końca - czeka się kawałkami.
Future<void> _settle(WidgetTester tester, [int steps = 10]) async {
  for (var step = 0; step < steps; step++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  setUpAll(_loadFonts);

  test('znaki kolorów: ta sama wysokość, rysunek od krawędzi do krawędzi', () {
    final files = Directory('assets/suits').listSync().whereType<File>().toList();
    expect(files, hasLength(5));
    for (final file in files) {
      final svg = file.readAsStringSync();
      final box = RegExp(r'viewBox="0 0 (\d+) 100"').firstMatch(svg)!;
      final numbers = [for (final match in RegExp(r'[\d.]+').allMatches(RegExp(' d="([^"]+)"').firstMatch(svg)![1]!)) double.parse(match[0]!)];
      final xs = [for (var i = 0; i < numbers.length; i += 2) numbers[i]]..sort();
      final ys = [for (var i = 1; i < numbers.length; i += 2) numbers[i]]..sort();
      expect((xs.first, xs.last, ys.first, ys.last), (0.0, double.parse(box[1]!), 0.0, 100.0), reason: file.path);
    }
  });

  // Gęstość emulatora i ułamkowe położenie - to na nich znaki wisiały o piksel nad linią pisma.
  for (final font in AppFont.values) {
    testWidgets('znaki kolorów stoją na linii pisma jak litery: ${font.family}', (tester) async {
      tester.view.physicalSize = const Size(2000, 1200);
      tester.view.devicePixelRatio = 2.625;
      addTearDown(tester.view.reset);
      final area = GlobalKey();
      final marks = suitNames.keys.where((suit) => suit != 'NoColor').toList();
      for (final (size, weight, shift) in [
        (14.0, FontWeight.w400, 0.0),
        (14.0, FontWeight.w700, 0.3),
        (16.0, FontWeight.w700, 0.55),
        (22.0, FontWeight.w400, 0.8),
      ]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: buildTheme(font: font, light: false),
            home: Material(
              child: RepaintBoundary(
                key: area,
                child: Padding(
                  padding: EdgeInsets.only(top: 10 + shift),
                  child: Text.rich(
                    TextSpan(
                      style: TextStyle(fontSize: size, fontWeight: weight),
                      children: [
                        for (final suit in marks) ...[const TextSpan(text: 'E '), suitSpan(suit, size), const TextSpan(text: ' ')],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        final boundary = area.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await tester.runAsync(() => boundary.toImage(pixelRatio: 2.625));
        final pixels = (await tester.runAsync(() => image!.toByteData()))!;
        // Kolejne kształty w wierszu: przedziały kolumn, w których coś jest, z górą i dołem.
        final shapes = <(int, int)>[];
        (int, int)? open;
        for (var x = 0; x < image!.width; x++) {
          int? top, bottom;
          for (var y = 0; y < image.height; y++) {
            final at = (y * image.width + x) * 4;
            if ([0, 1, 2].any((channel) => pixels.getUint8(at + channel) > 128) && pixels.getUint8(at + 3) > 128) {
              top ??= y;
              bottom = y;
            }
          }
          if (top != null) {
            open = open == null ? (top, bottom!) : (top < open.$1 ? top : open.$1, bottom! > open.$2 ? bottom : open.$2);
          } else if (open != null) {
            shapes.add(open);
            open = null;
          }
        }
        // Między N i T jest prześwit, więc bez atu to dwa kształty.
        expect(shapes, hasLength(marks.length * 2 + 1), reason: '$size $weight');
        expect({for (final shape in shapes) shape.$2}, hasLength(1), reason: 'wspólny dół, $size $weight: $shapes');
        final tops = [for (final shape in shapes) shape.$1]..sort();
        expect(tops.last - tops.first, lessThanOrEqualTo(1), reason: 'wspólna góra, $size $weight: $shapes');
      }
    });
  }

  testWidgets('logowanie', (tester) async {
    await _pumpPage(tester, const LoginPage());
    expect(find.text('Zaloguj się'), findsWidgets);
    expect(find.text('Serwer'), findsNothing);
    await tester.tap(find.text('Zarejestruj się'));
    await _settle(tester);
    expect(find.text('Nazwa wyświetlana (opcjonalnie)'), findsOneWidget);
  });

  testWidgets('shell: pasek i palec przełączają pięć widoków', (tester) async {
    await _pumpPage(tester, const HomePage());
    await _loadFriends(tester);
    expect(find.text('Graj'), findsOneWidget);
    expect(find.text('Podgląd'), findsOneWidget);
    expect(find.text('Dodaj'), findsNothing);

    for (final (tab, content) in [('Analiza', 'Zdjęcie stołu'), ('Znajomi', 'Zaproszenia'), ('Systemy', '5 odzywek'), ('Trening', 'Pełna gra')]) {
      await tester.tap(find.text(tab));
      await _settle(tester);
      expect(find.text(content), findsOneWidget);
      expect(find.text('Dodaj'), tab == 'Znajomi' ? findsOneWidget : findsNothing);
    }

    await tester.fling(find.text('Pełna gra'), const Offset(300, 0), 1000);
    await _settle(tester);
    expect(find.text('Graj'), findsOneWidget);
  });

  testWidgets('shell: lista systemów kończy się przyciskiem, a otwarty widok przykrywa shell', (tester) async {
    await _pumpPage(tester, const HomePage());
    await tester.tap(find.text('Systemy'));
    await _settle(tester);
    await _reveal(tester, find.text('Nowy'), find.byType(Scrollable).last);
    expect(tester.getBottomLeft(find.text('Nowy')).dy, lessThan(tester.getTopLeft(find.text('Trening')).dy));

    unawaited(goTo(const ManageSystemsPage(), ManageSystemsPage.routeName));
    await _settle(tester);
    expect(find.text('Trening'), findsNothing);
    await tester.tap(find.byTooltip('Wstecz'));
    await _settle(tester);
    expect(find.text('Trening'), findsOneWidget);
  });

  testWidgets('shell mieści się na małym telefonie z powiększonym tekstem', (tester) async {
    await _pumpPage(tester, const HomePage());
    tester.view.physicalSize = const Size(320, 568);
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await _settle(tester);
    for (final tab in ['Analiza', 'Systemy', 'Trening', 'Znajomi', 'Gra']) {
      await tester.tap(find.text(tab));
      await _settle(tester);
    }
  });

  testWidgets('karta systemu: warianty pod sobą, konwencja przy odzywce, zmiana systemu', (tester) async {
    await _pumpPage(tester, const HomePage());
    Rect card(String text) => tester.getRect(find.ancestor(of: find.text(text), matching: find.byType(FactCard)));

    expect(find.text('WJ Jassem'), findsOneWidget);
    expect(card('18+ PC'), card('12-14 PC, zrównoważona'));
    expect(card('12-17 PC, 4+ kart').top, greaterThan(card('18+ PC').bottom));
    await _reveal(tester, find.text('Stayman, Transfer'), find.byType(Scrollable).last);
    expect(find.textContaining('Blok', findRichText: true), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Zmień system'));
    await _settle(tester);
    expect(find.text(_summary['name'] as String), findsOneWidget);
  });

  testWidgets('podgląd: palec chodzi po drzewie, stuknięcie pokazuje szczegóły', (tester) async {
    await _pumpPage(tester, const HomePage());
    await tester.tap(find.text('Podgląd'));
    await _settle(tester);
    final scene = find.byType(TreeScene);
    Finder called(String label) => find.bySemanticsLabel('Licytacja: $label');
    Future<void> swipe(Offset way) async {
      await tester.timedDrag(scene, way, const Duration(milliseconds: 300));
      await _settle(tester);
    }

    expect(find.text('Przesuń w dół, żeby wybrać otwarcie.'), findsOneWidget);
    await swipe(const Offset(0, 150));
    expect(called('1♣'), findsOneWidget);
    expect(find.text('Partner'), findsOneWidget);
    expect(find.text('14'), findsOneWidget);

    await swipe(const Offset(0, 150));
    expect(called('1NT'), findsOneWidget);
    expect(find.text('6-10 PC'), findsOneWidget);
    await swipe(const Offset(0, -150));
    expect(called('1NT'), findsNothing);

    await swipe(const Offset(-120, 0));
    expect(called('1NT'), findsOneWidget);
    expect(called('1♣'), findsNothing);
    expect(find.text('Partner · Stayman'), findsOneWidget);
    // Kto inny otwiera, więc licytacja zaczyna się od początku.
    await tester.tap(find.text('Otwiera partner'));
    await _settle(tester);
    expect(find.text('Otwierasz ty'), findsOneWidget);
    expect(find.text('Przesuń w dół, żeby wybrać otwarcie.'), findsOneWidget);
    await swipe(const Offset(0, 150));
    await swipe(const Offset(-120, 0));
    expect(find.text('Ty · Stayman'), findsOneWidget);

    // Poza drzewo nie da się wyjść.
    await swipe(const Offset(-120, 0));
    await swipe(const Offset(0, 150));
    expect(called('1NT'), findsOneWidget);

    await tester.tapAt(tester.getCenter(scene) + const Offset(0, 130));
    await _settle(tester);
    expect(find.text('Przejdź tutaj'), findsNothing);
    expect(find.text('15-17 PC'), findsNWidgets(2));
    await tester.tapAt(const Offset(180, 20));
    await _settle(tester);

    // Sąsiadka z tego samego poziomu też pokazuje znaczenie.
    await tester.tapAt(tester.getCenter(scene) + const Offset(-93, 143));
    await _settle(tester);
    expect(find.text('12-14 PC, zrównoważona albo 5+ tr'), findsOneWidget);
    await tester.tap(find.text('Przejdź tutaj'));
    await _settle(tester);
    expect(called('1♣'), findsOneWidget);

    // Licytacja cofa od razu o dowolną liczbę odzywek, a cofanie systemu nie wyrzuca z widoku.
    await swipe(const Offset(0, 150));
    expect(called('1NT'), findsOneWidget);
    await tester.tap(called('1♣'));
    await _settle(tester);
    expect(called('1NT'), findsNothing);

    // Przytrzymana wybrana odzywka odsłania znaczenia następnych i chowa całą resztę, a puszczona - wraca.
    double shown(Finder finder) => tester.widget<Opacity>(find.ancestor(of: finder, matching: find.byType(Opacity)).first).opacity;
    final hold = await tester.startGesture(tester.getCenter(scene) + const Offset(0, 145));
    await tester.pump(const Duration(milliseconds: 350));
    expect(tester.state<TreeSceneState>(scene).widget.reveal.isAnimating, isFalse);
    await tester.pump(const Duration(milliseconds: 60));
    expect(tester.state<TreeSceneState>(scene).widget.reveal.isAnimating, isTrue);
    await _settle(tester);
    for (final hidden in [find.text('Otwierasz ty'), find.text('Partner min.'), called('1♣')]) {
      expect(shown(hidden), 0);
    }
    expect(tester.state<TreeSceneState>(scene).widget.reveal.value, 1);
    await hold.up();
    await _settle(tester);
    expect(shown(find.text('Otwierasz ty')), 1);
    expect(tester.state<TreeSceneState>(scene).widget.reveal.value, 0);
    expect(called('1♣'), findsOneWidget);

    // Jeden długi ruch w górę wraca przez całą licytację.
    await swipe(const Offset(0, 150));
    expect(called('1NT'), findsOneWidget);
    await swipe(const Offset(0, -320));
    expect(called('1♣'), findsNothing);

    // W trakcie wchodzenia w głąb ruch w lewo wybiera wyższą odzywkę, tak jak na jednym poziomie.
    await swipe(const Offset(-40, 160));
    expect(called('1NT'), findsOneWidget);
    await swipe(const Offset(0, -150));

    // Stuknięcie w następną odzywkę od razu do niej przechodzi.
    final box = tester.getRect(scene);
    final view = TreeView(box.size);
    final state = tester.state<TreeSceneState>(scene);
    final first = state.widget.start.next.first;
    await tester.tapAt(box.topLeft + view.rectOf(layoutOf(state.widget.start)[first]!).center);
    await _settle(tester);
    expect(called('1♣'), findsOneWidget);
    expect(find.text('Przejdź tutaj'), findsNothing);
    await tester.binding.handlePopRoute();
    await _settle(tester);
    expect(scene, findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Wstecz'));
    await _settle(tester);
    expect(find.text('Podgląd'), findsOneWidget);
  });

  testWidgets('podgląd mieści się na małym telefonie z powiększonym tekstem', (tester) async {
    await _pumpPage(tester, const PreviewPage(systemId: 's1'));
    tester.view.physicalSize = const Size(320, 568);
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await _settle(tester);
    await tester.timedDrag(find.byType(TreeScene), const Offset(0, 150), const Duration(milliseconds: 300));
    await _settle(tester);
    expect(find.bySemanticsLabel('Licytacja: 1♣'), findsOneWidget);
  });

  testWidgets('wiersz listy: długa nazwa nie urywa się na spacji ani nawiasie', (tester) async {
    await _pumpPage(tester, const Scaffold(body: ListCard(title: 'Standard American (Yellow Card) z bardzo długim dopiskiem', onTap: null)));
    final shown = tester.widget<Text>(find.textContaining('Standard')).data!;
    expect(shown, matches(RegExp(r'[\p{L}\p{N}]…$', unicode: true)));
    expect('('.allMatches(shown).length, ')'.allMatches(shown).length);
  });

  testWidgets('ustawienia: motyw i czcionka zmieniają się na żywo i zostają zapamiętane', (tester) async {
    await _pumpPage(tester, const HomePage(), font: AppFont.inconsolata);
    ThemeData theme() => Theme.of(tester.element(find.text('Gra')));
    expect((theme().colorScheme.surface, theme().colorScheme.onSurface), (AppColors.black, AppColors.white));
    await tester.tap(find.byTooltip('Ustawienia'));
    await _settle(tester);
    await tester.tap(find.text('Jasny'));
    await tester.tap(find.text('Kode Mono'));
    await _settle(tester);
    expect((theme().colorScheme.surface, theme().colorScheme.onSurface), (AppColors.white, AppColors.black));
    expect(theme().textTheme.bodyMedium!.fontFamily, 'Kode Mono');
    expect(find.text('Czcionka'), findsOneWidget);

    final restored = AppSettings(await SharedPreferences.getInstance());
    expect((restored.font, restored.light), (AppFont.kodeMono, true));
  });

  // Czerń, biel i kolory kart, żadnych zaokrągleń ani cieni - na każdym ekranie, który da się narysować bez huba.
  for (final light in [false, true]) {
    testWidgets('monochrom: ${light ? 'jasny' : 'ciemny'}', (tester) async {
      final allowed = {AppColors.black, AppColors.white, Colors.transparent};
      for (final page in const [
        LoginPage(),
        HomePage(),
        SimulationPage(),
        PracticePage(),
        BiddingPage(systemId: 's1'),
        ManageSystemsPage(),
        SavedDealsPage(),
        AnalyzerPage(dealId: 'd1'),
        PreviewPage(systemId: 's1'),
      ]) {
        // Szersze pismo i tak sprawdzają pozostałe testy.
        await _pumpPage(tester, page, font: AppFont.inconsolata, light: light);
        await _settle(tester);
        expect(Theme.of(tester.element(find.byType(Scaffold).first)).colorScheme.surface, light ? AppColors.white : AppColors.black);
        for (final widget in tester.allWidgets) {
          if (widget is DecoratedBox && widget.decoration is BoxDecoration) {
            final box = widget.decoration as BoxDecoration;
            expect(allowed, contains(box.color ?? AppColors.black), reason: '$page: $box');
            expect([box.borderRadius, box.boxShadow, box.gradient], everyElement(isNull), reason: '$page: $box');
            expect(box.shape, BoxShape.rectangle);
          }
          if (widget is RichText) {
            expect(widget.text.toPlainText(includePlaceholders: false), isNot(matches(RegExp('[♠♥♦♣♤♡♢♧]'))), reason: '$page');
            expect(allowed, contains(widget.text.style?.color ?? AppColors.white), reason: '$page: ${widget.text.toPlainText()}');
          }
          if (widget is Material) {
            expect(allowed, contains(widget.color ?? AppColors.black), reason: '$page: $widget');
          }
        }
      }
    });
  }

  testWidgets('social: zaproszenia, znajomi i co można z nimi zrobić', (tester) async {
    await _pumpPage(tester, const HomePage());
    await _loadFriends(tester);
    await tester.tap(find.text('Znajomi'));
    await _settle(tester);
    expect(find.text('zaprasza cię'), findsOneWidget);
    await tester.tap(find.text('Ania'));
    await _settle(tester);
    expect(find.text('Zaproś do gry'), findsOneWidget);
    await tester.tap(find.text('Ćwiczcie razem licytację'));
    await _settle(tester);
    expect(find.text('Ćwiczenie we dwoje'), findsOneWidget);
  });

  testWidgets('gra we troje: każdy etap', (tester) async {
    await _pumpPage(tester, const TrioPage());
    expect(find.text('Załóż stół'), findsOneWidget);
    final realtime = tester.element(find.byType(TrioPage)).read<RealtimeController>();
    Future<void> show(Map<String, dynamic> state) async {
      realtime.trio = TrioState(state);
      realtime.clearTrioEnded();
      await _settle(tester);
    }

    Future<void> expectBelow(Finder finder) async {
      await _reveal(tester, finder, find.byType(Scrollable).last);
      expect(finder, findsWidgets);
    }

    await show(_trio('Lobby'));
    expect(find.text('zaproszenie wysłane'), findsOneWidget);

    await show(_trio('Cards'));
    for (final value in ['A', 'K', 'Q']) {
      await _reveal(tester, find.bySemanticsLabel('$value pik'), find.byType(Scrollable).last);
      await tester.tap(find.bySemanticsLabel('$value pik'));
    }
    await _settle(tester);
    expect(find.textContaining('3 z 13'), findsOneWidget);
    await show(_trio('Cards', ready: true));
    expect(find.textContaining('Karty wpisują jeszcze: Ania, Marek'), findsOneWidget);

    await show(_trio('Auction'));
    await expectBelow(find.text('Twoja odzywka'));
    await show(_trio('Play'));
    expect(find.textContaining('zamienia się miejscami z botem', findRichText: true), findsOneWidget);
    await expectBelow(find.text('Zapisz wynik'));
    await show(_trio('Result'));
    expect(find.text('Wynik rozdania 1'), findsOneWidget);
    expect(find.text('50 dla EW · lewy: 9'), findsOneWidget);
    await expectBelow(find.text('Punkty w grze (IMP)'));
    await show(_trio('Result', number: 3));
    expect(find.text('Punkty w grze (IMP)'), findsOneWidget);
    expect(find.bySemanticsLabel('Następne rozdanie'), findsNothing);
  });

  testWidgets('symulacja: konfiguracja, przebieg, filtry, analiza DDS, zapis', (tester) async {
    await _pumpPage(tester, const SimulationPage());
    await tester.tap(find.text('Konfiguracja'));
    await _settle(tester);
    await tester.tap(find.text('System'));
    await _settle(tester);
    await tester.tap(find.text(_summary['name'] as String).last);
    await _settle(tester);
    await tester.tapAt(const Offset(180, 20));
    await _settle(tester);

    await tester.tap(find.bySemanticsLabel('Symuluj'));
    await _settle(tester, 20);
    expect(find.text('Rozdanie 1'), findsOneWidget);
    expect(find.textContaining('Para gra na 25 PC'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel(RegExp('Filtry')));
    await _settle(tester);
    expect(find.text('Otwarcie'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Zastosuj'));
    await tester.tapAt(const Offset(180, 20));
    await _settle(tester);

    await tester.tap(find.text('Analizuj…'));
    await _settle(tester, 20);
    expect(find.text('Wartość kontraktu'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Lewy'));
    await _settle(tester);
    expect(find.text('Ile lew biorą'), findsOneWidget);
    await tester.tapAt(const Offset(180, 20));
    await _settle(tester);

    await tester.tap(find.byTooltip('Zapisz rozdanie na swoim koncie'));
    await _settle(tester);
    expect(find.text('Zapisz i analizuj'), findsOneWidget);
  });

  testWidgets('ćwiczenie z botami: ustawienia, stół, koniec rozdania', (tester) async {
    await _pumpPage(tester, const PracticePage());
    expect(find.text('Co ćwiczymy?'), findsOneWidget);
    await tester.tap(find.text('Bez konwencji'));
    await _settle(tester);
    expect(find.textContaining('Transfer'), findsWidgets);
    await tester.tapAt(const Offset(180, 20));
    await _settle(tester);

    await _reveal(tester, find.text('Zaczynamy'), find.byType(Scrollable).first);
    await tester.tap(find.text('Zaczynamy'));
    await _settle(tester, 20);
    await _reveal(tester, find.text('Twoja odzywka'), find.byType(Scrollable).first);
    expect(find.text('Twoja odzywka'), findsWidgets);
    expect(find.text('Odzywka nie pasuje do ręki'), findsOneWidget);

    await _reveal(tester, find.bySemanticsLabel('1 kier'), find.byType(Scrollable).first);
    await tester.tap(find.bySemanticsLabel('1 kier'));
    await _settle(tester, 20);
    expect(find.text('Rozdanie 1'), findsOneWidget);
  });

  testWidgets('edytor systemu: drzewo, edycja, menu, walidacja', (tester) async {
    await _pumpPage(tester, const BiddingPage(systemId: 's1'));
    await _settle(tester, 20);
    expect(find.text('Otwarcia'), findsOneWidget);
    expect(find.textContaining('15-17 PC', findRichText: true), findsOneWidget);

    await tester.longPress(find.textContaining('15-17 PC', findRichText: true));
    await _settle(tester);
    expect(find.text('Edycja odzywki'), findsOneWidget);
    expect(find.text('Znaczenie'), findsOneWidget);
    await _reveal(tester, find.text('Figury w kolorach'), find.descendant(of: find.byType(DraggableScrollableSheet), matching: find.byType(Scrollable)).first);
    expect(find.text('Figury w kolorach'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Gotowe'));
    await _settle(tester);

    await tester.tap(find.bySemanticsLabel('Gałąź'));
    await _settle(tester);
    expect(find.text('Wyczyść nieosiągalne'), findsOneWidget);
    await tester.tap(find.text('Sortuj'));
    await _settle(tester);
    expect(find.textContaining('Zapisz *'), findsNothing); // słowo może być schowane - zostaje w dostępności
    expect(find.bySemanticsLabel('Zapisz *'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('WJ Jassem').last);
    await _settle(tester);
    await tester.tap(find.bySemanticsLabel('Sprawdź'));
    await _settle(tester, 20);
    expect(find.textContaining('Wynik walidacji'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Napraw warunek'));
    await _settle(tester);
  });

  testWidgets('zarządzanie systemami', (tester) async {
    await _pumpPage(tester, const ManageSystemsPage());
    await _settle(tester);
    expect(find.text('system wzorcowy się zmienił'), findsOneWidget);
    await _reveal(tester, find.text('Kopiuj do siebie'), find.byType(Scrollable).first);
    expect(find.text('Kopiuj do siebie'), findsOneWidget);
  });

  testWidgets('zapisane i udostępnione rozdania', (tester) async {
    await _pumpPage(tester, const SavedDealsPage());
    await _settle(tester);
    expect(find.text('120 rozdań'), findsOneWidget);
    expect(find.byWidgetPredicate((widget) => widget is SuitedText && widget.text == '4♥ N · rozdanie 1'), findsOneWidget);
    expect(find.bySemanticsLabel('Następna strona'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Edytuj nazwę, tagi i komentarz'));
    await _settle(tester);
    expect(find.text('Edytuj zapisane rozdanie'), findsOneWidget);
    // W polu widać nasz znak, a wartość zostaje zwykłym tekstem.
    expect(tester.renderObject<RenderEditable>(find.byElementPredicate((e) => e.renderObject is RenderEditable).first).plainText, '4\uE003 N · rozdanie 1');
    expect(tester.widget<TextField>(find.byType(TextField).first).controller!.text, '4♥ N · rozdanie 1');

    await _pumpPage(tester, const SharedDealsPage());
    await _settle(tester);
    expect(find.textContaining('udostępnił(a) Ania'), findsOneWidget);
  });

  testWidgets('analiza rozdania i powtórka botami', (tester) async {
    await _pumpPage(tester, const AnalyzerPage(dealId: 'd1'));
    await _settle(tester, 20);
    await _reveal(tester, find.text('Komentarz'), find.byType(Scrollable).first);
    expect(find.text('Komentarz'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Powtórz licytację'));
    await _settle(tester, 20);
    await _reveal(tester, find.textContaining('Licytacja botów'), find.byType(Scrollable).first);
    expect(find.textContaining('Licytacja botów'), findsOneWidget);
  });

  testWidgets('wybór rozdania w analizie', (tester) async {
    await _pumpPage(tester, const AnalyzerPage());
    await _settle(tester);
    expect(find.textContaining('trybie replay'), findsOneWidget);
  });

  testWidgets('ćwiczenie we dwoje bez połączenia', (tester) async {
    await _pumpPage(tester, const DuoPage());
    await _settle(tester);
    expect(find.text('Ćwiczenie we dwoje'), findsOneWidget);
    expect(find.text('Łączę z serwerem…'), findsOneWidget);
  });
}

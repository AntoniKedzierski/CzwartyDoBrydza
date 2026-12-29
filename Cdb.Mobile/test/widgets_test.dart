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
import 'package:cdb_client/features/saved_deals/saved_deals_page.dart';
import 'package:cdb_client/features/saved_deals/shared_deals_page.dart';
import 'package:cdb_client/features/simulation/logic.dart';
import 'package:cdb_client/features/simulation/simulation_page.dart';
import 'package:cdb_client/features/trio/trio_page.dart';
import 'package:cdb_client/shell/navigation.dart';
import 'package:cdb_client/ui/palette.dart';
import 'package:cdb_client/ui/theme.dart';
import 'package:cdb_client/ui/tiles.dart';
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

Future<void> _loadFonts() async {
  final loader = FontLoader(appFont);
  for (final name in ['Regular', 'Bold', 'Light', 'ExtraBold']) {
    final bytes = File('assets/fonts/PlusJakartaSans-$name.ttf').readAsBytesSync();
    loader.addFont(Future.value(ByteData.view(bytes.buffer)));
  }
  await loader.load();
}

Future<void> _pumpPage(WidgetTester tester, Widget page) async {
  tester.view.physicalSize = const Size(360, 780);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  SharedPreferences.setMockInitialValues({});
  final api = Api(await ApiClient.create(httpClient: _server));
  final auth = AuthController(api);

  await tester.pumpWidget(
    MultiProvider(
      providers: [
        Provider<Api>.value(value: api),
        ChangeNotifierProvider<AuthController>.value(value: auth),
        ChangeNotifierProvider<RealtimeController>(create: (_) => RealtimeController(api, auth)),
      ],
      child: PaletteScope(
        builder: (_) => MaterialApp(theme: buildTheme(), navigatorKey: navigatorKey, home: page),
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
    expect(find.text('Zaproś'), findsOneWidget);
    expect(find.text('Dodaj'), findsNothing);

    for (final (tab, content) in [('Analiza', 'Zdjęcie stołu'), ('Social', 'Zaproszenia'), ('Systemy', '5 odzywek'), ('Trening', 'Pełna gra')]) {
      await tester.tap(find.text(tab));
      await _settle(tester);
      expect(find.text(content), findsOneWidget);
      expect(find.text('Dodaj'), tab == 'Social' ? findsOneWidget : findsNothing);
      expect(find.bySemanticsLabel('Ustawienia'), findsOneWidget);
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
    for (final tab in ['Analiza', 'Systemy', 'Trening', 'Social', 'Granie']) {
      await tester.tap(find.text(tab));
      await _settle(tester);
    }
  });

  testWidgets('paleta zmienia się na żywo, a widok zostaje ten sam', (tester) async {
    addTearDown(() => activePalette.value = palettes.first);
    await _pumpPage(tester, const HomePage());
    await tester.tap(find.text('Trening'));
    await _settle(tester);
    await tester.tap(find.byTooltip('Ustawienia'));
    await _settle(tester);
    for (final palette in palettes.reversed) {
      await tester.tap(find.text(palette.name));
      await _settle(tester);
      expect(activePalette.value, palette);
      expect(Theme.of(tester.element(find.text('Pełna gra'))).scaffoldBackgroundColor, palette.base);
      expect(tester.widget<Text>(find.text('Pełna gra')).style?.color, TileTone.primary.foreground);
      expect(find.text('PALETA'), findsOneWidget);
    }
  });

  testWidgets('karta systemu: warianty pod sobą, konwencja przy odzywce, karty upakowane w rzędy', (tester) async {
    await _pumpPage(tester, const HomePage());
    Rect card(String text) => tester.getRect(
      find.ancestor(
        of: find.byWidgetPredicate((widget) => widget is Text && (widget.data == text || widget.data == FactCard.unbroken(text))),
        matching: find.byType(FactCard),
      ),
    );

    expect(find.text('WJ Jassem'), findsOneWidget);
    expect(card('18+ PC'), card('12-14 PC, zrównoważona'));
    // Trzy obok siebie się nie mieszczą. Rząd dostaje ta wyższa, a dwie równe stoją razem.
    expect(card('12-17 PC, 4+ kart').top, greaterThan(card('18+ PC').bottom));
    expect(card('12-17 PC, 4+ kart').top, card('12-17 PC, 5+ kart').top);
    expect(card('12-17 PC, 4+ kart').left, card('18+ PC').left);
    expect(card('12-17 PC, 5+ kart').right, card('18+ PC').right);
    expect(find.textContaining('Blok', findRichText: true), findsOneWidget);
    expect(find.text('Stayman'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Zmień system'));
    await _settle(tester);
    expect(find.text(_summary['name'] as String), findsOneWidget);
  });

  testWidgets('social: zaproszenia, znajomi i co można z nimi zrobić', (tester) async {
    await _pumpPage(tester, const HomePage());
    await _loadFriends(tester);
    await tester.tap(find.text('Social'));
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
    expect(find.text('ILE LEW BIORĄ'), findsOneWidget);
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
    expect(find.text('4♥ N · rozdanie 1'), findsOneWidget);
    expect(find.bySemanticsLabel('Następna strona'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Edytuj nazwę, tagi i komentarz'));
    await _settle(tester);
    expect(find.text('Edytuj zapisane rozdanie'), findsOneWidget);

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

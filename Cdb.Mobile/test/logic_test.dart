import 'package:cdb_client/core/api_client.dart';
import 'package:cdb_client/core/models.dart';
import 'package:cdb_client/features/bidding/model.dart';
import 'package:cdb_client/features/bidding/rules.dart';
import 'package:cdb_client/features/bidding/state.dart';
import 'package:cdb_client/features/practice/choices.dart';
import 'package:cdb_client/features/saved_deals/deal_pieces.dart';
import 'package:cdb_client/features/simulation/logic.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Wartości policzone oryginalnym kodem klienta webowego (Node): to samo ziarno ma dawać te same rozdania tu i tam.
void main() {
  group('adres serwera poza wydaniem', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    tearDown(() => debugDefaultTargetPlatformOverride = null);

    for (final (platform, server) in [
      (TargetPlatform.android, 'http://10.0.2.2:5263/app'),
      (TargetPlatform.windows, 'http://localhost:5263/app'),
      (TargetPlatform.iOS, 'http://localhost:5263/app'),
    ]) {
      test('${platform.name}: serwer obok', () async {
        debugDefaultTargetPlatformOverride = platform;
        expect((await ApiClient.create()).server, server);
      });
    }
  });

  group('rozdawanie z ziarnem', () {
    test('FNV-1a jak w przeglądarce', () {
      expect(hashSeed('test'), 2949673445);
      expect(hashSeed('Zażółć 1NT'), 1191080247);
    });

    test('Mulberry32 jak w przeglądarce', () {
      final random = Mulberry32(hashSeed('abc'));
      expect(random.next(), closeTo(0.5166419988963753, 1e-15));
      expect(random.next(), closeTo(0.6596221292857081, 1e-15));
      expect(random.next(), closeTo(0.0018796597141772509, 1e-15));
    });

    test('te same rozdania co w przeglądarce', () {
      const expected = [
        'NS,KD,FH,FS,TS,TC,ND,SC,JS,EH,TD,TH,KS,QD,SD,EC,TC,TH,FD,AH,TH,SS,QS,SS,ED,QC,TS,JC,JH,TD,QH,NH,TS,ES,FC,FC,SH,FD,TC,AD,AS,SC,SH,KC,JD,FH,NC,FS,AC,TD,SD,KH',
        'TS,KH,QS,SD,FH,TD,ED,TC,JS,FH,SC,EH,FS,FC,SD,TC,SC,KS,EC,NH,TH,JC,AD,JH,ND,NS,KC,QH,SH,FS,TS,SS,JD,TD,TH,FC,NC,TH,FD,SS,AH,AS,AC,QC,ES,FD,QD,TC,TS,TD,SH,KD',
        'FH,SS,TD,KD,FD,SD,SC,SH,QH,KS,QD,ED,AD,AH,JH,FD,SD,TS,NS,TD,JC,AS,TS,TH,ND,QC,NC,TC,TH,AC,ES,FC,TH,FH,FC,TD,EH,TC,KH,FS,SC,SH,JS,NH,TS,SS,EC,TC,QS,JD,KC,FS',
      ];
      final deals = generateDeals(3, 'test');
      for (var index = 0; index < 3; index++) {
        final cards = [
          for (final hand in deals[index]['hands'] as List)
            for (final card in (hand as Map)['cards'] as List) '${(card as Map)['value'].toString()[0]}${card['color'].toString()[0]}',
        ];
        expect(cards.join(','), expected[index]);
        expect(deals[index]['dealer'], playerPositions[index]);
      }
    });
  });

  group('filtry symulacji', () {
    test('parseBid', () {
      expect(parseBid('1NT')!.color, 'NoTrump');
      expect(parseBid('1NT')!.value, 1);
      expect(parseBid('x')!.type, 'Double');
      expect(parseBid('3')!.color, 'NoColor');
      expect(parseBid('3')!.value, 3);
      expect(parseBid('foo'), isNull);
    });

    test('po partii z numeru rozdania', () {
      expect([for (var index = 0; index < 5; index++) vulnerabilityOf(index)], ['None', 'NorthSouth', 'EastWest', 'Both', 'None']);
    });
  });

  group('edytor systemu', () {
    BrowserState started() {
      final system = createEmptySystem('Test');
      return BrowserState.initial().loadSystem(system, null).select(const NodePath(0, []));
    }

    test('dodawanie idzie po drabince kolorów, dziecko mówi za drugiego gracza', () {
      var state = started().addBid();
      expect(state.selection, const NodePath(0, [0]));
      state = state.addSibling().addSibling();
      final bids = state.system.roots[0].bids;
      expect(bids.map(formatBid).toList(), ['<bid>', '<bid>', '<bid>']);

      state = state.select(const NodePath(0, [0])).updateNode({'value': 1, 'color': 'Spades'}).addSibling();
      expect(formatBid(state.system.roots[0].bids[1]), '1NT');
      state = state.addSibling();
      expect(formatBid(state.system.roots[0].bids[2]), '2♣');

      state = state.addBid();
      final child = getNode(state.system, state.selection)!;
      expect(child.openerBid, isFalse);
      expect(state.dirty, isTrue);
    });

    test('wtrącenie przenosi odzywkę do folderu i z powrotem', () {
      var state = started().addBid().updateNode({'value': 1, 'color': 'Clubs'}).addBid();
      state = state.updateNode({'value': 1, 'color': 'Hearts'}).addSibling();
      // Druga odzywka dostaje wtrącenie - przechodzi na początek listy (do folderu).
      state = state.updateNode({
        'interjections': [const InterjectionBid(type: 'Submit', color: 'Diamonds', value: 1)],
      });
      expect(state.selection, const NodePath(0, [0, 0]));
      expect(interjectedCount(getNode(state.system, const NodePath(0, [0]))!.nextBids), 1);
      state = state.updateNode({'interjections': const <InterjectionBid>[]});
      expect(state.selection, const NodePath(0, [0, 1]));
    });

    test('kopiuj i wklej nadaje nowe identyfikatory', () {
      var state = started().addBid().updateNode({'value': 1, 'color': 'Clubs'});
      final original = getNode(state.system, state.selection)!.nodeId;
      state = state.copy().select(const NodePath(0, [])).paste();
      final bids = state.system.roots[0].bids;
      expect(bids.length, 2);
      expect(bids[1].nodeId, isNot(original));
    });

    test('usunięcie zostawia zaznaczenie na tym samym poziomie', () {
      var state = started().addBid().addSibling().addSibling();
      state = state.select(const NodePath(0, [2])).deleteBid();
      expect(state.selection, const NodePath(0, [1]));
      state = state.deleteBid().deleteBid();
      expect(state.selection, const NodePath(0, []));
    });

    test('sortowanie jak na serwerze', () {
      var state = started().addBid().updateNode({'value': 2, 'color': 'Clubs'}).addSibling();
      state = state.updateNode({'value': 1, 'color': 'NoTrump'}).addSibling().updateNode({'value': 1, 'color': 'Clubs'});
      state = state.select(const NodePath(0, [])).sort();
      expect(state.system.roots[0].bids.map(formatBid).toList(), ['1♣', '1NT', '2♣']);
    });
  });

  group('reguły', () {
    test('odczyt zakresów z opisu', () {
      final patch = readCondition('12-14 PC, 4+ ka, brak 4 pi, dokładnie 5 kier, 4+ kartowy fit', {});
      expect(patch['pointsRange'], {'lower': 12, 'upper': 14});
      expect(patch['diamondsCardRange'], {'lower': 4, 'upper': null});
      expect(patch['spadesCardRange'], {'lower': null, 'upper': 3});
      expect(patch['heartsCardRange'], {'lower': 5, 'upper': 5});
      expect(patch.containsKey('clubsCardRange'), isFalse);
    });

    test('zakres powtarzający obietnicę jest pomijany', () {
      expect(readCondition('15+ PC', {'pointsRange': const Range(15, null)}), isEmpty);
    });

    test('wtrącenie musi przelicytować wcześniejsze i zmieścić się pod odzywką', () {
      final opening = BidNode(fields: {'type': 'Submit', 'color': 'Clubs', 'value': 1, 'openerBid': true}, interjections: const [], nextBids: const []);
      const call = InterjectedCall('Submit', 'Hearts', 2);
      expect(canInterjectSubmit([opening], call, 1, 'Diamonds'), isTrue);
      expect(canInterjectSubmit([opening], call, 2, 'Spades'), isFalse);
      expect(canInterjectDouble([opening], call), isTrue);
    });

    test('czyszczenie nieosiągalnych', () {
      final child = BidNode(
        fields: {
          'nodeId': 'b',
          'type': 'Submit',
          'color': 'Hearts',
          'value': 2,
          'openerBid': true,
          'pointsRange': {'lower': 18, 'upper': null},
        },
        interjections: const [],
        nextBids: const [],
      );
      final loose = BidNode(
        fields: {
          'nodeId': 'c',
          'type': 'Submit',
          'color': 'Spades',
          'value': 2,
          'openerBid': true,
          'pointsRange': {'lower': 12, 'upper': 20},
        },
        interjections: const [],
        nextBids: const [],
      );
      final reply = BidNode(
        fields: {'nodeId': 'r', 'type': 'Submit', 'color': 'Diamonds', 'value': 1, 'openerBid': false},
        interjections: const [],
        nextBids: [child, loose],
      );
      final opening = BidNode(
        fields: {
          'nodeId': 'a',
          'type': 'Submit',
          'color': 'Clubs',
          'value': 1,
          'openerBid': true,
          'pointsRange': {'lower': 12, 'upper': 14},
        },
        interjections: const [],
        nextBids: [reply],
      );
      final system = EditableSystem(
        systemName: 'X',
        roots: [
          Root(fields: {'name': 'Otwarcia'}, bids: [opening]),
        ],
      );
      final result = removeUnreachable(system, null);
      expect(result.removed, 1);
      expect(result.relaxed, 1);
      expect(summariseCleanup(result), '1 nieosiągalną odzywkę oraz 1 zbędny górny limit');
    });

    test('ścieżka walidacji wraca do adresu w drzewie', () {
      final system = normalizeSystem({
        'systemName': 'X',
        'roots': [
          {
            'name': 'Otwarcia',
            'bids': [
              {
                'type': 'Submit',
                'color': 'Clubs',
                'value': 1,
                'nextBids': [
                  {'type': 'Submit', 'color': 'Hearts', 'value': 1},
                ],
              },
            ],
          },
        ],
      });
      expect(resolveIssuePath(system, 'Otwarcia > 1♣ > 1♥'), const NodePath(0, [0, 0]));
      expect(resolveIssuePath(system, 'Otwarcia > 1♣ > 1♠'), isNull);
    });
  });

  group('konwencje i listy', () {
    test('klucz konwencji ignoruje wielkość liter, spacje i interpunkcję', () {
      expect(conventionKey('Cue-bid'), conventionKey('cue bid'));
      expect(conventionKey('Żółty 1NT!'), 'żółty1nt');
    });

    test('polska liczba mnoga rozdań', () {
      expect([1, 2, 5, 12, 22, 25].map(dealWord).toList(), ['rozdanie', 'rozdania', 'rozdań', 'rozdań', 'rozdania', 'rozdań']);
    });

    test('podpowiedzi tagów do pisanego słowa', () {
      expect(tagSuggestions('wtr', ['wtrącenie', 'blok']), ['wtrącenie']);
      expect(completeTag('blok, wtr', 'wtrącenie'), 'blok, wtrącenie ');
    });
  });

  test('model zachowuje nieznane pola przy zapisie', () {
    final system = normalizeSystem({
      'systemName': 'X',
      'roots': [
        {
          'name': 'Otwarcia',
          'bids': [
            {'nodeId': 'n1', 'type': 'Submit', 'color': 'Clubs', 'value': 1, 'aiSource': 'z', 'realizedGoal': 3, 'interjection': null},
          ],
        },
      ],
    });
    final json = system.toJson();
    final bid = ((json['roots'] as List).first as Map)['bids'][0] as Map;
    expect(bid['aiSource'], 'z');
    expect(bid['realizedGoal'], 3);
    expect(bid.containsKey('interjection'), isFalse);
    expect(bid['interjections'], isEmpty);
    expect(bid['nextBids'], isEmpty);
  });
}

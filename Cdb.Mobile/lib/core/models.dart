/// Modele odpowiadające kontraktom serwera (OpenAPI `Cdb.Server.json`). Każdy trzyma też surowy JSON, bo część z nich wraca
/// na serwer dokładnie w takiej postaci, w jakiej przyszła - zapisane rozdanie jest zapisem tego, co się stało.
library;

typedef Json = Map<String, dynamic>;

/// Serwer wysyła liczby całkowite jako liczby, ale wygenerowane typy dopuszczały też napis - czytamy jedno i drugie.
int? asInt(dynamic value) {
  if (value == null) {
    return null;
  }
  if (value is int) {
    return value;
  }
  if (value is num) {
    return value.toInt();
  }
  return int.tryParse(value.toString()) ?? double.tryParse(value.toString())?.toInt();
}

double? asDouble(dynamic value) {
  if (value == null) {
    return null;
  }
  if (value is num) {
    return value.toDouble();
  }
  return double.tryParse(value.toString());
}

String? asStr(dynamic value) => value?.toString();

List<int> asInts(dynamic value) => value is List ? value.map((item) => asInt(item) ?? 0).toList() : const [];

List<Json> asList(dynamic value) => value is List ? value.whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList() : const [];

List<String> asStrings(dynamic value) => value is List ? value.map((item) => item.toString()).toList() : const [];

const playerPositions = ['North', 'East', 'South', 'West'];
const cardColors = ['Clubs', 'Diamonds', 'Hearts', 'Spades'];
const cardValues = ['Two', 'Three', 'Four', 'Five', 'Six', 'Seven', 'Eight', 'Nine', 'Ten', 'Jack', 'Queen', 'King', 'Ace'];
const bidColors = ['NoColor', 'Clubs', 'Diamonds', 'Hearts', 'Spades', 'NoTrump'];
const bidTypes = ['Pass', 'Submit', 'Double', 'Redouble'];

const positionLabels = {'North': 'N', 'East': 'E', 'South': 'S', 'West': 'W'};

const _cardLabels = {
  'Two': '2',
  'Three': '3',
  'Four': '4',
  'Five': '5',
  'Six': '6',
  'Seven': '7',
  'Eight': '8',
  'Nine': '9',
  'Ten': '10',
  'Jack': 'J',
  'Queen': 'Q',
  'King': 'K',
  'Ace': 'A',
};

const _suitMarks = {'Clubs': '♣', 'Diamonds': '♦', 'Hearts': '♥', 'Spades': '♠'};

String cardValueLabel(String value) => _cardLabels[value] ?? value;

String cardLabel(String value, String color) => '${cardValueLabel(value)}${_suitMarks[color] ?? ''}';

class CurrentUser {
  CurrentUser(this.json);

  final Json json;

  String get id => json['id'] as String;
  String get username => json['username'] as String;
  String? get displayName => asStr(json['displayName']);
  bool get isAdmin => json['isAdmin'] == true;
  String get name => displayName ?? username;
}

class BiddingSystemSummary {
  BiddingSystemSummary(this.json);

  final Json json;

  String get id => json['id'] as String;
  String get name => json['name'] as String;
  int get bidCount => asInt(json['bidCount']) ?? 0;
  int get rootCount => asInt(json['rootCount']) ?? 0;
  String get modifiedUtc => asStr(json['modifiedUtc']) ?? '';
  bool get isSeed => json['isSeed'] == true;
  String? get forkedFromId => asStr(json['forkedFromId']);
  String? get forkedFromName => asStr(json['forkedFromName']);
  bool get seedUpdateAvailable => json['seedUpdateAvailable'] == true;
}

/// Co system gra, w skrócie na kartę: otwarcia, po których się go poznaje, i sekcje z całą resztą.
class SystemDigest {
  SystemDigest(this.json);

  final Json json;

  String get systemId => json['systemId'] as String;
  String get name => asStr(json['name']) ?? '';
  String get summary => asStr(json['summary']) ?? '';
  late final List<DigestCard> openings = asList(json['openings']).map(DigestCard.new).toList();
  late final List<DigestSection> sections = asList(json['sections']).map(DigestSection.new).toList();
}

class DigestSection {
  DigestSection(this.json);

  final Json json;

  String get title => asStr(json['title']) ?? '';
  late final List<DigestCard> cards = asList(json['cards']).map(DigestCard.new).toList();

  /// Konwencje, przy których wystarcza sama nazwa.
  late final List<String> tags = asStrings(json['tags']);
}

/// Odzywki, które znaczą to samo, albo ustalenie nazwane słowami - wtedy bez odzywek.
class DigestCard {
  DigestCard(this.json);

  final Json json;

  late final List<DigestCall> calls = asList(json['calls']).map(DigestCall.new).toList();

  /// To samo ustalenie dla części odzywek.
  DigestCard withCalls(List<DigestCall> calls) => DigestCard({
    ...json,
    'calls': [for (final call in calls) call.json],
  });

  /// Konwencja albo nazwa ustalenia.
  String? get title => asStr(json['title']);

  /// Kilka znaczeń to kilka możliwości: wystarcza jedna z nich.
  late final List<String> meanings = asStrings(json['meanings']);
}

class DigestCall {
  DigestCall(this.json);

  final Json json;

  String get type => asStr(json['type']) ?? 'Submit';
  String get color => asStr(json['color']) ?? 'NoColor';
  int? get value => asInt(json['value']);
}

class SimulationCard {
  SimulationCard(this.value, this.color);

  factory SimulationCard.fromJson(Json json) => SimulationCard(json['value'] as String, json['color'] as String);

  final String value;
  final String color;

  Json toJson() => {'value': value, 'color': color, 'label': cardLabel(value, color)};
}

class SimulationHand {
  SimulationHand(this.json);

  final Json json;

  String get position => json['position'] as String;
  List<SimulationCard> get cards => asList(json['cards']).map(SimulationCard.fromJson).toList();
  int get points => asInt(json['points']) ?? 0;
  int get pointsNt => asInt(json['pointsNt']) ?? 0;
  int get spades => asInt(json['spades']) ?? 0;
  int get hearts => asInt(json['hearts']) ?? 0;
  int get diamonds => asInt(json['diamonds']) ?? 0;
  int get clubs => asInt(json['clubs']) ?? 0;

  /// Sama ręka, w kształcie, w jakim przyjmują ją żądania.
  Json toRequest() => {'position': position, 'cards': json['cards']};
}

class SimulationBid {
  SimulationBid(this.json);

  final Json json;

  int get index => asInt(json['index']) ?? 0;
  String get bidder => json['bidder'] as String;
  String get type => asStr(json['type']) ?? 'Submit';
  String get color => asStr(json['color']) ?? 'NoColor';
  int? get value => asInt(json['value']);
  bool get isFromSystem => json['isFromSystem'] == true;
  String get label => asStr(json['label']) ?? '';
  String? get explanation => asStr(json['explanation']);
  String? get nodeId => asStr(json['nodeId']);
  String? get convention => asStr(json['convention']);
}

class SimulationContract {
  SimulationContract(this.json);

  final Json json;

  bool get passed => json['passed'] == true;
  String? get declarer => asStr(json['declarer']);
  int? get value => asInt(json['value']);
  String get color => asStr(json['color']) ?? 'NoColor';
  bool get isDoubled => json['isDoubled'] == true;
  bool get isRedoubled => json['isRedoubled'] == true;
  String get label => asStr(json['label']) ?? '';
  int? get pairPoints => asInt(json['pairPoints']);
  int? get trumpCount => asInt(json['trumpCount']);
}

class SimulationDealResult {
  SimulationDealResult(this.json);

  final Json json;

  int get index => asInt(json['index']) ?? 0;
  String get dealer => json['dealer'] as String;
  List<SimulationHand> get hands => asList(json['hands']).map(SimulationHand.new).toList();
  List<SimulationBid> get bidding => asList(json['bidding']).map(SimulationBid.new).toList();
  SimulationContract get contract => SimulationContract(Map<String, dynamic>.from(json['contract'] as Map));
  String? get error => asStr(json['error']);

  Json toDealRequest() => {'dealer': dealer, 'hands': hands.map((hand) => hand.toRequest()).toList()};
}

class SimulationResponse {
  SimulationResponse(this.json) : deals = asList(json['deals']).map(SimulationDealResult.new).toList();

  final Json json;
  final List<SimulationDealResult> deals;

  String get systemName => asStr(json['systemName']) ?? '';
  int get dealCount => asInt(json['dealCount']) ?? 0;
}

class PracticeBidLabel {
  PracticeBidLabel(this.json);

  final Json json;

  String get type => asStr(json['type']) ?? 'Submit';
  String get color => asStr(json['color']) ?? 'NoColor';
  int? get value => asInt(json['value']);
  String get label => asStr(json['label']) ?? '';
}

class PracticeLegalBids {
  PracticeLegalBids(this.json);

  final Json json;

  int minimumLevel(String color) => asInt((json['minimumLevel'] as Map?)?[color]) ?? 1;
  bool get canDouble => json['canDouble'] == true;
  bool get canRedouble => json['canRedouble'] == true;
}

class PracticeWarning {
  PracticeWarning(this.json);

  final Json json;

  int get bidIndex => asInt(json['bidIndex']) ?? 0;
  PracticeBidLabel get bid => PracticeBidLabel(Map<String, dynamic>.from(json['bid'] as Map));
  String? get promised => asStr(json['promised']);
  PracticeBidLabel? get suggested => json['suggested'] is Map ? PracticeBidLabel(Map<String, dynamic>.from(json['suggested'] as Map)) : null;
  String? get suggestedMeaning => asStr(json['suggestedMeaning']);
}

class PracticeHint {
  PracticeHint(this.json);

  final Json json;

  PracticeBidLabel? get bid => json['bid'] is Map ? PracticeBidLabel(Map<String, dynamic>.from(json['bid'] as Map)) : null;
  String? get meaning => asStr(json['meaning']);
}

SimulationDealResult? _result(dynamic value) => value is Map ? SimulationDealResult(Map<String, dynamic>.from(value)) : null;

/// Stan stołu ćwiczenia z botami i powtórki - oba niosą to samo, ćwiczenie dokłada numer rozdania i ostrzeżenia.
class PracticeState {
  PracticeState(this.json);

  final Json json;

  String get state => json['state'] as String;
  int get dealIndex => asInt(json['dealIndex']) ?? 0;
  String get dealer => json['dealer'] as String;
  String get vulnerability => asStr(json['vulnerability']) ?? 'None';
  String get player => json['player'] as String;
  SimulationHand get playerHand => SimulationHand(Map<String, dynamic>.from(json['playerHand'] as Map));
  List<SimulationBid> get bidding => asList(json['bidding']).map(SimulationBid.new).toList();
  List<PracticeWarning> get warnings => asList(json['warnings']).map(PracticeWarning.new).toList();
  bool get playerToBid => json['playerToBid'] == true;
  PracticeLegalBids get legal => PracticeLegalBids(Map<String, dynamic>.from(json['legal'] as Map));
  bool get finished => json['finished'] == true;
  SimulationDealResult? get result => _result(json['result']);
  String? get error => asStr(json['error']);
}

class SavedDealSummary {
  SavedDealSummary(this.json);

  final Json json;

  String get id => json['id'] as String;
  String get name => asStr(json['name']) ?? '';
  String get contract => asStr(json['contract']) ?? '';
  int? get level => asInt(json['level']);
  String? get color => asStr(json['color']);
  String? get declarer => asStr(json['declarer']);
  List<String> get tags => (json['tags'] as List?)?.map((tag) => tag.toString()).toList() ?? const [];
  String? get comment => asStr(json['comment']);
  String get dealer => asStr(json['dealer']) ?? 'North';
  String get vulnerability => asStr(json['vulnerability']) ?? 'None';
  DateTime? get savedUtc => DateTime.tryParse(asStr(json['savedUtc']) ?? '')?.toLocal();
}

class SavedDeal {
  SavedDeal(this.json);

  final Json json;

  SavedDealSummary get summary => SavedDealSummary(Map<String, dynamic>.from(json['summary'] as Map));
  SimulationDealResult get deal => SimulationDealResult(Map<String, dynamic>.from(json['deal'] as Map));
}

class SharedDealSummary {
  SharedDealSummary(this.json);

  final Json json;

  String get shareId => json['shareId'] as String;
  SavedDealSummary get deal => SavedDealSummary(Map<String, dynamic>.from(json['deal'] as Map));
  String get sharedBy => asStr(json['sharedBy']) ?? '';
  DateTime? get sharedUtc => DateTime.tryParse(asStr(json['sharedUtc']) ?? '')?.toLocal();
}

class DealPage<T> {
  DealPage(this.deals, this.total, this.page);

  final List<T> deals;
  final int total;
  final int page;
}

class FriendSummary {
  FriendSummary(this.json);

  final Json json;

  String get friendshipId => json['friendshipId'] as String;
  String get userId => json['userId'] as String;
  String get username => asStr(json['username']) ?? '';
  String? get displayName => asStr(json['displayName']);
  String get presence => asStr(json['presence']) ?? 'Offline';
  String get name => displayName ?? username;

  FriendSummary withPresence(String value) => FriendSummary({...json, 'presence': value});
}

class FriendsView {
  FriendsView(this.friends, this.incoming, this.outgoing);

  factory FriendsView.fromJson(Json json) => FriendsView(
    asList(json['friends']).map(FriendSummary.new).toList(),
    asList(json['incoming']).map(FriendSummary.new).toList(),
    asList(json['outgoing']).map(FriendSummary.new).toList(),
  );

  final List<FriendSummary> friends;
  final List<FriendSummary> incoming;
  final List<FriendSummary> outgoing;
}

class DuoSettings {
  DuoSettings(this.json);

  final Json json;

  String get systemId => json['systemId'] as String;
  bool get allowHints => json['allowHints'] == true;
  bool get immediateMeanings => json['immediateMeanings'] == true;
  bool get checkBids => json['checkBids'] == true;
  String? get convention => asStr(json['convention']);
  String? get defenceNodeId => asStr(json['defenceNodeId']);
}

class DuoInvitation {
  DuoInvitation(this.json);

  final Json json;

  String get id => json['id'] as String;
  String get fromName => asStr(json['fromName']) ?? '';
  String get systemName => asStr(json['systemName']) ?? '';
  String? get openingLabel => asStr(json['openingLabel']);
  String? get defenceLabel => asStr(json['defenceLabel']);
  DuoSettings get settings => DuoSettings(Map<String, dynamic>.from(json['settings'] as Map));
}

class DuoSeat {
  DuoSeat(this.json);

  final Json json;

  String get userId => json['userId'] as String;
  String get name => asStr(json['name']) ?? '';
  String get position => json['position'] as String;
  bool get connected => json['connected'] == true;
  bool get isHost => json['isHost'] == true;
}

class DuoTableState {
  DuoTableState(this.json);

  final Json json;

  String get sessionId => json['sessionId'] as String;
  int get dealNumber => asInt(json['dealNumber']) ?? 0;
  String get dealer => json['dealer'] as String;
  String get vulnerability => asStr(json['vulnerability']) ?? 'None';
  SimulationHand get hand => SimulationHand(Map<String, dynamic>.from(json['hand'] as Map));
  List<SimulationBid> get bidding => asList(json['bidding']).map(SimulationBid.new).toList();
  List<PracticeWarning> get warnings => asList(json['warnings']).map(PracticeWarning.new).toList();
  bool get yourTurn => json['yourTurn'] == true;
  PracticeLegalBids get legal => PracticeLegalBids(Map<String, dynamic>.from(json['legal'] as Map));
  bool get finished => json['finished'] == true;
  SimulationDealResult? get result => _result(json['result']);
  String? get error => asStr(json['error']);
  DuoSettings get settings => DuoSettings(Map<String, dynamic>.from(json['settings'] as Map));
  DuoSeat get you => DuoSeat(Map<String, dynamic>.from(json['you'] as Map));
  DuoSeat get partner => DuoSeat(Map<String, dynamic>.from(json['partner'] as Map));
  String get systemName => asStr(json['systemName']) ?? '';
  String? get openingLabel => asStr(json['openingLabel']);
  String? get defenceLabel => asStr(json['defenceLabel']);
}

class DuoEnded {
  DuoEnded(this.json);

  final Json json;

  String get reason => asStr(json['reason']) ?? 'Finished';
  String get message => asStr(json['message']) ?? '';
}

class TrioInvitation {
  TrioInvitation(this.json);

  final Json json;

  String get id => json['id'] as String;
  String get sessionId => json['sessionId'] as String;
  String get fromName => asStr(json['fromName']) ?? '';
  String get toUserId => json['toUserId'] as String;
  String get toName => asStr(json['toName']) ?? '';
  int get rounds => asInt(json['rounds']) ?? 0;
}

/// Jeden z siedzących przy stole we troje. Bot jest zawsze ostatni i nie ma konta; wszędzie indziej gracz jest numerem na tej liście.
class TrioPlayer {
  TrioPlayer(this.json);

  final Json json;

  String get name => asStr(json['name']) ?? '';
  bool get isHost => json['isHost'] == true;
  bool get connected => json['connected'] == true;

  /// Gotowy do gry w poczekalni, a potem: ma już wpisane karty.
  bool get ready => json['ready'] == true;
  String? get systemId => asStr(json['systemId']);
  String? get systemName => asStr(json['systemName']);
  int get points => asInt(json['points']) ?? 0;
}

/// Kto gdzie siedzi podczas rozgrywki. `players` to numery graczy na N, E, S i W.
class TrioPlay {
  TrioPlay(this.json);

  final Json json;

  SimulationContract get contract => SimulationContract(Map<String, dynamic>.from(json['contract'] as Map));
  String get declarer => json['declarer'] as String;
  String get dummy => json['dummy'] as String;
  String get leader => json['leader'] as String;

  /// Karta, którą wistuje bot. Musi ją zagrać ten, kto zajmuje jego miejsce.
  SimulationCard? get lead => json['lead'] is Map ? SimulationCard.fromJson(Map<String, dynamic>.from(json['lead'] as Map)) : null;

  /// Kto zamienia się miejscami z botem; brak, gdy bot już jest dziadkiem.
  int? get moved => asInt(json['moved']);
  String? get movedTo => asStr(json['movedTo']);
  List<int> get players => asInts(json['players']);

  int playerAt(String position) => players[playerPositions.indexOf(position)];
}

/// Wynik rozdania; zapisy są liczone z punktu widzenia NS.
class TrioResult {
  TrioResult(this.json);

  final Json json;

  SimulationDealResult get deal => SimulationDealResult(Map<String, dynamic>.from(json['deal'] as Map));
  int? get tricks => asInt(json['tricks']);
  int? get solvedTricks => asInt(json['solvedTricks']);
  int get score => asInt(json['score']) ?? 0;
  int get solvedScore => asInt(json['solvedScore']) ?? 0;
  int get parScore => asInt(json['parScore']) ?? 0;
  List<String> get parContracts => asStrings(json['parContracts']);

  /// IMP-y każdego z graczy: za kontrakt i za rozgrywkę.
  List<({int auction, int play})> get points => [
    for (final points in asList(json['points'])) (auction: asInt(points['auction']) ?? 0, play: asInt(points['play']) ?? 0),
  ];
}

class TrioRound {
  TrioRound(this.json);

  final Json json;

  int get number => asInt(json['number']) ?? 0;
  SimulationContract get contract => SimulationContract(Map<String, dynamic>.from(json['contract'] as Map));
  List<int> get points => asInts(json['points']);
}

class TrioDeal {
  TrioDeal(this.json);

  final Json json;

  int get number => asInt(json['number']) ?? 0;
  String get dealer => json['dealer'] as String;
  String get vulnerability => asStr(json['vulnerability']) ?? 'None';

  /// Kto licytuje z N, E, S i W.
  List<int> get players => asInts(json['players']);
  SimulationHand? get hand => json['hand'] is Map ? SimulationHand(Map<String, dynamic>.from(json['hand'] as Map)) : null;

  /// Dlaczego trzeba jeszcze raz spojrzeć na karty.
  String? get problem => asStr(json['problem']);
  List<SimulationBid> get bidding => asList(json['bidding']).map(SimulationBid.new).toList();
  String? get waiting => asStr(json['waiting']);
  PracticeLegalBids? get legal => json['legal'] is Map ? PracticeLegalBids(Map<String, dynamic>.from(json['legal'] as Map)) : null;
  String? get error => asStr(json['error']);
  TrioPlay? get play => json['play'] is Map ? TrioPlay(Map<String, dynamic>.from(json['play'] as Map)) : null;
  TrioResult? get result => json['result'] is Map ? TrioResult(Map<String, dynamic>.from(json['result'] as Map)) : null;
}

/// Cały stół do gry we troje, taki, jakim wolno go widzieć temu graczowi.
class TrioState {
  TrioState(this.json);

  final Json json;

  String get sessionId => json['sessionId'] as String;

  /// Rośnie z każdym wysłanym stanem, więc spóźniony po drodze da się odrzucić.
  int get version => asInt(json['version']) ?? 0;

  /// Lobby, Cards, Auction, Play albo Result.
  String get phase => json['phase'] as String;
  int get rounds => asInt(json['rounds']) ?? 0;
  int get you => asInt(json['you']) ?? 0;
  late final List<TrioPlayer> players = asList(json['players']).map(TrioPlayer.new).toList();
  late final List<TrioInvitation> invited = asList(json['invited']).map(TrioInvitation.new).toList();
  late final TrioDeal? deal = json['deal'] is Map ? TrioDeal(Map<String, dynamic>.from(json['deal'] as Map)) : null;
  late final List<TrioRound> history = asList(json['history']).map(TrioRound.new).toList();

  TrioPlayer get me => players[you];
  bool get inLobby => phase == 'Lobby';

  /// Nie ma już czego grać.
  bool get isOver => phase == 'Result' && deal != null && deal!.number >= rounds;
}

class ValidationIssue {
  ValidationIssue(this.json);

  final Json json;

  String get severity => asStr(json['severity']) ?? 'Info';
  String get message => asStr(json['message']) ?? '';
  String get path => asStr(json['path']) ?? '';
  String? get nodeId => asStr(json['nodeId']);
  String? get conventionContext => asStr(json['conventionContext']);
  Json? get repair => json['repair'] is Map ? Map<String, dynamic>.from(json['repair'] as Map) : null;
  String? get conditionRepair => asStr(json['conditionRepair']);
}

class DoubleDummyCell {
  DoubleDummyCell(this.json);

  final Json json;

  String get declarer => json['declarer'] as String;
  String get color => json['color'] as String;
  int? get tricks => asInt(json['tricks']);
  int? get level => asInt(json['level']);
  int? get down => asInt(json['down']);
}

class DoubleDummyResponse {
  DoubleDummyResponse(this.json);

  final Json json;

  List<DoubleDummyCell> get table => asList(json['table']).map(DoubleDummyCell.new).toList();
  int get parScore => asInt(json['parScore']) ?? 0;
  String? get parPair => asStr(json['parPair']);
  Json? _map(String key) => json[key] is Map ? Map<String, dynamic>.from(json[key] as Map) : null;
  Json? get bestNs => _map('bestNs');
  Json? get bestEw => _map('bestEw');
  Json? get diffNs => _map('diffNs');
  Json? get diffEw => _map('diffEw');
  Json? get played => _map('played');
}

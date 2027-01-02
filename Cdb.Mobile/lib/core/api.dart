import 'dart:convert';

import 'api_client.dart';
import 'models.dart';

/// Wszystkie końcówki API, tak jak opisuje je serwer. Jedna klasa zamiast dziesięciu plików, bo każda metoda to jedna linijka.
class Api {
  Api(this.client);

  final ApiClient client;

  // --- konto ---

  /// Null, kiedy nikt nie jest zalogowany - „anonimowy" to odpowiedź, a nie błąd.
  Future<CurrentUser?> currentUser() async {
    try {
      return CurrentUser(Map<String, dynamic>.from(await client.getJson('/auth/me') as Map));
    } on ApiError catch (error) {
      if (error.status == 401) {
        return null;
      }
      rethrow;
    }
  }

  /// Token antyforgery jest związany z kontem, któremu go wydano, więc po zmianie zalogowanego jest bezwartościowy.
  Future<T> _withRenewedToken<T>(Future<T> Function() call) async {
    try {
      return await call();
    } finally {
      client.forgetCsrfToken();
    }
  }

  Future<CurrentUser> login(String username, String password) => _withRenewedToken(
    () async => CurrentUser(Map<String, dynamic>.from(await client.postJson('/auth/login', {'username': username, 'password': password}) as Map)),
  );

  Future<CurrentUser> register(String username, String password, String? displayName) => _withRenewedToken(
    () async => CurrentUser(
      Map<String, dynamic>.from(await client.postJson('/auth/register', {'username': username, 'password': password, 'displayName': displayName}) as Map),
    ),
  );

  Future<void> logout() => _withRenewedToken(() => client.postNoContent('/auth/logout', {}));

  Future<void> changePassword(String currentPassword, String newPassword) =>
      client.postNoContent('/auth/password', {'currentPassword': currentPassword, 'newPassword': newPassword});

  Future<CurrentUser> updateProfile(String? displayName) async =>
      CurrentUser(Map<String, dynamic>.from(await client.putJson('/auth/profile', {'displayName': displayName}) as Map));

  // --- systemy licytacyjne ---

  List<BiddingSystemSummary> _summaries(dynamic json) => asList(json).map(BiddingSystemSummary.new).toList();

  BiddingSystemSummary _summary(dynamic json) => BiddingSystemSummary(Map<String, dynamic>.from(json as Map));

  /// Systemy zalogowanego: seedy dla administratora, własne dla każdego innego.
  Future<List<BiddingSystemSummary>> listSystems() async => _summaries(await client.getJson('/bidding-systems'));

  Future<List<BiddingSystemSummary>> listSeedSystems() async => _summaries(await client.getJson('/bidding-systems/seeds'));

  /// Skrót systemu na kartę ekranu startowego.
  Future<SystemDigest> getDigest(String id) async => SystemDigest(Map<String, dynamic>.from(await client.getJson('/bidding-systems/$id/digest') as Map));

  Future<Json> getSystem(String id) async => Map<String, dynamic>.from(await client.getJson('/bidding-systems/$id') as Map);

  Future<BiddingSystemSummary> createSystem(String name, Json system) async =>
      _summary(await client.postJson('/bidding-systems', {'name': name, 'system': system}));

  Future<BiddingSystemSummary> saveSystem(String id, Json system) async => _summary(await client.putJson('/bidding-systems/$id', system));

  Future<BiddingSystemSummary> renameSystem(String id, String name) async => _summary(await client.putJson('/bidding-systems/$id/name', {'name': name}));

  Future<void> deleteSystem(String id) => client.delete('/bidding-systems/$id');

  Future<BiddingSystemSummary> forkSeed(String id) async => _summary(await client.postJson('/bidding-systems/$id/fork', {}));

  Future<BiddingSystemSummary> refork(String id) async => _summary(await client.postJson('/bidding-systems/$id/refork', {}));

  Future<List<ValidationIssue>> validateSystem(Json system) async =>
      asList(await client.postJson('/bidding-systems/validate', system)).map(ValidationIssue.new).toList();

  // --- analiza, symulacja, ćwiczenie ---

  /// Rozwiązuje rozdanie w widne. 503 znaczy „solver nie jest zainstalowany", nie „rozdanie jest złe".
  Future<DoubleDummyResponse> solveDoubleDummy(Json request) async =>
      DoubleDummyResponse(Map<String, dynamic>.from(await client.postJson('/analysis/dds', request) as Map));

  Future<SimulationResponse> simulate(Json request) async =>
      SimulationResponse(Map<String, dynamic>.from(await client.postJson('/simulation/bidding', request) as Map));

  Future<PracticeState> startPractice(Json request) async => PracticeState(Map<String, dynamic>.from(await client.postJson('/practice/deal', request) as Map));

  Future<PracticeState> practiceBid(Json request) async => PracticeState(Map<String, dynamic>.from(await client.postJson('/practice/bid', request) as Map));

  Future<PracticeHint> practiceHint(String state) async =>
      PracticeHint(Map<String, dynamic>.from(await client.postJson('/practice/hint', {'state': state}) as Map));

  Future<PracticeState> startReplay(Json request) async => PracticeState(Map<String, dynamic>.from(await client.postJson('/replay/start', request) as Map));

  Future<PracticeState> replayBid(Json request) async => PracticeState(Map<String, dynamic>.from(await client.postJson('/replay/bid', request) as Map));

  // --- znajomi i stół we dwoje ---

  Future<FriendsView> listFriends() async => FriendsView.fromJson(Map<String, dynamic>.from(await client.getJson('/friends') as Map));

  Future<FriendsView> inviteFriend(String username) async =>
      FriendsView.fromJson(Map<String, dynamic>.from(await client.postJson('/friends/invite', {'username': username}) as Map));

  Future<FriendsView> acceptFriend(String friendshipId) async =>
      FriendsView.fromJson(Map<String, dynamic>.from(await client.postJson('/friends/$friendshipId/accept', {}) as Map));

  Future<FriendsView> removeFriend(String friendshipId) async =>
      FriendsView.fromJson(Map<String, dynamic>.from(await client.deleteJson('/friends/$friendshipId') as Map));

  Future<List<DuoInvitation>> listTableInvitations() async => asList(await client.getJson('/duo/invitations')).map(DuoInvitation.new).toList();

  /// Stół, przy którym siedzi konto, albo null - wtedy serwer odpowiada 204.
  Future<DuoTableState?> getTable() async {
    final response = await client.getResponse('/duo/table');
    if (response.statusCode == 204 || response.body.isEmpty) {
      return null;
    }
    return DuoTableState(Map<String, dynamic>.from(_decode(response.body) as Map));
  }

  Future<List<TrioInvitation>> listTrioInvitations() async => asList(await client.getJson('/trio/invitations')).map(TrioInvitation.new).toList();

  /// Stół do gry we troje, przy którym siedzi konto, albo null - wtedy serwer odpowiada 204.
  Future<TrioState?> getTrio() async {
    final response = await client.getResponse('/trio/table');
    if (response.statusCode == 204 || response.body.isEmpty) {
      return null;
    }
    return TrioState(Map<String, dynamic>.from(_decode(response.body) as Map));
  }

  // --- zapisane rozdania ---

  Future<SavedDealSummary> saveDeal(Json request) async => SavedDealSummary(Map<String, dynamic>.from(await client.postJson('/deals', request) as Map));

  Future<SavedDeal> getSavedDeal(String id) async => SavedDeal(Map<String, dynamic>.from(await client.getJson('/deals/$id') as Map));

  Future<List<String>> listMyDealTags() async => asList(await client.getJson('/deals/tags')).map((tag) => tag['tag'].toString()).toList();

  String _query({required String contract, required String tags, required bool oldestFirst, required int page, required int pageSize, String? sharedBy}) {
    final parameters = <String, String>{};
    if (contract.trim().isNotEmpty) {
      parameters['contract'] = contract.trim();
    }
    if (tags.trim().isNotEmpty) {
      parameters['tags'] = tags.trim();
    }
    if (oldestFirst) {
      parameters['oldestFirst'] = 'true';
    }
    parameters['page'] = '$page';
    parameters['pageSize'] = '$pageSize';
    if (sharedBy != null && sharedBy.trim().isNotEmpty) {
      parameters['sharedBy'] = sharedBy.trim();
    }
    return Uri(queryParameters: parameters).query;
  }

  Future<DealPage<SavedDealSummary>> listSavedDeals({String contract = '', String tags = '', bool oldestFirst = false, int page = 1, int pageSize = 50}) async {
    final json = Map<String, dynamic>.from(
      await client.getJson('/deals?${_query(contract: contract, tags: tags, oldestFirst: oldestFirst, page: page, pageSize: pageSize)}') as Map,
    );
    return DealPage(asList(json['deals']).map(SavedDealSummary.new).toList(), asInt(json['total']) ?? 0, asInt(json['page']) ?? page);
  }

  Future<DealPage<SharedDealSummary>> listSharedDeals({
    String contract = '',
    String tags = '',
    String sharedBy = '',
    bool oldestFirst = false,
    int page = 1,
    int pageSize = 50,
  }) async {
    final query = _query(contract: contract, tags: tags, oldestFirst: oldestFirst, page: page, pageSize: pageSize, sharedBy: sharedBy);
    final json = Map<String, dynamic>.from(await client.getJson('/deals/shared?$query') as Map);
    return DealPage(asList(json['deals']).map(SharedDealSummary.new).toList(), asInt(json['total']) ?? 0, asInt(json['page']) ?? page);
  }

  Future<SavedDealSummary> updateSavedDeal(String id, Json request) async =>
      SavedDealSummary(Map<String, dynamic>.from(await client.putJson('/deals/$id', request) as Map));

  Future<void> deleteSavedDeal(String id) => client.delete('/deals/$id');

  Future<List<String>> getDealShares(String id) async => ((await client.getJson('/deals/$id/shares')) as List).map((value) => value.toString()).toList();

  Future<void> setDealShares(String id, List<String> userIds) => client.putNoContent('/deals/$id/shares', {'userIds': userIds});

  Future<void> removeSharedDeal(String shareId) => client.delete('/deals/shared/$shareId');
}

dynamic _decode(String body) => jsonDecode(body);

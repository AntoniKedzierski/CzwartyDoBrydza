import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart' show parseHttpDate;
import 'package:shared_preferences/shared_preferences.dart';

/// Adres serwera, kiedy aplikacja nie jest serwowana przez niego samego.
const defaultServer = 'https://www.czwartydobrydza.pl';

class ApiError implements Exception {
  ApiError(this.status, this.message);

  final int status;
  final String message;

  @override
  String toString() => message;
}

/// Opis błędu do pokazania użytkownikowi - jedna funkcja zamiast `describe` w każdym widoku.
String describeError(Object reason) {
  if (reason is ApiError) {
    return reason.message;
  }
  if (reason is http.ClientException || reason is TimeoutException) {
    return 'Brak połączenia z serwerem. Sprawdź internet i spróbuj ponownie.';
  }
  final text = reason.toString();
  return text.startsWith('Exception: ') ? text.substring(11) : text;
}

/// Jedyne miejsce, które rozmawia z API.
///
/// Sesją jest ciasteczko `cdb.auth`, a każde wywołanie zmieniające stan niesie token antyforgery (`X-CSRF-TOKEN`) razem z jego
/// ciasteczkiem. W przeglądarce oba ciasteczka trzyma przeglądarka; w aplikacji natywnej nie ma kto, więc trzyma je ten klient -
/// zapisane na urządzeniu, żeby zamknięcie aplikacji nie wylogowywało.
class ApiClient {
  ApiClient._(this._prefs, this._server, this._http);

  static const _serverKey = 'cdb.server';
  static const _cookiesKey = 'cdb.cookies';

  /// `httpClient` podstawiają testy; aplikacja bierze zwykłego klienta.
  static Future<ApiClient> create({http.Client? httpClient}) async {
    final prefs = await SharedPreferences.getInstance();
    final client = ApiClient._(prefs, prefs.getString(_serverKey) ?? defaultServer, httpClient ?? http.Client());
    client._loadCookies();
    return client;
  }

  final SharedPreferences _prefs;
  final http.Client _http;
  String _server;

  final Map<String, String> _cookies = {};
  String? _csrfToken;
  Future<String>? _csrfRequest;

  /// Woła się po każdej odpowiedzi 401 - sesja wygasła pod spodem i trzeba wrócić do logowania.
  VoidCallback? onUnauthorized;

  /// W przeglądarce aplikacja stoi na tym samym adresie co serwer, więc adresu nie ma czego wybierać.
  bool get serverConfigurable => !kIsWeb;

  String get server => kIsWeb ? Uri.base.origin : _server;

  Future<void> setServer(String value) async {
    var trimmed = value.trim();
    while (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    if (!trimmed.startsWith('http://') && !trimmed.startsWith('https://')) {
      trimmed = 'https://$trimmed';
    }
    if (trimmed == _server) {
      return;
    }

    _server = trimmed;
    await _prefs.setString(_serverKey, trimmed);
    // Ciasteczka jednego serwera nic nie znaczą dla drugiego.
    _cookies.clear();
    await _saveCookies();
    forgetCsrfToken();
  }

  /// Nagłówek `Cookie` dla połączeń, których nie wysyła ten klient (hub SignalR). W przeglądarce pusty - wysyła je ona.
  String? get cookieHeader => kIsWeb || _cookies.isEmpty ? null : _cookies.entries.map((entry) => '${entry.key}=${entry.value}').join('; ');

  Uri uri(String path) => Uri.parse('$server$path');

  void forgetCsrfToken() {
    _csrfToken = null;
  }

  Future<String> _getCsrfToken() {
    final token = _csrfToken;
    if (token != null) {
      return Future.value(token);
    }

    return _csrfRequest ??= () async {
      try {
        final response = await _send('GET', '/auth/csrf', retryStaleToken: false);
        final value = (jsonDecode(response.body) as Map)['token'] as String;
        _csrfToken = value;
        return value;
      } finally {
        _csrfRequest = null;
      }
    }();
  }

  static const _safeMethods = {'GET', 'HEAD', 'OPTIONS', 'TRACE'};

  Future<http.Response> _send(String method, String path, {Object? body, bool retryStaleToken = true}) async {
    final headers = <String, String>{'Accept': 'application/json'};
    if (body != null) {
      headers['Content-Type'] = 'application/json';
    }
    if (!_safeMethods.contains(method)) {
      headers['X-CSRF-TOKEN'] = await _getCsrfToken();
    }
    final cookies = cookieHeader;
    if (cookies != null) {
      headers['Cookie'] = cookies;
    }

    final request = http.Request(method, uri('/api$path'))..headers.addAll(headers);
    if (body != null) {
      request.body = jsonEncode(body);
    }

    final response = await http.Response.fromStream(await _http.send(request).timeout(const Duration(seconds: 120)));
    await _storeCookies(response);

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return response;
    }

    if (response.statusCode == 401) {
      onUnauthorized?.call();
    }

    // Odrzucony token ma własny nagłówek: zostawia go wylogowanie albo zalogowanie gdzie indziej, więc warto raz spróbować
    // z nowym, zanim wywołanie zostanie zgłoszone jako nieudane.
    if (retryStaleToken && response.headers.containsKey('x-antiforgery')) {
      forgetCsrfToken();
      return _send(method, path, body: body, retryStaleToken: false);
    }

    final text = response.body.trim();
    throw ApiError(
      response.statusCode,
      text.isNotEmpty && !text.startsWith('<') ? _unquote(text) : '${response.statusCode} ${response.reasonPhrase ?? ''}'.trim(),
    );
  }

  /// Komunikaty serwera bywają wysłane jako napis JSON (`"..."`) albo jako ProblemDetails.
  static String _unquote(String text) {
    try {
      final decoded = jsonDecode(text);
      if (decoded is String) {
        return decoded;
      }
      if (decoded is Map) {
        return (decoded['detail'] ?? decoded['title'] ?? text).toString();
      }
    } catch (_) {
      // Zwykły tekst.
    }
    return text;
  }

  Future<dynamic> getJson(String path) async => jsonDecode((await _send('GET', path)).body);

  Future<http.Response> getResponse(String path) => _send('GET', path);

  Future<dynamic> postJson(String path, Object body) async => jsonDecode((await _send('POST', path, body: body)).body);

  Future<void> postNoContent(String path, Object body) async => _send('POST', path, body: body);

  Future<dynamic> putJson(String path, Object body) async => jsonDecode((await _send('PUT', path, body: body)).body);

  Future<void> putNoContent(String path, Object body) async => _send('PUT', path, body: body);

  Future<void> delete(String path) async => _send('DELETE', path);

  Future<dynamic> deleteJson(String path) async => jsonDecode((await _send('DELETE', path)).body);

  Future<void> _storeCookies(http.Response response) async {
    if (kIsWeb) {
      return;
    }

    final values = response.headersSplitValues['set-cookie'];
    if (values == null || values.isEmpty) {
      return;
    }

    for (final raw in values) {
      final parts = raw.split(';');
      final pair = parts.first;
      final separator = pair.indexOf('=');
      if (separator <= 0) {
        continue;
      }

      final name = pair.substring(0, separator).trim();
      final value = pair.substring(separator + 1).trim();
      final expired = parts.skip(1).any((attribute) {
        final lower = attribute.trim().toLowerCase();
        if (lower.startsWith('max-age=')) {
          return (int.tryParse(lower.substring(8)) ?? 1) <= 0;
        }
        if (lower.startsWith('expires=')) {
          final date = _parseCookieDate(attribute.trim().substring(8));
          return date != null && date.isBefore(DateTime.now().toUtc());
        }
        return false;
      });

      if (expired || value.isEmpty) {
        _cookies.remove(name);
      } else {
        _cookies[name] = value;
      }
    }

    await _saveCookies();
  }

  static DateTime? _parseCookieDate(String text) {
    try {
      return parseHttpDate(text);
    } catch (_) {
      return null;
    }
  }

  void _loadCookies() {
    final stored = _prefs.getString(_cookiesKey);
    if (stored == null) {
      return;
    }
    try {
      _cookies.addAll(Map<String, String>.from(jsonDecode(stored) as Map));
    } catch (_) {
      // Uszkodzony zapis znaczy tylko tyle, że trzeba się zalogować.
    }
  }

  Future<void> _saveCookies() => _prefs.setString(_cookiesKey, jsonEncode(_cookies));
}

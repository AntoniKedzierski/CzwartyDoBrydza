# Czwarty do brydża — klient Flutter

Aplikacja mobilna (Android, iOS) i webowa, odpowiednik `Cdb.WebClient`. Rozmawia z `Cdb.Server` tym samym API i tym samym
hubem SignalR.

- Uruchomienie: `flutter run` (urządzenie lub emulator), `flutter run -d chrome` (web).
- Testy: `flutter test`, analiza: `flutter analyze`.
- Serwera się nie wybiera (`_findServer` w `lib/core/api_client.dart`). Uruchomiona z edytora aplikacja łączy się z `Cdb.Server`
  działającym na tym samym komputerze (port 5263), wydana (`flutter build`, `--release`) - z
  `https://www.czwartydobrydza.pl/app`, a w przeglądarce - z serwerem, który ją serwuje. Przy `flutter run` na web pośredniczy
  proxy z `web_dev_config.yaml`.
- Telefon na kablu nie widzi komputera pod adresem emulatora: `adb reverse tcp:5263 tcp:5263`, a potem
  `flutter run --dart-define=CDB_SERVER=http://localhost:5263/app`.
- Sesja to ciasteczko `cdb.auth`; w aplikacji natywnej trzyma je `lib/core/api_client.dart` (razem z ciasteczkiem antyforgery),
  w przeglądarce - przeglądarka.

Zasady interfejsu: `.claude/DESIGN.md`, w wersji na palec - trzy rozmiary przycisków 48 / 44 / 40 px (`ButtonSize` w
`lib/ui/theme.dart`), arkusze od dołu zamiast popupów, wszystkie kontrolki w `lib/ui`.

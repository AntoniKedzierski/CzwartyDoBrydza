# Czwarty do brydża — klient Flutter

Aplikacja mobilna (Android, iOS) i webowa, odpowiednik `Cdb.WebClient`. Rozmawia z `Cdb.Server` tym samym API i tym samym
hubem SignalR.

- Uruchomienie: `flutter run` (urządzenie lub emulator), `flutter run -d chrome` (web).
- Testy: `flutter test`, analiza: `flutter analyze`.
- Adres serwera wybiera się na ekranie logowania (domyślnie `https://www.czwartydobrydza.pl`). Zbudowana na web aplikacja
  rozmawia z serwerem, który ją serwuje.
- Sesja to ciasteczko `cdb.auth`; w aplikacji natywnej trzyma je `lib/core/api_client.dart` (razem z ciasteczkiem antyforgery),
  w przeglądarce - przeglądarka.

Zasady interfejsu: `.claude/DESIGN.md`, w wersji na palec - trzy rozmiary przycisków 48 / 44 / 40 px (`ButtonSize` w
`lib/ui/theme.dart`), arkusze od dołu zamiast popupów, wszystkie kontrolki w `lib/ui`.

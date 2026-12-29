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

- Logowanie jest na stałe: użytkownik jest zapamiętany na urządzeniu i brak sieci go nie wylogowuje. W trybie debug aplikacja
  zawsze startuje jako `admin` (konto z `appsettings.Debug.json`).

## Interfejs

Zasady ogólne: `.claude/DESIGN.md`, w wersji na palec - trzy rozmiary przycisków 56 / 44 / 40 px (`ButtonSize` w
`lib/ui/theme.dart`), arkusze od dołu zamiast popupów, wszystkie kontrolki w `lib/ui`. Ponadto:

- **Shell** (`lib/shell/glass_shell.dart`) mają tylko widoki z `HomePage`. Wszystko, co się z nich otwiera, przykrywa go i używa
  `AppScaffold` ze strzałką wstecz.
- **Kolory** to role z `AppColors`, czytane z palety aktywnej w tej chwili (`lib/ui/palette.dart`; wybór pod trybikiem). Nowa paleta to jeden wpis
  w `palettes`. Kolorów nie pisze się w widokach ani nie zamraża przez `const`. Kolor `primary` ma jedna rzecz na widok - ta, od której się zaczyna.
- **Narożniki** to zawsze `squircle` / `squircleBox`, nigdy `BorderRadius` ani `RoundedRectangleBorder` w widoku.
- **Szkło** (`GlassSurface`) rozmywa tło tylko pod rzeczami pływającymi nad treścią; kafle i wiersze biorą `blur: false`.
- **Tło** (`lib/ui/background.dart`) jest spokojne: jedno światło i cienkie linie w jednym rogu. Świeci tylko jedna rzecz na widok (`shine`).
- **Dotyk**: każda klikalna rzecz stoi na `Pressable`. Wibracja jest dla decyzji i zmiany zakładki. Ruch w pętli
  (`LoopingMotion`) staje, kiedy użytkownik wyłączył animacje w systemie.
- Karta systemu pokazuje skrót z `GET /api/bidding-systems/{id}/digest`; wybór systemu trzyma `SystemsController`. „Graj” i „Zaproś” prowadzą do stołu we
  troje (`lib/features/trio`). Kafel bez akcji sam podpisuje się „Wkrótce”.

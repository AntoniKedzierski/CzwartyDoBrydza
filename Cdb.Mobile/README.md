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

Wygląd jest projektowany od nowa. To, co jest teraz, to celowo goły szkielet: prostokąty z ostrymi rogami, czerń, biel i kolory
kart. Minimalizm ożywiają animacje. Wszystkie czasy są w `Motion`
  (`lib/ui/motion.dart`): tekst wjeżdża (`LinesIn`) tylko na karcie systemu i w listach do wyboru, wszędzie indziej jest statyczny. Zasady układu: `.claude/DESIGN.md`, w wersji na palec - przyciski 44 / 40 px (`ButtonSize`),
arkusze od dołu zamiast popupów. Prostą listę do wyboru otwiera `showChoice` (`lib/ui/choice.dart`): popup na środku. Tło pod każdym popupem
  rozpada się na kafelki i ciemnieje - nowa trasa dostaje to przez `with MosaicRoute` (`lib/ui/mosaic.dart`).

- **Wszystko, co wpływa na wygląd, jest w `lib/ui`**: kolory, pismo i odstępy w `theme.dart`, powierzchnia i dotyk w `box.dart`,
  kontrolki w `controls.dart`. Widoki nie piszą kolorów, ramek ani `TextStyle` - biorą `AppText.strong` / `heading` / `title`.
- **`Box`** to jedyna powierzchnia i jedyna klikalna rzecz. Stany bez szarości: zaznaczenie, dotyk i fokus to gruba ramka, główna
  akcja i błąd to negatyw, wyłączony przycisk traci ramkę, a wyłączony wiersz jest przekreślony.
- **Motyw i czcionka** (`lib/ui/settings.dart`) wybiera się pod trybikiem i pamięta je urządzenie. Jasny motyw to ciemny z zamienioną
  czernią i bielą, więc widok nie pyta o czarny ani biały, tylko o `AppColors.paper` i `AppColors.ink`.
- **Czcionki** to pliki zmienne - jeden ma w sobie wszystkie warianty. Grubość idzie z `fontWeight` (Inconsolata 200-900, Kode Mono
  400-700), a szerokość i zaokrąglenie z `fontVariations`: `FontVariation('wdth', 75)`, `FontVariation('ROND', 100)`.
- **Znaki kolorów** to litery własnej czcionki, więc stoją na linii pisma jak tekst. Rysunki są w `assets/suits` (wysokość 100, od
  krawędzi do krawędzi); po zmianie `python tool/suits_font.py` składa z nich `assets/fonts/Suits-*.ttf`. Tekst, w którym może stać
  `♠ ♥ ♦ ♣` albo `1NT` - nazwa, opis, komunikat z serwera - pisze się przez `SuitedText`, a nie `Text`.
- **Shell** (`lib/shell/shell.dart`) mają tylko widoki z `HomePage`. Dolny pasek, przyciski ekranu startowego i puste
  przestrzenie wokół nich to stałe części wysokości ekranu (`ScreenParts` w `theme.dart`), nie piksele. Wszystko, co się z nich otwiera, przykrywa go i używa
  `AppScaffold` ze strzałką wstecz.
- Skrót systemu na ekranie startowym bierze się z `GET /api/bidding-systems/{id}/digest`; wybór systemu trzyma `SystemsController`.
  „Graj” i „Zaproś” prowadzą do stołu we troje (`lib/features/trio`).
- Test `monochrom` pilnuje, żeby na ekranach nie pojawił się inny kolor, zaokrąglenie, cień ani gradient. Nowy wygląd go zmieni.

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

## iPhone przez TestFlight

Buduje GitHub (`.github/workflows/ios.yml`), Mac nie jest potrzebny. Build zaczyna się od wypchnięcia tagu `ios-…` z dowolnej gałęzi:
`git tag ios-1`, `git push origin ios-1`. Gdy workflow jest już na `master`, można go też uruchomić ręcznie w zakładce Actions. Wersja
bierze się z `pubspec.yaml`, a numer buildu z numeru uruchomienia. Aplikacja łączy się z serwerem produkcyjnym.

Jednorazowo:

1. [Identifiers](https://developer.apple.com/account/resources/identifiers/list) → `+` → App IDs → App: Explicit
   `pl.czwartydobrydza.mobile`, bez dodatkowych uprawnień.
2. [App Store Connect](https://appstoreconnect.apple.com/apps) → `+` → New App: iOS, język polski, ten sam Bundle ID, SKU dowolne
   (np. `czwartydobrydza`).
3. App Store Connect → Users and Access → Integrations → App Store Connect API → **Team Keys**: nowy klucz z rolą **Admin**. Słabsza
   rola wysyła buildy, ale nie podpisuje ich certyfikatem trzymanym przez Apple. Plik `.p8` da się pobrać tylko raz.
4. GitHub → Settings → Secrets and variables → Actions → New repository secret:

   | sekret | skąd |
   |---|---|
   | `APPLE_TEAM_ID` | [Membership details](https://developer.apple.com/account#MembershipDetailsCard), 10 znaków |
   | `ASC_ISSUER_ID` | nad listą Team Keys |
   | `ASC_KEY_ID` | kolumna Key ID |
   | `ASC_KEY_P8` | cała treść pliku `.p8`, razem z liniami `BEGIN` i `END` |

5. Po pierwszym buildzie: App Store Connect → aplikacja → TestFlight → grupa Internal Testing (do 100 osób z zespołu, bez recenzji).
   Osoby spoza zespołu dodaje się w External Testing; pierwszy build przechodzi wtedy recenzję Apple, która potrzebuje konta do
   zalogowania. Build wygasa po 90 dniach.

## Interfejs

Wygląd, wymiary, ruch i powody decyzji opisuje [DESIGN.md](DESIGN.md). W skrócie: prostokąty z ostrymi rogami, czerń, biel i kolory kart,
ożywione krótkimi animacjami. Ogólne zasady układu są w `.claude/DESIGN.md`, tu w wersji na palec: przyciski 44 / 40 px (`ButtonSize`),
arkusze od dołu, a prosta lista do wyboru w oknie na środku (`showChoice`).

- **Wszystko, co wpływa na wygląd, jest w `lib/ui`**: kolory, pismo i odstępy w `theme.dart`, powierzchnia i dotyk w `box.dart`,
  kontrolki w `controls.dart`. Widoki nie piszą kolorów, ramek ani `TextStyle` - biorą `AppText.strong` / `heading` / `title`.
- **`Box`** to jedyna powierzchnia i jedyna klikalna rzecz. Stany bez szarości: zaznaczenie i fokus z klawiatury to gruba ramka, dotknięcie niczego nie zmienia, główna
  akcja i błąd to negatyw, wyłączony przycisk traci ramkę, a wyłączony wiersz jest przekreślony.
- **Motyw i czcionka** (`lib/ui/settings.dart`) wybiera się pod trybikiem i pamięta je urządzenie. Jasny motyw to ciemny z zamienioną
  czernią i bielą, więc widok nie pyta o czarny ani biały, tylko o `AppColors.paper` i `AppColors.ink`.
- **Czcionki** to pliki zmienne - jeden ma w sobie wszystkie warianty. Grubość idzie z `fontWeight` (Inconsolata 200-900, Kode Mono
  400-700), a szerokość i zaokrąglenie z `fontVariations`: `FontVariation('wdth', 75)`, `FontVariation('ROND', 100)`.
- **Znaki kolorów** to litery własnej czcionki, więc stoją na linii pisma jak tekst. Rysunki są w `assets/suits` (wysokość 100, od
  krawędzi do krawędzi); po zmianie `python tool/suits_font.py` składa z nich `assets/fonts/Suits-*.ttf`. Tekst, w którym może stać
  `♠ ♥ ♦ ♣` albo `1NT` - nazwa, opis, komunikat z serwera - pisze się przez `SuitedText`, a nie `Text`.
- **Shell** (`lib/shell/shell.dart`) mają tylko widoki z `HomePage`. Dolny pasek i puste przestrzenie ekranu
  startowego to stałe części wysokości ekranu (`ScreenParts` w `theme.dart`), nie piksele. Wszystko, co się z nich otwiera, przykrywa go i używa
  `AppScaffold` ze strzałką wstecz.
- Skrót systemu na ekranie startowym bierze się z `GET /api/bidding-systems/{id}/digest`; wybór systemu trzyma `SystemsController`.
  „Graj” prowadzi do stołu we troje (`lib/features/trio`), a „Podgląd” do ściągi przy stole (`lib/features/preview`): `AuctionNode`
  scala znaczenia tej samej odzywki w drzewo licytacji, `layoutOf` ustawia je w scenie, a `TreeScene` po niej chodzi.
- Test `monochrom` pilnuje, żeby na ekranach nie pojawił się inny kolor, zaokrąglenie, cień ani gradient. Nowy wygląd go zmieni.

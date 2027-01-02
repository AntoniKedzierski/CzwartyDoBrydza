# Design aplikacji mobilnej

Zasady ustalone podczas projektowania ekranu głównego (1 stycznia 2027). Opisują stan kodu z tego dnia i powody decyzji, także tych
odrzuconych. Ogólne reguły układu (nazwy, ikonki, wspólne kontrolki) są w `../.claude/DESIGN.md`; tu jest to, co dotyczy tylko
`Cdb.Mobile`. Wymiary są w px logicznych.

## 1. Charakter

- **Minimalizm: czerń, biel i kolory kart.** Ostre rogi, kąty proste, cienkie ramki (1 px). Bez cieni, gradientów, zaokrągleń i ozdobników.
- **Życie dają animacje**, a nie dekoracje. Są krótkie i mają powód: pokazują, że coś się zmieniło.
- **Pusta przestrzeń jest częścią projektu.** Nie trzeba jej wypełniać.
- **Inwers wyróżnia.** Białe tło z czarnym tekstem mają tylko rzeczy najważniejsze: nazwa systemu na karcie, „Graj”, pozycje listy
  do wyboru.

## 2. Kolory

| | wartość |
|---|---|
| tło (`paper`) | `#060606` |
| tusz (`ink`) | `#FAFAFA` |
| ♣ / ♦ / ♥ / ♠ / NT | `#05C95A` / `#FF9412` / `#FF4646` / `#5185FF` / `#F06EF0` |

Jasny motyw to zamiana tła z tuszem. Widok nigdy nie pyta o „czarny” ani „biały”, tylko o `AppColors.paper` i `AppColors.ink`.

## 3. Pismo

Skala w `AppText` (`lib/ui/theme.dart`):

| rozmiar | do czego |
|---|---|
| 24, pogrubione | nazwa systemu na karcie, tytuły |
| 21, pogrubione | „Graj” i „Podgląd” |
| 18, pogrubione | nagłówki sekcji, pozycje listy do wyboru |
| 16 | wszystko inne; odzywki i przyciski pogrubione |

- Tekst bez stylu bierze rozmiar z `bodyMedium` w motywie. Zmieniając skalę, trzeba zmienić oba miejsca - dziś pilnuje tego `buildTheme`.
- **Długie nazwy** ucina się za literą albo cyfrą, nigdy za spacją, nawiasem czy znakiem. Zaczęty nawias znika w całości:
  „Standard American…”, a nie „Standard American (…”. Robi to `shortenName`, a w wierszu listy kontrolka `ShortName`.

## 4. Ramki i stany

- Ramkę ma to, co jest osobnym obiektem. **Wewnątrz karty nie ma linii ani ramek** - treść rozdzielają odstępy.
- Ikony i nazwa użytkownika w nagłówku nie mają ramek. Ikona bez ramki ma 24 px, w ramce 18.
- **Gruba ramka (3 px) znaczy tylko zaznaczenie** albo fokus z klawiatury.
- **Przyciski się nie wciskają.** Dotknięcie nie zmienia wyglądu - to nie Windows.
- Pole dotyku ma co najmniej 44 px, w arkuszach i oknach 40 px, nawet gdy sama ikona jest mniejsza.

## 5. Ekran główny

Od góry: nagłówek, pusta przestrzeń, karta systemu z dwoma przyciskami na dolnej krawędzi, pusta przestrzeń, zakładki.

### Proporcje (`ScreenParts`)

Położenie i przestrzenie są częściami wysokości ekranu, więc układ wygląda tak samo na każdym telefonie:

| | część wysokości | na Pixelu 7 |
|---|---|---|
| od przycisków do zakładek | 13% | 119 |
| najmniejsza przestrzeń nad kartą | 13% | 119 |
| zakładki | 8,5% | 78 |
| odstęp pod zakładkami i między nimi a widokiem | 3,1% | 28 |

Wyjątek: na telefonach z trzema przyciskami systemu zakładki stają nad nimi.

### Nagłówek

Z lewej użytkownik, z prawej pomoc, historia i ustawienia, same ikony tuż obok siebie.

### „Graj” i „Podgląd”

Stałe wymiary, nie mnożniki: 152 × 62, pismo 21, ikona 25, margines 17, odstęp ikony od napisu 11, odstęp między przyciskami 18.
Równej szerokości, wycentrowane. **Dolna krawędź karty przechodzi przez ich środek**, a przyciski nigdy nie zmieniają miejsca.

### Zakładki

Analiza, Systemy, Gra, Trening, Znajomi. Bez ramek poza bieżącą i bez linii nad paskiem.

## 6. Karta systemu

- **Kształt karty z bidding boxa:** w lewym górnym rogu uchwyt z nazwą (inwers, 56 px wysokości, szerokość od nazwy), dalej niższa
  krawędź pod kątem prostym. Ikona zmiany systemu stoi nad prawym rogiem, poza kartą.
- **Marginesy po 16 px**, taki sam nad opisem systemu i nad przyciskami.
- **Wysokość wynika z treści.** Dół stoi w miejscu, rusza się góra. Karta nigdy nie jest wyższa, niż pozwala przestrzeń 13% nad nią.

### Zwinięta: opis i otwarcia na wysokości jednego

Układ wybiera `OpeningsFlow` (`lib/features/home/openings_flow.dart`), po kolei:

1. **Jedna kolumna**, jeśli wszystko się mieści.
2. **Dwie równe kolumny, czytane wierszami**: 1♣ 1♦, pod nimi 1♥♠ 1NT. Cały wiersz dostaje otwarcie, którego tekst złamałby się
   w kolumnie, albo - przy nieparzystej liczbie - to z największą treścią, zwykle 1♣. Nie zostają puste pola.
3. **Ucinanie**: najpierw opis systemu do jednego wiersza, potem same otwarcia. Po rozwinięciu karty widać całość.

Otwarcia o tym samym znaczeniu (1♣♦♥♠) wolno rozdzielić **tylko na młodsze i starsze**, i tylko gdy poprawia to wypełnienie.

### Rozwinięta

Pociągnięcie w górę rozciąga kartę w obie strony za palcem, a przyciski wyjeżdżają dołem. Pociągnięcie w dół cofa wszystko. Dalsze
sekcje zajmują zawsze całą szerokość.

## 7. Popupy

- **Tło** pod każdym popupem rozpada się na kafelki 2 → 4 → 8 px i ciemnieje o 50%, także w jasnym motywie. Cztery kafelki składają się dokładnie w jeden
  następny, a żaden nie wychodzi za ekran. Nowa trasa dostaje to przez `with MosaicRoute` (`lib/ui/mosaic.dart`).
- **Prosta lista do wyboru** (`showChoice`, `lib/ui/choice.dart`) to okno na środku: czarne, z białą ramką i marginesem 16 px.
  Szerokość do 340 px. Wysokość najwyżej 457 px, czyli połowa Pixela 7, żeby kciuk sięgał do najwyższej pozycji; na niższych
  ekranach to większa część.
- **Pozycje listy** to białe prostokąty z czarnym tekstem, 52 px, co 8 px. Bieżąca ma znaczek. Wybór zamyka popup, a dopiero potem
  zmienia się ekran pod spodem.
- Ustawienia, pomoc i menu to arkusze od dołu na tym samym tle.

## 8. Ruch

Wszystkie czasy są w `Motion` (`lib/ui/motion.dart`). Nowa animacja bierze je stamtąd.

| co | czas |
|---|---|
| zmiana wysokości karty i szerokości uchwytu | 270 ms |
| przesunięcie widoku po stuknięciu w zakładkę | 270 ms |
| spis znaczeń pod przytrzymaną odzywką: przytrzymanie, ruch | 400 ms, 243 ms |
| popup z tłem: otwarcie / zamknięcie | 170 / 220 ms |
| błysk pozycji listy, kolejne co | 256 ms, 90 ms |
| pisanie: litera, całość najwyżej | 15 ms, 600 ms |

- **Tekst jest statyczny.** Pisze się jak na maszynie tylko w dwóch miejscach: na karcie **po zmianie systemu** i w pozycjach listy
  po błysku. Nie przy przełączaniu zakładek, nie przy starcie, nie na innych ekranach.
- **Błysk musi być, ale bezpieczny.** Prostokąt rozbłyska do połowy, ledwie przygasa (50% → 42%) i łagodnie dochodzi do pełni.
  Spadek jasności zostaje poniżej 10%, od których WCAG 2.3.1 liczy błyski. Nie pogłębiać go.
- **Widoki zakładek przesuwają się** w stronę, po której leży zakładka, bez migania pośrednich.
- Kto wyłączy animacje w telefonie, ten widzi tekst, błysk i kartę od razu w stanie końcowym.

## 9. Podgląd systemu

Ściąga przy stole: system jako drzewo w perspektywie (`lib/features/preview`). Niczego nie da się w niej zmienić.

- **Wybrana odzywka** stoi nisko, pod kciukiem, w inwersie, a pod nią opis. Jej poziom to jedna równa linia: karty wyraźnie mniejsze,
  krycie 80%, między nimi linia przerywana. W bok przesuwa się cały pasek, jak obracany walec, tylko bez perspektywy.
- **W głębi jest jeden poziom:** to, co można powiedzieć teraz. Zawsze jak w bidding boxie, nawet gdy odzywek jest mało: kolor to
  kolumna, wysokość to rząd. Żadna nie jest wyróżniona. Dalsze rzędy maleją wolniej, niż wynikałoby z perspektywy, żeby dało się je
  przeczytać i trafić palcem.
- **Dwie najbliższe sąsiadki mają swoje wachlarze,** ale daleko, mało i blado: krycie 40%, karty mniejsze niż połowa zwykłych, linie przerywane.
- **Duży wachlarz jest najwyżej jeden.** Przy zmianie odzywki stary najpierw odjeżdża w tło, a dopiero potem podjeżdża nowy (`layoutBetween`).
  Inwers przeskakuje w połowie ruchu, bez żadnej animacji.
- **Palec:** w dół - głębiej, do odzywki na wprost (ruch w bok w tym samym geście wskazuje inną: w lewo wyższą, tak samo jak na jednym
  poziomie). W górę - wstecz: zwykły ruch cofa o jedną, długi o kolejną co 160 px. W bok - ten sam poziom, a szybki ruch toczy pasek dalej.
- **Stuknięcie** w następną odzywkę od razu do niej przechodzi, a w wybraną i jej poziom pokazuje znaczenie.
- **Przytrzymanie wybranej odzywki** (400 ms) pokazuje, co znaczą wszystkie następne. Zjeżdżają pod lewą krawędź, najniższa na górze, tracą
  ramki, a za dwukropkiem pojawia się znaczenie (`BidLegend`). Reszta ekranu, razem z nagłówkiem i panelami, znika całkowicie. Spis stoi nad
  palcem, a dłuższy przewija się tym samym palcem. Po puszczeniu wszystko wraca tą samą drogą.
- **Systemowe cofanie gestem jest wyłączone**, bo ruch w bok od krawędzi to chodzenie po drzewie. Wychodzi się strzałką, bez ramki; nazwy
  systemu w nagłówku nie ma.
- **Dotychczasowa licytacja** stoi kartami na dole ekranu, nie w nagłówku. Stuknięcie w kartę cofa do niej jednym ruchem.
- **Zmiana otwierającego** („Otwiera partner” / „Otwierasz ty”) cofa na początek, bo to inna licytacja.
- **Panele w rogach** mówią, co partner ma najmniej (lewy) i najwięcej (prawy). Kreska - nic nie wiadomo. Zmieniona liczba raz rozbłyska.

## 10. Sprawdzone i odrzucone

| pomysł | dlaczego nie |
|---|---|
| linia nad dolnym paskiem | zbędna, wystarcza odstęp |
| ramki wokół odzywek i linia pod nazwą systemu | zaśmiecają kartę |
| skos 60° przy uchwycie i dwa białe paski obok | lepsze kąty proste |
| kafelki 40, 20, 15 i 12 px | za duże |
| animowany tekst na każdym ekranie | przeszkadza; ma być tylko tam, gdzie coś znaczy |
| wjazd tekstu od lewej z rosnącym kryciem | zastąpiło go pisanie litera po literze |
| błysk do pełnej bieli z głębokim spadkiem | razi w oczy i może szkodzić |
| gruba ramka przy dotknięciu | wygląda jak wciśnięty przycisk z Windows |
| rozmiar przycisków z mnożnika | mają być konkretne liczby |
| rozdzielanie 1♦♥♠ na pojedyncze kolory | powtarza ten sam tekst |
| w podglądzie: dalsze poziomy wybranej gałęzi w tle | zasłaniają to, czego się szuka |
| w podglądzie: gruba ramka na odzywce, do której prowadzi ruch | wygląda jak wybór, którego nikt nie dokonał |
| w podglądzie: przenikanie dwóch wachlarzy przy zmianie odzywki | bałagan |
| w podglądzie: białe pole stojące w miejscu, pod którym przejeżdżają karty | brzydkie i zbędne |
| lista bez okna, na samym rozmytym tle | popup ma mieć ramkę i margines |

## 11. Jak pracować nad wyglądem

- Małe zmiany po jednej, od razu widoczne: `node tool/reload.mjs` przy działającym `flutter run` (`restart`, gdy zmieniają się pola
  klas albo stałe).
- Sprawdzać na Pixelu 7 i na niższym ekranie (`adb shell wm size 1080x1920`, potem `wm size reset`) oraz na systemach z
  `../research-systemy.md` - mają długie nazwy i nietypowe otwarcia.
- Animacje ocenia się w normalnym tempie. Nagranie zwolnione łatwo wziąć za prawdziwą prędkość.
- Animacji i ozdobników nie rozszerzać na resztę aplikacji bez wyraźnej prośby.

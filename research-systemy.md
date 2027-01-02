# Podsumowania systemów z Wikipedii

Sprawdzian karty systemu na innych systemach niż WJ i Naturalny. Lista pochodzi z [List of bidding systems](https://en.wikipedia.org/wiki/List_of_bidding_systems), a otwarcia z artykułów, do których odsyła (stan z 29 grudnia 2026). Żaden z tych systemów nie został utworzony w aplikacji ani w bazie.

## Wynik

- Z 59 odnośników na liście tylko 19 prowadzi do istniejących artykułów, a 14 z nich opisuje otwarcia. Te 14 systemów jest poniżej.
- Opisy odzywek napisałem ręcznie według reguł karty. Te same warunki przeszły też przez generator, w pamięci, bez serwera. Za pierwszym razem zgadzało się 105 ze 113 kart, po uzupełnieniu wzorców wszystkie. Potem kolory o identycznych warunkach trafiły na wspólne karty, więc kart jest 90 i też zgadzają się wszystkie.
- Każde podsumowanie obejrzałem na karcie w aplikacji (szerokość 411 px), zwinięte i rozwinięte. Mieszczą się wszystkie, najwyższe na zwiniętej karcie są Säffle Spade i Little Major.

### Czego brakowało generatorowi

| Przypadek | Skąd | Teraz |
|---|---|---|
| Kilka dokładnych układów | Precision 2♦ | „układ 4405, 4414, 4315 lub 3415” zamiast powtarzanego „lub” |
| Dowolna ręka trójkolorowa | Roman 2♣ i 2♦ | „dowolna trójkolorowa” zamiast czterech linijek |
| Zrównoważona bez starszej czwórki | Säffle Spade, Carrot Club | „zrówn., bez starszej czwórki” |
| Naturalny 1♣ z silnym wariantem | Kaplan–Sheinwold | podtytuł nie mówi już „trefl wieloznaczny” |
| 1NT do 12 PC | EHAA | „mini 1NT” w podtytule |
| Pas od 8 PC | Säffle Spade | „silny pas” w podtytule |

### Reguły ustalone później

- Kolory jednej wysokości o tych samych warunkach dzielą kartę, a zamiast nazwy koloru stoi „kart”: 1♥♠ „12-21 PC, 5+ kart”, 2♥♠ „16-20 PC, 5+ kart i 4+ w młodszym”.
- „Zrówn.” obejmuje też ręce ze starszą piątką.

### Czego karta nie umie pokazać

- **Canapé** (Blue, Roman, Carrot): to, że drugi kolor będzie dłuższy, nie wynika z warunków otwarcia. Zostaje nazwa konwencji.
- **Siła liczona w lewach** (silne dwójki Acol, bloki Vanderbilta): w warunkach są tylko punkty i długości.
- **Ręka niezrównoważona** (1♥ w Säffle Spade): nie da się jej zapisać zakresami długości.
- **Różnice w odpowiedziach**: Standard American i 2/1 mają te same otwarcia, więc odróżniają je dopiero ręcznie wpisane „Szczegóły”.

## Systemy

Wiersz „Uzupełnione” wymienia to, czego w artykule nie ma, a co dopisałem z ogólnej wiedzy, żeby warunki były kompletne. „ / ” oddziela alternatywy: na karcie każda stoi w osobnej linijce.

### Standard American (SAYC)

Naturalne, starsze od pięciu · [artykuł](https://en.wikipedia.org/wiki/Standard_American)

> Starsze od pięciu kart, silne 1NT

| Odzywka | Konwencja | Opis |
|---|---|---|
| 1♣♦ |  | 12-21 PC, 3+ kart |
| 1♥♠ |  | 12-21 PC, 5+ kart |
| 1NT |  | 15-17 PC, zrówn. |
| 2♣ |  | 22+ PC |
| 2♦♥♠ |  | 5-11 PC, 6 kart |
| 2NT |  | 20-21 PC, zrówn. |
| 3♣♦♥♠ |  | 5-10 PC, 7+ kart |
| 3NT |  | 25-27 PC, zrówn. |

- **Odpowiedzi:** Skok w kolor otwarcia: inwit; 2♦ po 2♣: wyczekujące; 2♠ po 1NT: do koloru młodszego
- **Kontry:** Negatywna do 2♠
- **Konwencje:** Blackwood, Czwarty kolor, Dwukolorowe 2NT, Gerber, Jacoby 2NT, Michaels, Stayman, Transfery Jacoby’ego
- **Uzupełnione:** Długości 1♣/1♦, górna granica 21 PC, siła słabych dwójek i bloków.

### 2/1 Game Forcing

Naturalne, starsze od pięciu · [artykuł](https://en.wikipedia.org/wiki/2/1_game_forcing)

> Starsze od pięciu kart, silne 1NT

Otwarcia: jak w **Standard American (SAYC)**.

- **Odpowiedzi:** 2 w niższy kolor: do dogranej; 1NT po starszym: forsuje na okrążenie; Podniesienie młodszego: odwrócone; Skok w kolor starszy: inwit
- **Konwencje:** Bergen, Czwarty kolor, Jacoby 2NT, New minor forcing, Splinter
- **Uwagi:** Otwarcia są takie same jak w Standard American. Cała różnica siedzi w odpowiedziach, więc bez wypełnionych „Szczegółów” obie karty wyglądałyby identycznie.

### Precision

Silny trefl · [artykuł](https://en.wikipedia.org/wiki/Precision_Club)

> Silny trefl, starsze od pięciu kart

| Odzywka | Konwencja | Opis |
|---|---|---|
| 1♣ |  | 16+ PC |
| 1♦ |  | 11-15 PC, 4+ karo |
| 1♥♠ |  | 11-15 PC, 5+ kart |
| 1NT |  | 13-15 PC, zrówn. |
| 2♣ | Precision | 11-15 PC, 6+ trefli / 11-15 PC, 5 trefli i 4 w starszym |
| 2♦ | Precision | 11-15 PC, układ 4405, 4414, 4315 lub 3415 |
| 2♥♠ |  | 6-10 PC, 6 kart |
| 2NT |  | 22-24 PC, zrówn. |
| 3♣♦♥♠ |  | 0-10 PC, 7+ kart |
| 3NT | Gambling | 7 trefli lub karo |

- **Odpowiedzi:** 1♦ po 1♣: negat 0-7 PC; Nowy kolor po 1♣: 8+ PC i piątka
- **Konwencje:** Pytania alfa, beta i gamma
- **Uzupełnione:** Siła bloków na wysokości trzech.
- **Uwagi:** W nowszych wersjach 1♦ bywa od dwóch kart, a 1NT ma 14-16 PC.

### Acol

Naturalne, starsze od czterech · [artykuł](https://en.wikipedia.org/wiki/Acol)

> Starsze od czterech kart, słabe 1NT

| Odzywka | Konwencja | Opis |
|---|---|---|
| 1♣♦♥♠ |  | 12-19 PC, 4+ kart / 11-19 PC, 5+ kart / 10-19 PC, 6+ kart |
| 1NT |  | 12-14 PC, zrówn. |
| 2♣ |  | 23+ PC |
| 2♦♥♠ |  | 16-22 PC, 6+ kart |
| 2NT |  | 20-22 PC, zrówn. |
| 3♣♦♥♠ |  | 0-10 PC, 7+ kart |
| 3NT | Gambling | 7+ trefli lub karo |
| 4♣♦♥♠ |  | 0-10 PC, 8+ kart |

- **Odpowiedzi:** Podniesienie koloru: ograniczone, 6-9 PC; 2 w nowy kolor: forsuje na okrążenie; Czwarty kolor: forsuje
- **Kontry:** Negatywna (Sputnik), Wywoławcza
- **Konwencje:** Baron, Blackwood, Czwarty kolor, Gerber, Stayman
- **Uzupełnione:** Górna granica otwarć jednym w kolor (19 PC), punkty silnych dwójek i długość przy 3NT.
- **Uwagi:** Silne dwójki artykuł opisuje ośmioma lewami wygrywającymi, a karta zna tylko punkty i długości.

### Polish Club 2005

Sztuczny trefl · [artykuł](https://en.wikipedia.org/wiki/Polish_Club)

> Trefl wieloznaczny, starsze od pięciu kart, silne 1NT, słabe dwukolorówki

| Odzywka | Konwencja | Opis |
|---|---|---|
| 1♣ |  | 12-14 PC, zrówn. / 15-17 PC, 5+ trefli / 18+ PC |
| 1♦ |  | 12-17 PC, 4+ karo |
| 1♥♠ |  | 12-17 PC, 5+ kart |
| 1NT |  | 15-17 PC, zrówn. |
| 2♣ | Precision | 11-14 PC, 6+ trefli / 11-14 PC, 5 trefli i 4 w starszym |
| 2♦ | Multi | 6-11 PC, 6+ kierów lub pików |
| 2♥ |  | 6-11 PC, 5+ kierów i 5+ w innym kolorze |
| 2♠ |  | 6-11 PC, 5+ pików i 5+ w młodszym |
| 2NT |  | 6-11 PC, 5-5 na młodszych |
| 3NT | Gambling | 7+ trefli lub karo |

- **Odpowiedzi:** 1♦ po 1♣: negat 0-8 PC; 2 w nowy kolor: forsuje; 2♦ po 1♣ i kolorze starszym: Odwrotka
- **Kontry:** Negatywna do 4♦, Wsparcia, Wywoławcza
- **Konwencje:** Autosplinter, Blackwood 1430, Bubrotka, Cue-bid, DOPI, Drury, Hoyt, Józefina, Lebensohl, Michaels, Splinter, Stayman, Transfery
- **Wist:** druga ze słabych, czwarta z dobrych
- **Zrzutki:** odwrotne, Lavinthal
- **Uzupełnione:** Długość przy 3NT.
- **Uwagi:** Karta różni się od naszego WJ dokładnie tam, gdzie systemy: 1♦ od czterech kart, 2♣ na treflach, 2♥ także z pikami.

### Blue Club

Silny trefl · [artykuł](https://en.wikipedia.org/wiki/Blue_Club)

> Silny trefl, starsze od czterech kart

| Odzywka | Konwencja | Opis |
|---|---|---|
| 1♣ |  | 17+ PC |
| 1♦♥♠ |  | 12-16 PC, 4+ kart |
| 1NT |  | 13-15 PC, układ 3334 lub 3325 / 16-17 PC, zrówn. |

- **Odpowiedzi:** Odpowiedzi na 1♣: kontrole (as 2, król 1)
- **Konwencje:** Canapé
- **Uwagi:** Artykuł nie podaje otwarć na wysokości dwóch. Canapé (drugi kolor dłuższy) nie wynika z warunków otwarcia.

### Kaplan–Sheinwold

Naturalne, starsze od pięciu · [artykuł](https://en.wikipedia.org/wiki/Kaplan%E2%80%93Sheinwold)

> Starsze od pięciu kart, słabe 1NT

| Odzywka | Konwencja | Opis |
|---|---|---|
| 1♣♦ |  | 15-20 PC, zrówn. / 12-21 PC, 5+ kart |
| 1♥♠ |  | 12-21 PC, 5+ kart |
| 1NT |  | 12-14 PC, zrówn. |
| 2♣ |  | 22+ PC |
| 2♦♥♠ |  | 6-10 PC, 6 kart |

- **Odpowiedzi:** 2 w kolor młodszy: do dogranej; 1NT po starszym: forsuje na okrążenie; Podniesienie młodszego: odwrócone
- **Kontry:** Negatywna, Wywoławcza
- **Konwencje:** Stayman
- **Uzupełnione:** Długości kolorów młodszych, górna granica 21 PC, siła 2♣ i słabych dwójek.

### EHAA

Naturalne, starsze od czterech · [artykuł](https://en.wikipedia.org/wiki/EHAA)

> Starsze od czterech kart, mini 1NT

| Odzywka | Konwencja | Opis |
|---|---|---|
| 1♣♦♥♠ |  | 13-20 PC, 4+ kart |
| 1NT |  | 10-12 PC, zrówn. |
| 2♣♦♥♠ |  | 6-12 PC, 5+ kart |
| 2NT |  | 21-24 PC, zrówn. |
| 3♣♦♥♠ |  | 6+ kart |
| 3NT |  | 25+ PC, zrówn. |

- **Odpowiedzi:** 2 w nowy kolor po dwójce: do gry; 2NT i podniesienie po dwójce: inwit, 14-17 PC
- **Kontry:** Wywoławcza
- **Konwencje:** Dwukolorowe 2NT, Michaels, Puppet Stayman, Stayman
- **Uzupełnione:** Cztery karty w młodszych i górna granica 20 PC (od 21 PC jest 2NT).

### Roman Club

Sztuczny trefl · [artykuł](https://en.wikipedia.org/wiki/Roman_Club)

> Trefl wieloznaczny, silne 1NT

| Odzywka | Konwencja | Opis |
|---|---|---|
| 1♣ |  | 12-16 PC, zrówn. / 17-20 PC, 4 trefle i 5+ w innym kolorze / 21+ PC |
| 1♦♥♠ |  | 12-20 PC, 4+ kart / 15-20 PC, 3+ kart |
| 1NT |  | 17-20 PC, zrówn. |
| 2♣ |  | 12-16 PC, dowolna trójkolorowa |
| 2♦ |  | 17-20 PC, dowolna trójkolorowa |
| 2♥♠ |  | 12-16 PC, 5+ kart i 4+ trefli |
| 2NT |  | 12-16 PC, 5+ karo i 4+ trefli |

- **Odpowiedzi:** Pierwszy szczebel: słaba ręka; 1NT: 12-15 PC, zrówn.
- **Kontry:** Negatywna do 1♠
- **Konwencje:** Canapé, Pytania alfa, beta, gamma i delta, Roman Blackwood, Rzymskie cue-bidy
- **Wist:** Rusinow
- **Zrzutki:** parzyste-nieparzyste
- **Uzupełnione:** Długości kolorów w dwukolorówkach.
- **Uwagi:** Dwukolorówki na wysokości dwóch mają 12-16 PC, czyli pełną siłę otwarcia, dlatego podtytuł nie nazywa ich słabymi.

### Little Major

Sztuczne · [artykuł](https://en.wikipedia.org/wiki/Little_Major)

> *(bez podtytułu, żadna reguła nie pasuje)*

| Odzywka | Konwencja | Opis |
|---|---|---|
| 1♣ |  | 12+ PC, 4+ kierów |
| 1♦ |  | 12+ PC, 4+ pików / 17-19 PC, zrówn. |
| 1♥ |  | 20+ PC, zrówn. / 3-6 PC, zrówn. |
| 1♠ |  | 12-15 PC, 5-4 na młodszych |
| 1NT |  | 14-16 PC, zrówn. |
| 2♣♦ |  | 12-15 PC, 6+ kart |
| 2♥♠ |  | 16-20 PC, 5+ kart i 4+ w młodszym |
| 2NT |  | 5-10 PC, 7+ trefli lub karo / 16+ PC, 5-5 na młodszych |
| 3♣♦ |  | 15-18 PC, 6+ kart |
| 3♥♠ |  | 0-10 PC, 7+ kart |

- **Odpowiedzi:** 1♦ po 1♣: relay; 1♥ po 1♦: relay
- **Uzupełnione:** Minimum 12 PC dla 1♣ i 1♦, szóstka przy 2♣/2♦, liczby przy 2NT.
- **Uwagi:** 1♥ obejmuje też silną dwójkę Acol, a 1♣ i 1♦ także trójkę starszą z długim młodszym od 16 PC; tych wariantów artykuł nie opisuje liczbami.

### Säffle Spade

Słabe otwarcia · [artykuł](https://en.wikipedia.org/wiki/S%C3%A4ffle_Spade)

> Silny pas

| Odzywka | Konwencja | Opis |
|---|---|---|
| Pas |  | 8+ PC, 4+ pików |
| 1♣ |  | 8+ PC, 4+ kierów |
| 1♦ |  | 0-7 PC |
| 1♥ |  | 8+ PC, bez starszej czwórki |
| 1♠ |  | 8-12 PC, zrówn., bez starszej czwórki |
| 1NT |  | 13-18 PC, zrówn., bez starszej czwórki |
| 2♣♦ |  | 4+ kart i 5+ w starszym |
| 2♥ |  | 5+ pików i 4+ kierów |
| 2♠ |  | 7+ kart w dowolnym kolorze |
| 2NT |  | 19-21 PC, zrówn., bez starszej czwórki |

- **Uwagi:** Pas forsuje. 1♥ powinno mówić „niezrównoważona”, ale tego nie da się zapisać zakresami długości.

### Vienna

Sztuczny trefl · [artykuł](https://en.wikipedia.org/wiki/Vienna_System_%28bridge%29)

> Starsze od pięciu kart, silne 1NT

| Odzywka | Konwencja | Opis |
|---|---|---|
| 1♣ |  | 12-17 PC, bez starszej piątki |
| 1♦♥♠ |  | 12-17 PC, 5+ kart |
| 1NT |  | 18+ PC |

- **Odpowiedzi:** 1♦ po 1♣: słaba ręka; 1NT po 1♣: do dogranej; 2♣ po 1NT: słaba ręka
- **Uzupełnione:** Dolna granica 12 PC.
- **Uwagi:** 1NT to dowolna silna ręka, więc „silne 1NT” jest prawdą, ale może się kojarzyć z ręką zrównoważoną.

### Vanderbilt Club (1964)

Silny trefl · [artykuł](https://en.wikipedia.org/wiki/Vanderbilt_Club)

> Silny trefl, starsze od czterech kart, silne 1NT

| Odzywka | Konwencja | Opis |
|---|---|---|
| 1♣ |  | 16+ PC |
| 1♦♥♠ |  | 12-15 PC, 4+ kart |
| 1NT |  | 16-18 PC, zrówn. |
| 2♣ |  | 12-15 PC, 5+ trefli |
| 2♦♥♠ |  | 6-11 PC, 6+ kart |
| 2NT |  | 21-22 PC, zrówn. |
| 3♣♦♥♠ |  | 7+ kart |

- **Odpowiedzi:** 1♦ po 1♣: negat
- **Konwencje:** Blackwood, Gerber, Stayman
- **Uzupełnione:** Długości naturalnych otwarć, granice 12-15 PC i siła słabych dwójek.
- **Uwagi:** 3♥ i 3♠ artykuł opisuje siedmioma lewami, a nie siedmioma kartami.

### Carrot Club

Silny trefl · [artykuł](https://en.wikipedia.org/wiki/Carrot_Club)

> Silny trefl

| Odzywka | Konwencja | Opis |
|---|---|---|
| 1♣ |  | 17+ PC |
| 1♦ |  | 12-16 PC, 4+ karo |
| 1NT |  | 13-14 PC, zrówn., bez starszej czwórki / 15-17 PC, zrówn. |

- **Konwencje:** Canapé, Carrot 4NT
- **Uzupełnione:** Siła 1♣ i 1♦.
- **Uwagi:** Artykuł opisuje tylko te trzy otwarcia.

## Pominięte

Artykuły istnieją, ale nie podają otwarć, z których dałoby się zrobić kartę:

- **Bridge World Standard**: tylko historia, z uwagą o podobieństwie do Standard American i 2/1.
- **Moscito**: silny trefl, starsze przed młodszymi, otwarcia transferowe; bez punktów i długości.
- **Canapé**: zasada licytowania dwukolorówek, a nie cały system.
- **Schenken Club**: artykuł jest biografią Howarda Schenkena.
- **HUM**: definicja kategorii systemów według WBF.

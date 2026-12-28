# Rozpoznawanie kart ze zdjęcia

Model, który na zdjęciu wachlarza widzi, jakie to karty. Ma działać w przeglądarce telefonu, przy wpisywaniu kart w grze we trzech.
Na razie jest tu generator zdjęć do nauki; sieci jeszcze nie ma.

```powershell
py -3.13 -m venv .venv
.venv\Scripts\python -m pip install -r requirements-torch.txt
.venv\Scripts\python -m pip install -r requirements.txt
.venv\Scripts\python check_torch.py gpu
.venv\Scripts\python fetch_decks.py
.venv\Scripts\python fans.py --count 12 --seed 1
```

- `cards.py` - 52 karty w kolejności `Card.Index` z silnika, z kodami, które przyjmuje hub (`As`, `Th`).
- `fetch_decks.py` - pobiera trzy talie do `decks/`. Wszystkie są w domenie publicznej albo na CC0; źródła są w pliku.
- `faces.py` - wygląd kart: wprost z talii albo z rogami narysowanymi od nowa, także z polskimi K, D, W. Czcionki bierze z Windows.
- `fans.py` - składa zdjęcie: wachlarz w ręce albo rzędy na stole, tło, palce, światło, rozmycie, szum. To samo ziarno daje to samo zdjęcie.
- `check_labels.py` - wycina podpisane rogi i układa je w wiersze po jednej karcie, żeby zły podpis rzucał się w oczy.
- `check_torch.py` - sprawdza kartę graficzną (`gpu`), eksport do ONNX (`export`) i tempo treningu (`speed`).

Róg liczy się jako widoczny, gdy widać co najmniej 80% zarówno znaku wartości, jak i koloru. Zasłonięty w części nie jest ani przykładem,
ani brakiem.

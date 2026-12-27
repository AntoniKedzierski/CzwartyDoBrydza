# Double Dummy Solver (DDS)

> Tych plików używa już tylko dawny silnik C# (`Model`, `Cdb.EngineLegacy`), który został w repozytorium jako artefakt. Serwer liczy
> rozdania silnikiem w Ruście, a ten kompiluje DDS ze źródeł w `Cdb.Engine/vendor/dds`.

Analiza rozdań korzysta z [dds-bridge/dds](https://github.com/dds-bridge/dds) — natywnej biblioteki C++ na licencji
Apache 2.0. Nie ma jej na NuGet ani w Releases, więc binaria budujemy sami i trzymamy tutaj:

```
solver-libs/win-x64/dds.dll        <- development na Windowsie
solver-libs/linux-x64/libdds.so    <- serwer na Linuksie
```

`Model/Model.csproj` kopiuje oba pliki do katalogu wyjściowego, jeżeli istnieją. **Nie są wymagane** — bez nich
aplikacja buduje się i działa jak dotąd, a `POST /api/analysis/dds` odpowiada `503` z informacją, że solver jest
niedostępny. Nikt, kto nie tyka analizy rozdań, nie musi niczego budować.

Wersja, przeciw której pisany jest interop: **v3.1.0**. Warstwa `Model/DoubleDummy/Dds` używa nowego API
kontekstów (`dds_c_*`) oraz płaskiej funkcji `DealerParBin`; obie są eksportowane przez `//jni:dds_shared` na Windowsie
i na Linuksie.

## Budowanie

Workflow GitHub Actions (`Build DDS`) i skrypt `build-linux.sh` zostały usunięte razem z konfiguracją dockerową.
Ostatnia wersja obu jest w historii gita (commit `bfa81b6`: `.github/workflows/build-dds.yml`, `native/build-linux.sh`).

W skrócie: w klonie `dds-bridge/dds` na tagu `v3.1.0` uruchamia się `bazelisk build //jni:dds_shared`; wynik jest w
`bazel-bin/jni/` (`dds.dll` albo `libdds.so`). Na Windowsie Bazel wymaga workloadu C++ z Visual Studio (MSVC), nawet przy
hermetycznym clangu. Na Linuksie `libdds.so` trzeba zbudować pod glibc nie nowszy niż na maszynie, na której działa serwer.

## Licencja

DDS jest na Apache License 2.0. Dystrybuując binarium razem z aplikacją, trzymamy obok kopię licencji
(`solver-libs/LICENSE-dds.txt`) i informację o pochodzeniu. Przy podbijaniu wersji DDS zaktualizuj tu numer wersji.

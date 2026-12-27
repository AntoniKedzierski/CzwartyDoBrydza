# DDS inside the crate

DDS is the double dummy solver, a C++ library under the Apache License 2.0. The crate compiles it from source and links it
statically, on every platform. The old C# engine uses a prebuilt `dds.dll` or `libdds.so` of version 3.1.0 through P/Invoke.

## 1. Sources

- The fork is https://github.com/AntoniKedzierski/dds. Its branch `main` is at `cd953c24a68cb8117bff4fcfd1807ad18a197f6c`, which is the
  commit of tag `v3.1.1`, the latest release of https://github.com/dds-bridge/dds as of 27 December 2026.
- It is the git submodule `Cdb.Engine/vendor/dds`, at commit `7bfd6997f9ef679bcb630f6d20402565abc61e44` of the branch `cdb/v3.1.1` of the fork. The branch is the
  release with [dds-ios.patch](dds-ios.patch) as one commit on top, so that later releases can be merged.
- Keep the license of DDS next to every binary that contains it.
- Everything that clones the repository to build the server needs `--recurse-submodules`. The workflow that builds the image checks submodules out.

## 2. Building with `cc`

`build.rs` does this. It was checked on 27 December 2026 with MSVC 14.44 on Windows x64: the sources compile without any generated file, and the tables are
those of the C# solver. `Dockerfile` compiles it with GCC on Debian 12. Android and iOS have not been tried yet.

- Compile every `library/src/**/*.cpp` except `library/src/dds.cpp`. That is 38 files.
- The only include directory is `library/src`.
- The language is C++20, with optimisation on also in debug builds of the crate. An unoptimised solver is many times slower.
- MSVC needs `/EHsc`. Do not turn warnings into errors, since the upstream flags are tuned for other compilers.
- Leave the threading macros undefined.
- `cc` links the C++ runtime. On Android it is `c++_static` with `c++abi`, so that the application has no extra library to ship.

**Why `dds.cpp` is left out.** It only holds code that runs when a shared library is loaded: `DllMain` on Windows and constructor functions
on Apple. Inside a static library `DllMain` would clash with the host's or never run, and a constructor in an object nobody refers to is
dropped by the linker. That code sets up memory for the older interface. The solver contexts used here do not need it: the
lookup tables initialise themselves, and the library solves correctly without it.

For the same reason stay with the functions of section 3. The older ones, such as `SolveBoard` or `CalcDDtable`, have not been checked
without that set-up.

## 3. Functions to bind

Write the declarations by hand. `bindgen` would bring in libclang for eight functions.

| Function | Use |
|---|---|
| `dds_c_create_solvercontext(tt_kind, def_mb, max_mb) -> ctx` | `tt_kind` 0 small, 1 large; null means failure |
| `dds_c_destroy_solvercontext(ctx)` | |
| `dds_c_calc_dd_table(ctx, *deal, *results) -> int` | all 20 results of a deal |
| `DealerParBin(*results, *par, dealer, vulnerable) -> int` | par; needs no context |
| `GetDDSInfo(*info)` | version and platform |
| `ErrorMessage(code, char[80])` | text of an error |

- The calling convention is the plain C one on every 64-bit target.
- Success is 1. Errors are negative.
- A context is used by one thread at a time.
- C# keeps `DealerParBin` under a lock, because upstream does not promise that it is safe to call from two threads. Do the same.

Layouts, all 32-bit integers unless noted:

```
deal:    unsigned cards[4][4]          hand, then suit
results: int res[5][4]                 denomination, then hand
par:     int score, int number, contract[10]
         contract = under_tricks, over_tricks, level, denom, seats
info:    int major, minor, patch, char version[10], int system, numBits, compiler, constructor,
         numCores, threading, noOfThreads, char threadSizes[128], char systemString[1024]   (1204 bytes)
```

DDS numbers things in its own way:

| | DDS |
|---|---|
| hands | north 0, east 1, south 2, west 3, the same as ours |
| suits in `cards` | spades 0, hearts 1, diamonds 2, clubs 3 |
| a holding | bit 2 for the two up to bit 14 for the ace |
| denominations in `results` | spades 0, hearts 1, diamonds 2, clubs 3, no trump 4 |
| denominations in `par` | no trump 0, spades 1, hearts 2, diamonds 3, clubs 4 |
| `seats` in `par` | a single hand 0 to 3, north-south 4, east-west 5 |
| `vulnerable` | none 0, both 1, north-south 2, east-west 3 |

`DdsMapping.cs` has the same conversions, tested by use.

## 4. The pool

The contract describes the behaviour (section 8). A worker takes an idle context for every deal, or creates one when there is
none, and gives it back. There are never more contexts than workers, so memory is bounded by the number of workers times `maximumTranspositionTableMb`. On a phone use one worker and small tables. The host takes
these values from its options and does not decide for itself.

## 5. The iOS patch

`System::get_hardware` asks for the memory size on Apple systems by starting the program `sysctl` with `popen`. iOS does not let an application
start programs, so `popen` fails there and the next line reads from a null file. The patch asks the system directly with `sysctlbyname`.

With `dds.cpp` left out, nothing in the crate reaches this function. The patch makes sure that it cannot crash if a later version of DDS
does. It applies cleanly to `v3.1.1`. It has not been compiled for iOS, which needs a Mac with Xcode.

## 6. Tests

- A deal whose answer is plain to see, in `dds::solver`.
- Four deals solved side by side and analysed for all vulnerabilities, compared with what the C# engine said about them (`tests/snapshots/Analysis.txt`).
- Random deals against the C# solver, through the live comparison. C# has DDS 3.1.0 and Rust 3.1.1. A trick table is a fact about the deal,
  so any difference is a bug.
- Par for all four vulnerabilities, compared field by field, in the C# `DealAnalysisTests`.

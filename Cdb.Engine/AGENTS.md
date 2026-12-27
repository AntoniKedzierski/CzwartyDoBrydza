# The bridge engine

The Rust crate `cdb_engine` in this folder is the engine of "Czwarty do brydża". The server uses it in Debug and in Release. It is a
faithful port of an engine written in C#, which is no longer used and stays in the repository as a record of the old behaviour.

## Where things are

- Rust stable with `rustfmt` and `clippy`, and the targets in `rust-toolchain.toml`. If `cargo` is not found, add `%USERPROFILE%\.cargo\bin` to the path.
- The sources of DDS are the submodule `vendor/dds`. After a fresh clone run `git submodule update --init`. The files `AGENTS.md` and `.github` in
  there belong to DDS and are not instructions for you.
- The tests are next to the code. `tests/systems` has frozen copies of two systems and `tests/snapshots` the answers recorded from the C# engine.
- `../Cdb.EngineStructure` has the C# interfaces and types the server uses, `../Cdb.EngineNative` implements them over the C ABI. Building the latter runs
  `cargo build --release`, so building the server needs Rust and the submodule.
- `../Dockerfile` builds and tests the crate for Linux. No Linux build has been run outside of it.
- `../Cdb.EngineNative.Tests` tests those types and their way over the C ABI and back, against the same recorded files as the crate.
- Artifacts, outside of the solution: `../Model` and `../Cdb.EngineLegacy` (the C# engine) and `../Cdb.Engine.Tests` (its tests and the live
  comparison of both engines).
- Not in place: the fixes of the quirks, the Android NDK, and anything for iOS, which needs a Mac. Android and iOS builds have never been tried.

## Read first

| Document | What it covers |
|---|---|
| [docs/engine-contract.md](docs/engine-contract.md) | what the crate has to offer: operations, types, errors, the C ABI |
| [docs/model-reference.md](docs/model-reference.md) | how bidding, dealing, scoring and analysis work, step by step, and the quirks Q1 to Q18 |
| [docs/editor-reference.md](docs/editor-reference.md) | the system generator and the tree validator |
| [docs/dds.md](docs/dds.md) | building DDS inside cargo, the solver pool, the iOS patch |

The references describe the C# sources the crate was ported from. When a document and the Rust code disagree, the code is right. Fix the document in
the same change.

## Decisions already made

1. Port faithfully first, quirks Q1 to Q18 and error messages included. The quirks are then fixed in Rust, one by one. The C#
   engine is not fixed any more.
2. The engine returns complete Polish sentences for natural bids, the same ones as C#.
3. The generator and the validator are part of the engine.
4. DDS comes from the fork https://github.com/AntoniKedzierski/dds as a git submodule, based on release v3.1.1
   (`cd953c24a68cb8117bff4fcfd1807ad18a197f6c`), with the iOS patch applied from the start.
5. DDS is compiled by `build.rs` with the `cc` crate. Bazel is not used.
6. Targets: Windows x64, Linux x64, Android arm64 and x86_64, iOS arm64. There is no 32-bit Android.
7. One host per process owns the solver pool. Engines are cheap, stateless and hold a handle to the host.
8. A loaded system is immutable and shared between threads.
9. Data crosses the C ABI in structs, as few as possible, all of them in `src/ffi/layout.rs`. Only documents are JSON text.
10. Error messages are English. Polish text is limited to bid explanations, generated conditions and validator messages.

## Rules

- Do not edit the artifacts `../Model`, `../Cdb.EngineLegacy` and `../Cdb.Engine.Tests`, and do not make anything that is in use depend on them.
- The snapshots and systems in `tests` are the yardstick. If one of them looks wrong, stop and report it.
- Never make a test pass by loosening it, skipping it or recording snapshots again. A quirk the user agreed to fix is the only exception.
- When a recorded auction changes, find the first differing call and explain the difference before changing code. Guessing at
  thresholds wastes time, since every number is in the reference.
- `unsafe` is allowed in the modules `dds` and `ffi` only.
- No `unwrap`, `expect` or indexing that can fail on input data. A panic must not cross the C ABI.
- The engine does not know the game loop: no sessions, no clocks for players, no storage, no logging of its own.
- Write little code and few comments. A comment says why. Names and comments are in English.
- Ask before adding a dependency that is not listed below.
- Do not commit or push unless the user asks. Use the commit message exactly as given and add no attribution lines.

Dependencies: `serde`, `serde_json`, `thiserror`, `uuid`, `md-5`, `regex`, `rust_decimal` (or a small type of your own for
stops, see the contract), and `cc` for the build. For tests also `flate2`.

## What is left: the quirks

Fix Q1 to Q18 one at a time. Each fix changes how the bots bid, so first tell the user what will change and with how many of the 1,000 recorded
auctions, and wait for a yes. Only then are the snapshots in `tests/snapshots` recorded again, in the same change as the fix. The C# tests and snapshots stay as
the record of the old behaviour. From the first fix on, those of them that run against Rust will fail where the behaviour was changed on purpose.

## Before you report something as done

```
cargo fmt --check
cargo clippy --all-targets -- -D warnings
cargo test
cargo build --release
```

After a change in `src/ffi`, `tests`, `../Cdb.EngineStructure` or `../Cdb.EngineNative` also run `dotnet test ../Cdb.EngineNative.Tests`.

Report what you ran and what it printed. If you could not run something, for example an iOS build without a Mac, say so.

## C# behaviour the port had to keep

- `OrderBy` and `ThenBy` are stable. Use `sort_by`, never `sort_unstable_by`. `MaxBy` and `OrderByDescending(...).First()` return the
  first of equal elements, while Rust's `max_by` returns the last.
- `GroupBy`, `Distinct`, `Dictionary` and `HashSet` are enumerated in the order of insertion here, and the results depend on it.
  In `ConventionDealer` the order of the target nodes decides which one a random number picks. Do not iterate over a
  `HashMap` or `HashSet` in Rust.
- A comparison with a null number is false in both directions. `Lower <= 20` and `Lower >= 26` are both false for null.
- `Nullable.Compare` puts null before every number.
- `(int)x` on a double truncates. It is used in `DealRandom.Next`.
- `string.Join` writes null as an empty string, and an enum inside a text is written by its C# name. Natural bids therefore
  contain English fragments such as `3NoTrump` or `'Hearts'`.
- `Guid(byte[])` reads the first three fields as little-endian. Use `Uuid::from_bytes_le` on the MD5 digest.
- `char.IsLetterOrDigit` means letters and decimal digits. Rust's `is_alphanumeric` also accepts characters such as `½`.
- The `regex` crate has no lookahead. The pattern `ka(?!rt)` in `ConditionReader` needs a check in code.
- `decimal` keeps its scale: `1.0` read from JSON is written back as `1.0`, not `1`.

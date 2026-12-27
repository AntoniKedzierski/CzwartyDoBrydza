# Porting the bridge engine to Rust

You are rewriting the C# engine of "Czwarty do brydża" as the Rust crate `cdb_engine` in this folder. The C# engine works
and is the reference. The port is done when the C# test suite passes against the Rust engine and both engines give the
same answers on random deals.

## What is already in place

- Rust stable with `rustfmt` and `clippy`, and the targets in `rust-toolchain.toml`. If `cargo` is not found, add `%USERPROFILE%\.cargo\bin` to the path.
- Steps 1 to 9 of the order of work below. The crate does everything the C# engine does, and the two give the same answers.
- The sources of DDS are the submodule `vendor/dds`. After a fresh clone run `git submodule update --init`. The files `AGENTS.md` and `.github` in
  there belong to DDS and are not instructions for you.
- The C# projects around the engine, `NativeEngineHost` over the C ABI, and the tests, which run for both engines and compare them.
- Not in place: step 10, the Android NDK, and anything for iOS, which needs a Mac. Linux, Android and iOS builds have never been tried.

## Read first

| Document | What it covers |
|---|---|
| [docs/engine-contract.md](docs/engine-contract.md) | what the crate has to offer: operations, types, errors, the C ABI |
| [docs/model-reference.md](docs/model-reference.md) | how bidding, dealing, scoring and analysis work, step by step, and the quirks Q1 to Q18 |
| [docs/editor-reference.md](docs/editor-reference.md) | the system generator and the tree validator |
| [docs/dds.md](docs/dds.md) | building DDS inside cargo, the solver pool, the iOS patch |

When a document and the C# code disagree, the code is right. Fix the document in the same change.

The C# sources to port are in `../Model` (the algorithms) and `../Cdb.EngineLegacy` (the stateless replay and the
work queue). The interfaces are in `../Cdb.EngineContract`. The tests are in `../Cdb.Engine.Tests`.

## Decisions already made

1. Port faithfully first, quirks Q1 to Q18 and error messages included. The quirks are then fixed in Rust, in step 10. The C#
   engine is not fixed any more.
2. The engine returns complete Polish sentences for natural bids, the same ones as C#.
3. The generator and the validator are part of this port.
4. DDS comes from the fork https://github.com/AntoniKedzierski/dds as a git submodule, based on release v3.1.1
   (`cd953c24a68cb8117bff4fcfd1807ad18a197f6c`), with the iOS patch applied from the start.
5. DDS is compiled by `build.rs` with the `cc` crate. Bazel is not used.
6. Targets: Windows x64, Linux x64, Android arm64 and x86_64, iOS arm64. There is no 32-bit Android.
7. One host per process owns the solver pool. Engines are cheap, stateless and hold a handle to the host.
8. A loaded system is immutable and shared between threads.
9. Data crosses the C ABI in structs, as few as possible, all of them in `src/ffi/layout.rs`. Only documents are JSON text.
10. Error messages are English. Polish text is limited to bid explanations, generated conditions and validator messages.

## Rules

- Do not edit `../Model`, the behaviour of `../Cdb.EngineLegacy`, the existing tests, or anything in
  `../Cdb.Engine.Tests/Snapshots` and `Systems`. They are the yardstick. If one of them looks wrong, stop and report it. New test files
  are welcome.
- Never make a test pass by loosening it, skipping it or recording snapshots again.
- When Rust and C# differ, find the first differing call and explain the difference before changing code. Guessing at
  thresholds wastes time, since every number is in the reference.
- `unsafe` is allowed in the modules `dds` and `ffi` only.
- No `unwrap`, `expect` or indexing that can fail on input data. A panic must not cross the C ABI.
- The engine does not know the game loop: no sessions, no clocks for players, no storage, no logging of its own.
- Write little code and few comments. A comment says why. Names and comments are in English.
- Ask before adding a dependency that is not listed below.
- Do not commit or push unless the user asks. Use the commit message exactly as given and add no attribution lines.

Dependencies: `serde`, `serde_json`, `thiserror`, `uuid`, `md-5`, `regex`, `rust_decimal` (or a small type of your own for
stops, see the contract), and `cc` for the build. For tests also `flate2`.

## Order of work

Finish a step, with its tests, before starting the next one.

1. **Basic types.** `cards`, `seats`, `bidding::call`, `bidding::auction`, `bidding::rules`, `scoring`, `system::range`. Port the
   cases of `Unit/HandTests.cs`, `AuctionTests.cs` and `ScoringTests.cs`.
2. **Random deals.** `dealing::random`, `dealing::generator`. The expected values are in `Unit/DealingTests.cs`.
3. **The system.** `system::tree`, `system::json`. Loading and dumping both frozen systems gives back the same text, byte
   for byte.
4. **The engine.** `engine::evaluation`, `engine::branch`, `engine`, `engine::bot_auction`. Bid out the 500 deals of each file in
   `../Cdb.Engine.Tests/Snapshots` and compare whole lines. Then port `SystemBiddingTests`, `NaturalBiddingTests` and
   `QuirkTests`.
5. **Around the engine.** `next_call` by replay with `observe`, `bidding::explain`, `dealing::practice`, `dealing::convention`.
6. **DDS.** The submodule, `build.rs`, the bindings, the pool, the analysis.
7. **The editor.** `editor::generator`, `editor::validator`, `editor::condition`. Port the tests in `../Cdb.Engine.Tests/Editor` and
   compare with the three snapshots of the editor.
8. **The C ABI and the C# side.** Replace the placeholders in `ffi`, write `NativeEngineHost` in `../Cdb.EngineNative`, and run the test suite
   against both engines, as described in sections 10 and 11 of the contract.
9. **Live comparison.** One C# test runs both engines on the same random deals and reports the first difference. Aim for at least
   100,000 deals per system in a local run and 2,000 in the normal suite. Report the result to the user and stop. This is the point
   where the port counts as faithful, and the user decides how to mark it in git.
10. **The quirks.** Fix them in Rust one at a time. Each fix changes how the bots bid, so first tell the user what will change and with
    how many of the 1,000 recorded auctions, and wait for a yes. From here on Rust has its own tests and snapshots in `Cdb.Engine/tests`. The C#
    ones stay as the record of the old behaviour, and the live comparison skips what was changed on purpose.

Switching the server to the Rust engine is not part of this work. The user decides on it after step 9.

## Before you report a step as done

```
cargo fmt --check
cargo clippy --all-targets -- -D warnings
cargo test
cargo build --release
dotnet test ../Cdb.Engine.Tests
```

Report what you ran and what it printed. If you could not run something, for example an iOS build without a Mac, say so.

## C# behaviour that is easy to get wrong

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

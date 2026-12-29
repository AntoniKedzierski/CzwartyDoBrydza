# Engine contract

The crate offers what the interfaces in `Cdb.EngineStructure` offer (C# namespace `Cdb.Engine`). Apart from the lines in `Program.cs` that
create the engine, the server knows only those interfaces. This document gives the operations and their exact
rules, then the C ABI that carries them. How the algorithms work is in [model-reference.md](model-reference.md).

## 1. The three objects

| Object | C# interface | Lifetime | Holds |
|---|---|---|---|
| host | `IEngineHost` | one per process | the solver pool and its queue |
| system | `IBiddingSystem` | as long as anyone uses it | one linked, immutable system tree |
| engine | `IBiddingEngine` | any, thousands may exist | references to a host and a system, nothing else |

`ISystemEditor` offers the two operations of the editor, which need none of the three.

All three may be used from many threads at once. No operation remembers anything for the next one. Two calls with the same
input give the same output, except random deals without a seed.

The public Rust API is typed (`Host`, `System`, `Engine`, plain structs and enums). The module `ffi` translates it to the C ABI
and contains no logic. The mobile application will use the typed API through flutter_rust_bridge.

## 2. Types

Enum numbers are fixed, because C# and Rust share them.

| Type | Values |
|---|---|
| `CardColor` | Clubs 0, Diamonds 1, Hearts 2, Spades 3 |
| `CardValue` | Two 0 to Ace 12 |
| `PlayerPosition` | North 0, East 1, South 2, West 3 |
| `BidType` | Pass 0, Submit 1, Double 2, Redouble 3 |
| `BidColor` | NoColor 0, Clubs 1, Diamonds 2, Hearts 3, Spades 4, NoTrump 5 |
| `Pair` | NorthSouth 0, EastWest 1 |
| `Vulnerability` | None 0, NorthSouth 1, EastWest 2, Both 3 |
| `PracticeRole` | Opener 0, Responder 1 |
| `BiddingMiss` | None 0, CouldHaveBid 1, Overbid 2, CouldHaveDoubled 3, ShouldNotHaveDoubled 4 |

- **Card.** Index `color * 13 + value`, so 0 is the two of clubs and 51 the ace of spades.
- **Hand.** Exactly 13 different cards, stored as a 64-bit number with one bit per card index. Cards are listed from
  spades to clubs, the ace first.
- **Deal.** A dealer and four hands that together make the whole deck.
- **Call.** A type, and for a `Submit` a color other than NoColor and a level from 1 to 7. Anything else is refused.
- **Auction.** A dealer and a list of calls. The seat of call `i` is `(dealer + i) % 4`. The type does not check legality,
  the operations do.
- **Contract.** Declarer, level, color, doubled, redoubled.

Labels of cards and calls, as shown to players: `A♠`, `10♢`, `K♡`, `2♣`, `Pass`, `X`, `XX`, `1♢`, `3NT`. Diamonds and hearts are
the outlined symbols.

## 3. Errors

Every failure is one error with a code and an English message.

| Code | Name | When |
|---|---|---|
| 1 | InvalidCard | a value or color out of range |
| 2 | InvalidHand | not 13 different cards, or an empty hand |
| 3 | InvalidDeal | the hands do not make a deck, or there is no such dealer |
| 4 | InvalidCall | an impossible call |
| 5 | InvalidAuction | an illegal call in the sequence, a call after the end, a question about a finished or empty auction |
| 6 | SolverUnavailable | the solver is switched off or could not be created |
| 7 | SolverFailed | DDS returned an error |
| 8 | InvalidSystem | bad JSON, a null in place of a list, a missing root "Otwarcia" or "Obrona" |
| 9 | BiddingFailed | the system led the engine nowhere |
| 10 | InvalidRequest | a practice request the system cannot meet |

Messages of `BiddingFailed` reach the players and are compared by the tests, so they must match C# exactly:

| Message | Source |
|---|---|
| `The engine selected an illegal bid.` | `BidEngine` |
| `Invalid auction.` | `BidEngine` |
| `The auction did not finish within the allowed number of bids.` | 60 or more calls |
| `Multiple tree branches possible: ` + one `<call>: <condition>` per branch, joined with `\n\r` | `SystemBranchHelper` |
| `Some branches are system, some are natural: ` + calls joined with `·`, natural ones in parentheses | `SystemBranchHelper` |
| `Invalid path length.` | `SystemBranchHelper` |
| ``Paths: <list> and <list> are different at <n> position.``, where a list is ``System.Collections.Generic.List`1[Model.Bidding.Bids.InterruptedBid]`` | `SystemBranchHelper` |
| `Invalid color` | a color conversion of NoTrump or NoColor (Q10) |
| `An item with the same key has already been added. Key: <call>` | two branches that chose the same node (Q18) |

A null condition is written as an empty string. The calls use the labels of section 2.

## 4. Operations of the host

**load_system(json)** reads a document (section 7), checks it and links it. In this order: bad JSON, then nulls where a list of
roots, bids, `nextBids` or `interjections` belongs, then the two required roots. Both failures give InvalidSystem. The message
names the missing root in quotes. Linking sets parents and continuations. A continuation to an id that does not exist is
left out without an error, and the id stays in the dump.

**create_engine(system)** cannot fail. It takes well under a microsecond in C#.

**describe_auction(auction)** replays the calls and returns:

- `completed`: at least four calls, the last three passes;
- `legal`: the lowest level available in each of the five denominations (8 when there is none), whether the seat on turn may
  double, and whether it may redouble. These are the rules for people, `AuctionRules` in the reference, and they are stricter
  than what the replay itself accepts;
- `contract`: the contract as it stands, null when nobody has bid. With `completed` it is the final contract, and null means
  that the board was passed out.

The replay uses `Bid.IsBidLegal` with quirks Q1 and Q2. The first refused call gives InvalidAuction with the message
`Call <n> of the auction, <call>, cannot be made: <reason>`, where the reason is `Illegal bid!` or `Auction is already completed!`.
A bid after a double that nobody had bid before, `X 1C`, makes C# fail with a NullReferenceException. Rust refuses it as an illegal bid.

**generate_deals(count, seed)**: `DealGenerator.Generate`. A null or empty seed deals at random.

**describe_hand(hand)**: points with shape, points without, and the four suit lengths.

**describe_pair(deal, contract)**: for no trump the high card points of both hands of the declaring side and no trump count,
for a suit their points with shape and the number of trumps.

**score(contract, tricks, vulnerable)**: `BridgeScoring.Score`.

**imps(difference)**: a difference in points on the IMP scale, from 20 points for one to 4,000 for 24, with the sign it had. Not in the C# engine.

**describe_solver()**: whether deals can be solved, the reason if not, and the version, platform, bits, cores and system string
that DDS reports. The first call creates a solver.

**solve(deal)**: the trick table, asynchronous, see section 8.

**analyse(table, dealer, vulnerability, contract or null)**: par and everything derived from the table. Without a contract the
fields `difference*` and `played` are null and no cell has a `down` value.

**generate_system(system, rules)** and **validate_system(system)**: see the editor reference. In C# they are in `ISystemEditor`, apart from the host,
because they need nothing from it and the old engine does not have them.

## 5. Operations of the system

- **name**: `systemName` of the document.
- **dump(indented)**: the document as it was loaded. Marks the engine puts on nodes must not appear in it (Q9). In Rust the
  tree has no such marks, so the dump is a plain serialization.
- **find_opening(id)**: a top-level bid of "Otwarcia", disabled ones included.
- **find_defence(id)**: a top-level bid of "Obrona" that is enabled, has interjections and is not `goToOpenings`.
- **has_convention(name)**: whether a reachable bid carries the convention. Names are compared by their letters and digits
  in lower case. A name without any letter or digit matches nothing.

`find_*` returns the id, the call, condition, convention, description and interjections, or null.

## 6. Operations of the engine

**next_call(hand, auction)** answers for the seat on turn. In this order:

1. Replay the auction; an illegal one gives InvalidAuction.
2. A completed auction gives InvalidAuction, `The auction is already over.`
3. With 60 or more calls: BiddingFailed.
4. Create a fresh engine state for the hand. For every call of the auction in turn: if it was made by the seat on turn, run
   the choice (ignoring any failure) and then `observe` the call that was really made; append the call to the auction.
5. Run the choice once more. That is the answer. A failure gives BiddingFailed with its message.

The answer has the call, `node_id` (null for a natural bid), `convention` (null when blank, and for natural bids) and
`explanation`: the node's condition for a system bid, the sentence of section 9 for a natural one.

A hand with no cards gives InvalidHand.

**bid_out(deal)** runs four engines to the end and returns the calls, the contract and an error. When an engine fails, the calls
made so far are returned, the contract is null and the error is the message. C# keeps the state of the four engines here
instead of replaying, which is about twice as fast. Both ways give the same calls.

**explain(auction)** says what the last call means: whether it is in the system, and a sentence. `Pas.` for a pass. For a bid that
the system has, the distinct descriptions of the matching nodes joined with two spaces, `·` and two spaces. For any other,
`Odzywka spoza systemu - drzewo nie przewiduje jej w tym miejscu licytacji.` An auction without calls gives InvalidAuction.

**check(hand, auction)** says whether the last call was wrong for the hand of the player who made it. It returns null for anything
but a bid, for a bid whose matching node accepts the hand, and for a bid the engine would have made itself. Otherwise it
returns the promised meaning (null when the bid is not in the system) and the engine's suggestion (null when the engine
failed).

**opening_lead(hand, auction)** names the card the left opponent of the declarer leads. An auction that is not over, or was passed out, gives
InvalidAuction. A suit counts as shown when every node the bid matches promises four cards in it, so an artificial 1♣ shows no clubs; a bid
outside of the system is taken for a natural one. The leader prefers, against no trump, a long suit with a sequence, partner's suit, then his longest
suit; beside trumps ace and king, a singleton, partner's suit, a sequence, then small cards, and he does not lead away from an ace. He leads the top of a
sequence, the fourth best from an honour (the lowest of three), the second best without one, and the higher of two. Not in the C# engine.

**deal_for_practice(request)** returns a deal and the seat it is about, or null when no deal was found.

1. Refuse an empty list of seats, then an opening together with a defence, then an unknown opening, then an unknown
   defence. All give InvalidRequest.
2. Create the generator with `DealRandom.ForDeal(seed, index)`.
3. With more than one seat, draw one with `next(count)`. With one seat draw nothing. Skipping this rule changes every deal
   players have saved a seed for.
4. With a convention or a defence: search with `ConventionDealer`. The targets are the bids of the convention, or the defence
   itself when there is no convention. An unknown convention gives InvalidRequest. The deal found also decides the dealer.
5. Otherwise deal with `PracticeDealer` for the opening, or at random without one. The hand goes to the drawn seat, or to its
   partner when the role is Responder. The dealer is `index & 3`.

Vulnerability of board `index` is None, NorthSouth, EastWest, Both for `index & 3` equal to 0, 1, 2, 3.

## 7. The system document

The format is described in section 5.4 of the reference. For `dump` to match C# byte for byte:

- Properties of a node, in this order: `nodeId`, `description`, `condition`, `convention`, `pointsRange`, `spadesCardRange`,
  `heartsCardRange`, `diamondsCardRange`, `clubsCardRange`, `spadesStops`, `heartsStops`, `diamondsStops`, `clubsStops`,
  `colorDistribution`, `aces`, `kings`, `figures`, `openerBid`, `signOff`, `oneRoundForcing`, `gameForcing`, `automaticResponse`,
  `goToOpenings`, `isPreferred`, `priority`, `alert`, `isDisabled`, `interjections`, `nextBids`, `realizedGoal`, `aiSource`,
  `continuationNodeId`, `outputGameColor`, `inputBidColor`, `tryPremiumContract`, `slamConventionIndex`, `type`, `color`, `value`,
  `isFromSystem`, `explanation`.
- `interjection` is a single bid between `slamConventionIndex` and `type`. Nodes never have one.
- Properties of a rule: `ruleId`, `section`, `priority`, `after`, `afterDefence`, `interjection`, `bid`, `pointsRange`, `bidSuitRange`,
  `partnerSuitRange`, `opponentSuitRange`, `otherSuitsRange`, `opponentStops`, `higherFirst`, `oneRoundForcing`, `gameForcing`, `signOff`,
  `settlesColor`, `condition`. Of a rule's bid: `kind`, `level`, `suits`, `jump`.
- Properties of the document: `systemName`, `roots`, `generator`, `details`. Of the details: `responses`, `leads`, `discards`. Of a root: `name`, `bids`. Of a range: `lower`, `upper`.
- Null properties are left out. `interjections` is also left out when empty. `nextBids` is written even when empty, as `[]`. A range
  with neither bound is `{}`.
- Characters written as `\uXXXX` with upper-case hex digits: everything outside ASCII (characters beyond U+FFFF as two
  surrogates), U+007F, control characters without a short form, and `"`, `&`, `'`, `+`, `<`, `>`, `` ` ``. A backslash is `\\`. The short forms
  are `\b`, `\t`, `\n`, `\f`, `\r`.
- Stops keep the digits they were written with: `1.50`, `1.0` and `1` are three different texts.
- Indented output uses two spaces, `\n` and no newline at the end.

Reading: unknown properties are ignored, and trailing commas and comments are errors. Enums are read from their names in
any letter case and from numbers. C# also accepts property names in any case and numbers in quotes. No document of ours uses
either, so the port may refuse them. A node without `nodeId` gets a random one. Missing booleans are false, missing lists are
empty.

## 8. Solving

`solve` puts the deal into one queue served by a fixed number of worker threads, each with one DDS context. The rules are
pinned by the tests of `host::queue`:

- first come, first served;
- never more contexts than workers, whatever the number of callers;
- cancelling frees the caller at once: a waiting deal is dropped, a running one finishes and its result is thrown away;
- a failed deal does not take the worker with it;
- closing the host waits for the deals being solved, fails the waiting ones, and only then frees the contexts.

Options: `enabled` (true), `maxConcurrency` (0 means half the processors, at least 1 and at most 2), `largeTranspositionTable`
(false), `transpositionTableMb` (32), `maximumTranspositionTableMb` (128).

## 9. Sentences of natural bids

| Sentence | Where |
|---|---|
| `Nie znaleziono żadnej pasującej odzywki w systemie ani naturalnie.` | nothing was chosen |
| `Licytacja karna nie zaimplementowana.` | partner passed, the pair has two or more bids |
| `Nie wiadomo co zrobić.` | partner passed, this seat has bid |
| `Bezpieczne pokazanie poparcia na niskim poziomie.` | support at the two level |
| `Zgłoszenie gry w kolor ustalony w licytacji.` | settled color, strong enough |
| `Co oni robią? To nasz kontrakt.` | settled color bid by the opponents |
| `Ustalony kolor '{color}' nie nadaje się do grania.` | settled color, too weak |
| `W licytacji ustalono kolor '{color}', ale z puntków wychodzi, że nie da się tego grać. Zgłoszono go na najniższym możliwym poziomie.` | settled color not bid yet |
| `Kontra na mięso.` | the opponents outbid a claimable game |
| `Już robimy grę.` | game is already bid |
| `Zgłoszenie pasującego koloru.` | claiming a suit game |
| `Zgłoszenie BA (brak możliwości gry kolorowej).` | claiming a no-trump game |
| `Inwit do gry BA.` | invitation in no trump |
| `Zaproszenie do gry w kolor starszy.`, `Zaproszenie do gry w kolor młodszy.` | invitation in a suit |
| `Obecnie licytowany kolor nie nadawał się do zostawienia na poziomie gry.` | correcting a game |
| `GF - inwit z najlepszy kolor.` | game force |
| `Forsing na jedno okrążenie - własny kolor na najniższym możliwym poziomie.` | one-round force |
| `Akceptacja inwitu do BA.`, `Zagranie gry w kolor.`, `Zaproponowanie gry w kolor.` | answers to a no-trump invitation |
| `Zaakceptowanie inwitu.`, `Po prostu wychodzi BA z punktów.` | answers to a suit invitation |
| `Propozycja BA, gdyż nie można zaakceptować inwitu do gry kolorowej.` | the same |
| `Propozycja gry w inny kolor starszy.`, `Propozycja gry w inny kolor młodszy.` | the same |
| `Odzywka naturalna anulowana, gdyż myliła się z systemem.` | a confusing natural bid |
| `Nie można zgłosić {lowest}{color}, gdyż limit wynosił {limit}{color}.` | `SubmitLowest` over its limit |

`{color}` is the C# enum name: `Clubs`, `Diamonds`, `Hearts`, `Spades`, `NoTrump`. The misspelling "puntków" is part of the text. A game
bid that turns into a pass keeps the sentence it was given.

The C# code has a few more sentences in methods nobody calls (`SubmitOrPass`, `SubmitGame`, `SubmitWithRaise`, `BidNode.ToBid`). They are not
needed.

## 10. The C ABI

The C ABI is the set of plain functions the compiled library exports, so that C# can call it with P/Invoke. Rust types cannot
cross it. Eight structs with a fixed layout can.

| What | Rust | C# |
|---|---|---|
| structs | `src/ffi/layout.rs` | `Cdb.EngineNative/Layout.cs` |
| functions and status codes | `src/ffi/mod.rs` | `Cdb.EngineNative/NativeMethods.cs` |
| agreed sizes and offsets | `abi-layout.txt`, checked by a test on both sides | the same file |

These files are the definition, and this section explains them. A change goes into all of them together and raises the ABI version.
Try to manage with the structs there are: the user wants as few of them as possible.

| Struct | Bytes | Used for |
|---|---|---|
| `CdbText` | 16 | any text, in and out |
| `CdbDeal` | 40 | four hands and the dealer |
| `CdbAuction` | 64 | the dealer and up to 62 calls |
| `CdbContract` | 12 | a contract, with tricks and score where it has been played |
| `CdbStatus` | 20 | `describe_auction` |
| `CdbDecision` | 56 | a call of the engine, and the meaning of a call |
| `CdbPractice` | 80 | a practice request |
| `CdbAnalysis` | 36 | the numbers of an analysis |

Documents stay JSON text inside a `CdbText`, because JSON is what they are everywhere else: a system, a list of rules, the issues
of the validator, the conflicts of the generator.

### 10.1 Rules for every function

- The result is a status. 0 is success, 1 to 10 are the errors of section 3, 100 is a panic caught at the boundary, 101 a null
  pointer, bad UTF-8 or a number out of range in a struct. 102 and 103 go to the callback of `cdb_solve` only.
- Every function catches panics.
- The last parameter of most functions is `memory`. It receives one handle that owns every text of the answer, or the message of
  the error, and is null when there is neither. `cdb_message` reads the message. `cdb_free_memory` frees everything at once. Texts
  point into it and die with it. The caller frees it after an error too.
- Input belongs to the caller and is not kept after the function returns.
- On an error the other outputs are left as they were.
- Hosts, systems and engines are reference counted inside. An engine keeps its host and system alive, so handles can be closed in
  any order. All closing and freeing functions accept null.
- `u8` flags are 0 or 1. Enums have the numbers of section 2.

### 10.2 What is not obvious from the declarations

- **`cdb_open_host`**: the options of section 8, one by one.
- **`cdb_describe_auction`, `cdb_describe_hand`, `cdb_describe_pair`, `cdb_score`, `cdb_imps`, `cdb_generate_deals`** need no host. `cdb_generate_deals`
  fills an array of `count` deals. A null seed deals at random. `cdb_describe_pair` gives -1 trumps for no trump. `cdb_score` reads the
  tricks from the contract.
- **`cdb_describe_solver`** returns the error SolverUnavailable, with the reason as its message, when there is no solver.
- **`cdb_solve`** returns at once. When it returned 0, `solved` is called exactly once, from a worker thread or from `cdb_cancel`. The tricks
  are 20 bytes: north, east, south, west, and for each clubs, diamonds, hearts, spades, no trump. The pointers are valid during the
  call only. A cancelled deal has status 102, a deal dropped by closing the host 103. `cdb_close_host` returns when no call can come any
  more, and must not be called from `solved`.
- **`cdb_analyse`** takes a table in the same form and a contract, null or level 0 for none. `contracts` has room for 13: 10 for par, of which
  `par_count` are used, then the best of north-south, the best of east-west, and the contract as played. C# works out the rest of
  `DealAnalysis` from these: a contract is a sacrifice when its tricks fall short of `level + 6`; the best of a pair is a defence when the
  declarer belongs to the other pair; the best par contract is the first that is no sacrifice, or the first; a cell makes a level when it has
  more than six tricks; the side favoured by par follows from the sign of `par_score`. `score` is the score for the pair in `best`, for the
  declaring side in `played`, and 0 in the par contracts.
- **`cdb_load_system`** also returns the name of the system.
- **`cdb_find_bid`** returns the bid as a JSON object in the format of section 7, with an empty `nextBids`, and a null text when there is none. `node_id` points
  to 16 bytes.
- **`cdb_next_call`** and **`cdb_explain`** fill one decision. For `cdb_explain` only `from_system` and `explanation` have a meaning.
- **`cdb_bid_out`** fills up to 60 decisions. A failed auction is still a success of the function: `failure` has the message, and the contract has
  level 0. A board passed out has level 0 and a null `failure`.
- **`cdb_check`** sets `wrong` to 0 when there is no objection, and the rest then has no meaning. It is 1 when there is one together with a
  suggestion, and 2 when the engine had no suggestion to make.
- **`cdb_opening_lead`** writes the index of a card, `color * 13 + value`.
- **`cdb_deal_for_practice`** sets `found` to 0 when no deal turned up. Opening and defence ids count only when their flags are set.
- **`cdb_generate_system`** takes and returns documents. `conflicts` is a JSON list of `{nodeId, path}`. **`cdb_validate_system`** returns a JSON list of issues with
  the properties `severity`, `message`, `path`, `nodeId`, `conventionContext`, `conditionRepair` and `repair` (`field`, `bound`, `value`), nulls left out.

A bid of a system that does not exist, such as a double with a level, gives InvalidCall with the message of `Call` when the engine chooses it.

`crate-type` stays `rlib`, `cdylib` and `staticlib`. The staticlib is for iOS.

## 11. The C# side

| Project | Holds |
|---|---|
| `Cdb.EngineStructure` | the interfaces and types the server uses, namespace `Cdb.Engine`, and the system document in `Cdb.Engine.Documents` |
| `Cdb.EngineNative` | the Rust engine behind them, namespace `Cdb.Engine.Native` |
| `Cdb.EngineNative.Tests` | the tests of the two above |
| `Cdb.EngineLegacy` | the C# engine behind them, built on Model. Not used any more |

Building `Cdb.EngineNative` runs `cargo build --release` in both configurations, since an unoptimised engine is many times slower, and puts the library and the
license of DDS into the output of every project that refers to it. `-p:SkipEngineBuild=true` takes the library that is already in `target/release`, which is what the
image does after building it in a stage of its own.

`Cdb.EngineNative` holds `NativeEngineHost`, with its system and engine, and `NativeSystemEditor`, on top of the structs and functions:

- `SafeHandle` for the host, the system and the engine. The memory handle is freed in a `finally` right after its texts have been copied.
- `SolveAsync` wraps the callback in a `TaskCompletionSource` created with `RunContinuationsAsynchronously`, passed through a `GCHandle`. Status 102
  becomes a cancelled task and 103 an `ObjectDisposedException`.
- Status 1 to 10 becomes an `EngineException`. 100 and 101 become an `InvalidOperationException`, because they are bugs.
- An auction of more than 62 calls cannot be passed on. Refuse it with BiddingFailed and the message for an auction that is too long.
- Nothing is decided in C#. If the wrapper needs a rule of bridge, the crate is missing an operation.

`Cdb.EngineNative.Tests` checks the layout of the structs, every operation once in both directions, errors, cancelling and closing. It reads the files recorded for
the crate in `Cdb.Engine/tests`. How the engine bids is tested in the crate.

`Cdb.Engine.Tests` is outside of the solution, but it still builds and runs. `Engines/NativeEngine.cs` runs the tests of that folder against it, under `#if NATIVE_ENGINE`. The project defines `NATIVE_ENGINE`
when `target/release` holds the library.

`LiveComparisonTests.cs` asks both engines the same questions: whole auctions, every call, explanation and warning in them and in random auctions,
practice deals, trick tables, analyses, and the editor. It uses the two frozen systems and copies of them changed at random. The normal suite takes 2,000 deals
per system. `LIVE_DEALS=100000` makes the long run, and `LIVE_SEED` gives other deals:

```
LIVE_DEALS=100000 dotnet test ../Cdb.Engine.Tests --filter "FullyQualifiedName~LiveComparison"
```

One difference is accepted: the search for a practice deal stops after 4 seconds, so the faster engine may find a deal where the other gave up.

# Engine contract

The crate offers what the interfaces in `Cdb.EngineLegacy` offer (C# namespace `Cdb.Engine`). The server knows only those
interfaces, so replacing the engine must not change a line of it. This document gives the operations and their exact
rules, then the C ABI that carries them. How the algorithms work is in [model-reference.md](model-reference.md).

## 1. The three objects

| Object | C# interface | Lifetime | Holds |
|---|---|---|---|
| host | `IEngineHost` | one per process | the solver pool and its queue |
| system | `IBiddingSystem` | as long as anyone uses it | one linked, immutable system tree |
| engine | `IBiddingEngine` | any, thousands may exist | references to a host and a system, nothing else |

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

**generate_deals(count, seed)**: `DealGenerator.Generate`. A null or empty seed deals at random.

**describe_hand(hand)**: points with shape, points without, and the four suit lengths.

**describe_pair(deal, contract)**: for no trump the high card points of both hands of the declaring side and no trump count,
for a suit their points with shape and the number of trumps.

**score(contract, tricks, vulnerable)**: `BridgeScoring.Score`.

**describe_solver()**: whether deals can be solved, the reason if not, and the version, platform, bits, cores and system string
that DDS reports. The first call creates a solver.

**solve(deal)**: the trick table, asynchronous, see section 8.

**analyse(table, dealer, vulnerability, contract or null)**: par and everything derived from the table. Without a contract the
fields `difference*` and `played` are null and no cell has a `down` value.

**generate_system(system, rules)** and **validate_system(system)**: see the editor reference. They are new in the contract. C# has
no interface for them yet, because the server still calls Model directly.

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
- Properties of the document: `systemName`, `roots`, `generator`. Of a root: `name`, `bids`. Of a range: `lower`, `upper`.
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
those of `WorkQueue` and are pinned by `WorkQueueTests`:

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
cross it, so it carries numbers, pointers to bytes and opaque handles.

```c
typedef struct { uint8_t *ptr; size_t len; size_t cap; } cdb_buffer;   /* UTF-8, owned by the library */

uint32_t cdb_abi_version(void);                                        /* 1 */
void     cdb_buffer_free(cdb_buffer buffer);

int32_t  cdb_host_new(const uint8_t *options, size_t len, cdb_host **out, cdb_buffer *error);
void     cdb_host_free(cdb_host *host);
int32_t  cdb_host_call(const cdb_host *host, uint32_t operation, const uint8_t *input, size_t len, cdb_buffer *out);

int32_t  cdb_system_load(const cdb_host *host, const uint8_t *json, size_t len, cdb_system **out, cdb_buffer *error);
void     cdb_system_free(cdb_system *system);
int32_t  cdb_system_call(const cdb_system *system, uint32_t operation, const uint8_t *input, size_t len, cdb_buffer *out);

int32_t  cdb_engine_new(const cdb_host *host, const cdb_system *system, cdb_engine **out);
void     cdb_engine_free(cdb_engine *engine);
int32_t  cdb_engine_call(const cdb_engine *engine, uint32_t operation, const uint8_t *input, size_t len, cdb_buffer *out);

typedef void (*cdb_solved)(void *context, int32_t status, const uint8_t *result, size_t len);
int32_t  cdb_host_solve(const cdb_host *host, const uint8_t *deal, size_t len, void *context, cdb_solved done, uint64_t *ticket);
void     cdb_host_cancel(const cdb_host *host, uint64_t ticket);
```

Rules:

- A status of 0 means success. 1 to 10 are the codes of section 3, and the buffer then holds `{"message": "..."}`. 100 means a panic
  caught at the boundary. 101 means a null pointer, bad UTF-8, an unknown operation or input that is not the expected JSON.
- Input stays with the caller and is not kept after the function returns. Every buffer handed out is freed with
  `cdb_buffer_free`, also after an error. An empty buffer has a null pointer and may be freed.
- Every exported function catches panics.
- Handles are reference counted inside: an engine keeps its system and host alive, so handles may be freed in any order.
- `done` is called exactly once for every `cdb_host_solve` that returned 0, from a worker thread or from `cdb_host_cancel`. The result
  is valid only during the call. A cancelled deal reports status 102, a deal dropped by closing the host 103.
- `cdb_host_free` returns when no `done` can come any more.

Operations and their JSON. Property names are camelCase, enums are written by name, nulls are left out. A hand is its 64-bit
number, which fits a JSON number exactly, since only 52 bits are used. A call is one number: 0 pass, 1 double, 2 redouble, and
`3 + (level - 1) * 5 + (color - 1)` for a bid, so 3 is 1♣ and 37 is 7NT.

| Object | Operation | Input | Output |
|---|---|---|---|
| host | 1 describe_auction | `{dealer, calls}` | `{completed, minimumLevel: [5 numbers, clubs to no trump], canDouble, canRedouble, contract?}` |
| host | 2 generate_deals | `{count, seed?}` | `[{dealer, hands: [n, e, s, w]}]` |
| host | 3 describe_hand | a hand | `{points, pointsNt, spades, hearts, diamonds, clubs}` |
| host | 4 describe_pair | `{deal, contract}` | `{points, trumps?}` |
| host | 5 score | `{contract, tricks, vulnerable}` | a number |
| host | 6 describe_solver | empty | `{available, unavailableReason?, version?, platform?, bits?, cores?, details?}` |
| host | 7 analyse | `{table, dealer, vulnerability, contract?}` | the record `DealAnalysis` |
| host | 8 generate_system | `{system, rules}` | `{system, conflicts: [{nodeId, path}]}` |
| host | 9 validate_system | the system document | a list of issues |
| system | 1 name | empty | a string |
| system | 2 dump | `{indented}` | the document itself, not a JSON string |
| system | 3 find_opening, 4 find_defence | `{nodeId}` | `{nodeId, call, condition?, convention?, description?, interjections}` or `null` |
| system | 5 has_convention | `{name}` | a boolean |
| engine | 1 next_call | `{hand, dealer, calls}` | `{call, nodeId?, convention?, explanation?}` |
| engine | 2 bid_out | `{dealer, hands}` | `{calls: [as above], contract?, error?}` |
| engine | 3 explain | `{dealer, calls}` | `{isFromSystem, explanation}` |
| engine | 4 check | `{hand, dealer, calls}` | `{promised?, suggested?}` or `null` |
| engine | 5 deal_for_practice | `{seed?, index, seats, role, openingId?, defenceId?, convention?}` | `{deal, seat}` or `null` |

A trick table is a list of 20 numbers: north, east, south, west, and for each clubs, diamonds, hearts, spades, no trump. A
contract is `{declarer, level, color, isDoubled, isRedoubled}`. `solve` takes a deal and gives a table.

`crate-type` stays `rlib`, `cdylib` and `staticlib`. The staticlib is for iOS.

## 11. The C# side

1. Move the interfaces and types of `Cdb.EngineLegacy` that are public (everything except `EngineHost`) to a project
   `Cdb.EngineContract`. The namespace stays `Cdb.Engine`, so no using changes. `TrickTable` needs a constructor both engines can call.
2. `Cdb.EngineNative` implements the interfaces over P/Invoke with `SafeHandle` for the three handles. `SolveAsync` wraps the
   callback in a `TaskCompletionSource` created with `RunContinuationsAsynchronously`. Status 102 becomes a cancelled task,
   103 an `ObjectDisposedException`, 100 and 101 an `InvalidOperationException`.
3. The tests in `Cdb.Engine.Tests/Legacy` create their host in one place and run for both engines. `ModelMappingTests` and
   `WorkQueueTests` test internals of the C# engine and stay as they are. `EngineProbe` compares Model with the stateless
   C# engine; add the native engine as a third voice.
4. The native library is built by cargo and copied next to the test assembly. Building the C# solution must keep working on
   a machine without Rust: when the library is missing, the native tests are reported as skipped, not as passed.

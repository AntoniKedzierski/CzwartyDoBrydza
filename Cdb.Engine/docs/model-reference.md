# Model project reference

This document describes the C# `Model` project (net8.0) as it is on branch `dev`, with enough detail to rewrite the bidding
engine in Rust (`Cdb.Engine`) and get the same auctions out of it. It covers the data types, the system tree and its JSON
format, the engine algorithm step by step, everything built around the engine (dealing, auction rules, scoring, double
dummy), and the places where the current code behaves differently from what its comments say.

The port is done and `Model` is no longer used. The document stays as the description of what the crate does and why.

File paths are relative to `Model/`. Where a number, a sort order or a tie-break is given, it is the one the code uses.

## 1. Project layout

| Folder | What lives there | Needed for the engine port |
|---|---|---|
| `Enums/`, `Card.cs`, `Hand.cs`, `Helpers/` | cards, hands, seats, small conversions | yes |
| `Bidding/Bids/` | `Bid`, `InterruptedBid`, `BidNode`, `Root` | yes |
| `Bidding/Auction.cs`, `NumberRange.cs`, `Contract.cs` | the auction and what can be read from it | yes |
| `Bidding/AI/BiddingSystem.cs`, `BiddingSystemJson.cs` | the system tree, lookups, JSON | yes |
| `Bidding/AI/Engine/` | `BidEngine`, `SystemBranch`, `ExtendedSystemBranch` | yes, this is the engine |
| `Bidding/AI/Eval/HandEvaluation.cs` | what a pair knows about its combined hands | yes |
| `Bidding/AuctionRules.cs`, `BidExplainer.cs`, `BotAuction.cs` | human legality, explaining human bids, bots-only auction | yes |
| `Dealing/` | the seeded generator, conditioned dealing, convention search | yes |
| `Scoring/BridgeScoring.cs` | duplicate scoring | yes |
| `DoubleDummy/` | DDS wrapper, par, post-mortem of an auction | yes, rebuilt on DDS linked into the crate |
| `Bidding/Generator/` | builds a system tree from rules (editor feature) | yes, see the [editor reference](editor-reference.md) |
| `Bidding/Validation/` | checks a system tree for contradictions (editor feature) | yes, see the [editor reference](editor-reference.md) |
| `Player.cs`, `Points/IPoints.cs`, `Conventions/`, `Enums/GameMode.cs`, `ForcingStrategy.cs`, `ConventionLevel.cs`, `PlayerRole.cs` | leftovers, barely or not used | no |

The only package dependency is Newtonsoft.Json, used by the legacy `BiddingSystem(string filePath)` constructor.
Everything else uses System.Text.Json.

## 2. Basic types

### 2.1 Enums and their integer values

The integer values matter: the code compares and sorts by them.

| Enum | Values |
|---|---|
| `CardColor` | Clubs 0, Diamonds 1, Hearts 2, Spades 3 |
| `CardValue` | Two 0, Three 1, ... Ten 8, Jack 9, Queen 10, King 11, Ace 12 |
| `BidColor` | NoColor 0, Clubs 1, Diamonds 2, Hearts 3, Spades 4, NoTrump 5 |
| `BidType` | Pass 0, Submit 1, Double 2, Redouble 3 |
| `PlayerPosition` | North 0, East 1, South 2, West 3 |
| `Pair` | NorthSouth 0, EastWest 1 |
| `Vulnerability` | None 0, NorthSouth 1, EastWest 2, Both 3 |
| `BiddingGoal` | None, Pass, Game, GameForcing, Premium, MinLoss, Penalty (stored on nodes as `realizedGoal`, never read) |
| `PracticeRole` | Opener, Responder |
| `Doubling` (in `Scoring/`) | None, Doubled, Redoubled |

All of them are written to JSON as strings (`"Spades"`), and reading also accepts numbers.

### 2.2 Seats (`Helpers/BiddingHelper.cs`)

Seats go clockwise in enum order. With `p` as the integer value:

- partner is `(p + 2) % 4`, left opponent (next to bid) is `(p + 1) % 4`, right opponent is `(p + 3) % 4`;
- the pair is NorthSouth for even `p`, EastWest for odd;
- `Pair.Seats()` returns `[North, South]` or `[East, West]`, always in that order.

Other helpers: `ToBidColor`/`ToCardColor` between the two colour enums (both throw on NoColor and NoTrump),
`IsMajor` (hearts, spades), `IsColorGame` (a suit), `IsNoTrumpGame`, and `ColorMark` (♣ ♢ ♡ ♠ NT; diamonds and hearts
use the white suit symbols).

`BoardHelper.VulnerabilityOf(index)` cycles None, NorthSouth, EastWest, Both by deal index, starting at zero.

### 2.3 Card

A value and a colour. High card points: ace 4, king 3, queen 2, jack 1, everything else 0. Equality is by value and colour.

### 2.4 Hand (`Hand.cs`)

The constructor sorts the cards by colour descending, then value descending (spades first, ace first), and computes:

- `PointsNt`: plain high card points;
- `Points`: high card points plus a shape adjustment per suit (below);
- `SpadesCount`, `HeartsCount`, `DiamondsCount`, `ClubsCount`.

Shape adjustment of one suit, with `n` cards in it:

| n | adjustment |
|---|---|
| 0 | +3 |
| 1 | +2, then -1 if it is the jack, else -2 if it is the queen, else -2 if it is the king |
| 2 | +1, then -1 if one of the two is the jack, else -1 if one is the queen |
| 3 or more | 0 |

A singleton ace keeps +2. A doubleton with both queen and jack loses only one point. The bidding system's point ranges
(`pointsRange`) are compared with `Points`, not with `PointsNt`, so "12-14 PC" in a tree means 12-14 with the shape
adjustment.

`StopCount(color)` returns a fraction:

- 0 when the suit is void;
- +1 for the ace;
- +1 for the king, or +0.5 when the king is a singleton;
- for the queen with at least two cards: +1, or +0.5 when the suit is a doubleton.

`Matches(points, spades, hearts, diamonds, clubs, aces, kings, figures)` is true when every range given contains the
value (an absent bound is open), aces and kings match exactly when given, and every figure requirement holds: `true`
means the card must be in the hand, `false` means it must not.

`GetLongestColor()` returns the longest suit, the higher ranking suit on a tie. `HasEvenDistribution`,
`GetStrongestColors`, `HasMajorFour`, `Fits` and the strongest/weakest card helpers exist but the engine does not call
them.

### 2.5 NumberRange (`Bidding/NumberRange.cs`)

Two nullable integers, `Lower` and `Upper`. A null bound is open. The comparison operators against an integer are
unusual and the evaluation code depends on them:

| expression | means | null range or null bound |
|---|---|---|
| `range >= n` | `Lower >= n` | false |
| `range > n` | `Lower > n` | false |
| `range <= n` | `Upper <= n` | false |
| `range < n` | `Upper < n` | false |

So `Points >= 24` asks "are we sure of at least 24", and `Points <= 25` asks "are we sure of at most 25".

- `Narrow(other)` intersects: it raises `Lower` and lowers `Upper` when `other` has a tighter non-null bound.
- `Combine(other, limit)` adds two ranges for two hands: each bound becomes the sum of both bounds (a null bound counts
  as 0, unless both are null, in which case the result stays null), `Upper` is capped at `limit`, and `Lower` is pulled
  down to `Upper` if it ended up higher.
- `ToString` writes `12-14`, `12+` or `<14`.

## 3. Bids

### 3.1 Bid (`Bidding/Bids/Bid.cs`)

Fields: `Type`, `Color`, `Value` (level 1 to 7, null for pass, double and redouble), `IsFromSystem`, `Explanation`.
A pass, double and redouble have `Color = NoColor`.

- `MakesGame()`: a submit of 3NT or more, 4♥/4♠ or more, or 5♣/5♦ or more.
- `ToString()`: `Pass`, `X`, `XX`, or level plus colour mark (`1♠`, `3NT`).
- `GetBidCode()`: `Value * 10000 + Type * 1000 + Color * 100`, used as a hash and for grouping.
- `Equals(Bid other)`: same type and colour, and the same level, except that a null level on `other` matches any level.
  The tree lookups use this.
- `CompareTo`: by level first (a null level sorts before every level, so a pass is the "cheapest" bid), then by colour
  in the order ♣ ♦ ♥ ♠ NT. Double and redouble also have a null level and NoColor, so they sort together with pass.

`IsBidLegal(auction)` is the legality check the engine and `Auction.Submit` use:

1. A pass is always legal. A level above 7 never is.
2. With no non-pass call in the auction yet, everything is legal (including a double or redouble).
3. Let `last` be the last non-pass call. A double is legal when `last` is a submit. A redouble is legal when `last` is a
   double. Neither check looks at who made `last`.
4. Let `lastSubmit` be the last submit. A submit is legal when its level is higher than `lastSubmit`'s, or when the
   level is equal and its colour is higher than the colour of `last`, not of `lastSubmit` (quirk Q1 in section 10).

### 3.2 InterruptedBid (`Bidding/Bids/InterruptedBid.cs`)

A `Bid` plus `Interjection`: the opponent's call made just before it, or null. It describes a call as it was made in a
real auction. `ValueEquals` compares the bids and the interjections.

### 3.3 BidNode (`Bidding/Bids/BidNode.cs`)

A node of the system tree. It extends `InterruptedBid`, so a node is itself a bid: its `Type`, `Color` and `Value`
are the call it stands for. The inherited `Interjection` is always null on a node; the node lists the interjections it
applies after in `Interjections` instead.

| Field | Meaning |
|---|---|
| `NodeId` | GUID, stable identity, used by clients and by `ContinuationNodeId` |
| `Condition` | what the bid shows, in Polish, shown to the player as the explanation |
| `Description`, `Convention`, `AiSource` | free text; `Convention` names the convention the bid belongs to |
| `PointsRange`, `SpadesCardRange`, `HeartsCardRange`, `DiamondsCardRange`, `ClubsCardRange` | ranges the hand must meet |
| `SpadesStops`, `HeartsStops`, `DiamondsStops`, `ClubsStops` | decimal; 0 means "no stop in the suit", any other value "at least this many" |
| `Aces`, `Kings` | exact counts |
| `Figures` | `Card -> bool`, per-card requirements |
| `ColorDistribution` | free text, stored and never checked |
| `OpenerBid` | true for bids of the side that started the sequence, false for its partner |
| `OneRoundForcing`, `GameForcing`, `SignOff`, `AutomaticResponse`, `Alert` | flags; the engine reads the two forcing flags only |
| `GoToOpenings` | on a defence node: treat the hand as if it were opening instead |
| `IsPreferred` | sort before other bids of the same priority |
| `Priority` | int, 0 first, higher later |
| `IsDisabled` | switched off; it and everything under it are skipped |
| `Interjections` | list of `Bid`; the opponent calls after which this node applies; empty means "no interjection" |
| `NextBids` | children |
| `ContinuationNodeId` | GUID of another node whose children are also children of this one |
| `OutputGameColor` | the denomination the sequence has settled on, read by the natural continuation |
| `InputBidColor`, `TryPremiumContract`, `SlamConventionIndex`, `RealizedGoal` | stored, not read by the engine |

Runtime-only fields, never serialized: `Parent` (set by `AssignParent`), `Continuation` (set by `AssignContinuations`).

Methods the engine uses:

- `GetNextBids()`: `NextBids`, plus `Continuation.NextBids` when there is a continuation, without disabled nodes.
- `GetPath()`: the nodes from the root of the tree down to this node, inclusive.
- `GetDepth()`: number of ancestors (a top-level node has depth 0).
- `Matches(Hand)`: `Hand.Matches` with all ranges, counts and figures, and every stop requirement.
- `MatchesEntirePath(Hand)`: true at depth 0 or 1; otherwise the grandparent, its grandparent and so on up the tree
  must all match the hand. These are the earlier bids of the same player.
- `Evaluate()`: a `HandEvaluation` of the player who made this node. It takes the nodes of `GetPath()` with the same
  `OpenerBid` as this node, sorts them by bid (`CompareTo`, not by path order) and narrows a fresh evaluation with each.
- `GetDeclaredGameColor()`: `OutputGameColor` of this node or the nearest ancestor that has one.
- `AcceptsInterjection(actual)`: `actual` is not null and equals (by `Bid.Equals`) one of `Interjections`.
- `FilterByInterjection(nodes, actual)`: groups `nodes` by `GetBidCode()`. In each group, if some nodes accept
  `actual`, only those stay; otherwise only the nodes without interjections stay. Choosing your own bid and reading
  partner's bid both go through this, so both partners give a call the same meaning.
- `EqualsByColorAndValue(other)`: same colour and level, or both are passes.
- `Equals(BidNode)`: by `NodeId`.

Static factories that build natural bids (nodes that are not in the tree, `IsFromSystem = false`). `lowest` below is
`auction.GetLowestLegalValue(color)`.

| Factory | Result |
|---|---|
| `Submit(v, c, text)` | the bid `v c` |
| `SubmitLowest(auction, c, limit, text)` | `lowest c`, or a pass when `lowest > limit` |
| `SubmitLowest(auction, c, text)` | `lowest c` with no limit, which can be level 8 |
| `SubmitWithRaise(auction, c, text)` | `(lowest + 1) c` |
| `SubmitOrPass(auction, v, c, text)` | `v c`, or a pass when `v > lowest` (unused) |
| `SubmitGame(c, text)` | 3NT, 4♥, 4♠, 5♣ or 5♦ |
| `SubmitLowestLegalGameOrDouble(auction, c, text)` | game level or `lowest`, whichever is higher; never a double despite the name |
| `SubmitGameOrPass(auction, c, text)` | the game bid, or a pass when `lowest` is already above game level (NT: `lowest >= 4`, major: `>= 5`, minor: `>= 6`) |
| `Pass(text)`, `Double(text)`, `Redouble(text)` | the call |

The `text` arguments are Polish sentences that become the bid's `Explanation`.

### 3.4 Root (`Bidding/Bids/Root.cs`)

A named list of top-level nodes. `GetNodesOnPath` is used only by an unused helper.

## 4. The auction (`Bidding/Auction.cs`)

State: `Dealer`, `CurrentBidder`, `AuctionHistory` (a list of `Bid`). The bidder of history index `i` is
`(Dealer + i) % 4`. `Start(dealer)` resets everything.

- `Submit(bid)` throws when the auction is complete or `bid.IsBidLegal(this)` is false, then appends and moves
  `CurrentBidder` on.
- `IsCompleted()`: at least four calls and the last three are passes. This covers four passes at the start too.
- `GetLowestLegalValue(color, offset = 0)`: looks at the last submit (skipping `offset` calls from the end). None: 1.
  Last submit in a lower colour than `color`: the same level. Otherwise: one level higher. Returns 8
  (`NoLegalValue`) when nothing in that colour can be bid any more.
- `CanSubmit(level, color)`: `GetLowestLegalValue(color) <= level`.
- `GetInterjection()`: the interjection before the call about to be made, which is `GetInterjection(history.Count)`.
- `GetInterjection(index)` (private): walk back from `index - 1`, skip passes, take the first non-pass call. It is an
  interjection when its distance to `index` is odd (an opponent made it), otherwise there is none (partner made it).
  Example: RHO 1♥, pass, LHO pass, then partner: the interjection before partner is 1♥.
- `GetLastPlayerBid(seat, passAsNull)`: the seat's most recent call with its interjection; with `passAsNull`, a pass
  gives null.
- `GetPlayersSequence(seat, out openingPlayer)`: every call of the seat's pair in order, passes included, each with
  its interjection; `openingPlayer` is the member of the pair who made its first non-pass call.
- `GetLastSubmittedBid(onlySubmitions = false, offset = 0)`: the last submit, or the last non-pass call when
  `onlySubmitions` is false.
- `GetLastSubmittedBid(out bidder)`: the last submit and who made it.
- `GetLastBid()`: the last non-pass call.
- `CanDouble(seat)`: the last non-pass call is a submit and an opponent of `seat` made it.
- `GetCurrentContractColor()`: colour of the last submit.
- `GetCurrentContractColor(out proposedBy)`: see quirk Q3.
- `PlayerOpenedAuction(seat)`: the seat made the first non-pass call.
- `AnySubmits()`, `NobodyBidsYet()`, `AtGameLevel` / `ReachedGameLevel()`.
- `GetAuctionWinner(seat, color)`: the member of the seat's pair who first bid `color`; this is the declarer.
- `GetContract(players)`: a passed-out contract when nobody bid, otherwise the last submit, doubled or redoubled when
  the last non-pass call is a double or redouble, with the declarer from `GetAuctionWinner`. The `players` argument is
  not used.

`Contract` (`Bidding/Contract.cs`) holds `Value`, `Color`, `IsDoubled`, `IsRedoubled`, `Player` (declarer) and
`Passed`. `Label()` writes `4♠ X`. `PairStrength(hands)` returns the declaring pair's no-trump points for a NT
contract, or its `Points` plus its combined trump length for a suit contract.

## 5. The bidding system

### 5.1 Structure (`Bidding/AI/BiddingSystem.cs`)

A system is `SystemName`, a list of `Roots`, and optionally `Generator` (the rules it was generated from). The engine
uses two roots, found by name:

- `"Otwarcia"`: openings, and everything bid after them;
- `"Obrona"`: defences, the first call of a pair after the opponents opened, and everything after them.

Other roots may exist and are ignored by the engine. A system without "Otwarcia" makes `Openings()` throw. A system
without "Obrona" makes `GetSequenceHeads` throw a null reference exception (it calls `Defences()!.Bids`).

The tree alternates between the two partners: children of an opener's bid are partner's answers, their children are
the opener's rebids, and so on. Opponents' calls are not nodes; they appear only as `Interjections`.

### 5.2 Loading and linking

`BiddingSystemJson.LoadSystem(json)` only deserializes. The caller has to link the tree before the engine can use it:

1. `AssignParent()`: sets `Parent` on every node.
2. `AssignContinuations()`: for every node with `ContinuationNodeId`, finds the node with that id anywhere in the
   system and stores it in `Continuation`. A dangling id leaves `Continuation` null and is not an error.

The server does both in `Cdb.Server/Data/BiddingSystemMapper.cs`. In Rust, do it inside `load_system` and return a
tree that is already linked and immutable.

### 5.3 Lookups

- `AllNodes()`: every node of every root, depth first.
- `GetSequenceHeads(sequence)`: finds the nodes a pair's sequence of calls leads to. It starts with the top-level
  nodes of both openings and defences, and for each call except the last replaces the set with the children
  (`GetNextBids()`) of the nodes that match that call. It returns the nodes matching the last call.
- `GetMatchingBids(nodes, lookup)`: nodes equal to `lookup` (by `Bid.Equals`) and not disabled, then filtered by
  interjection. When `lookup` is an `InterruptedBid`, `FilterByInterjection` uses its single `Interjection`. When
  `lookup` is a `BidNode` with interjections (a step of a path taken from the tree), the result is the union of
  `FilterByInterjection` over each of its interjections.
- `GetNextBids(sequence)`: the children of all heads of the sequence.
- `GetOpenings(bid)`, `FindOpening(id)`, `FindDefence(id)`: lookups used by the server. `FindDefence` only accepts a
  defence that is enabled, is not `GoToOpenings`, and has interjections.

### 5.4 JSON format (`Bidding/AI/BiddingSystemJson.cs`)

One format is used for seed files, database blobs, the API and client import/export:

- camelCase property names, enums as strings, null properties left out;
- `interjections` left out when empty (and read back as an empty list);
- `figures` written as an object whose keys are `"<CardValue>.<CardColor>"`, for example `{"Ace.Spades": true,
  "King.Hearts": false}`, sorted by value descending, then colour descending;
- `parent` and `continuation` never written; `continuationNodeId` is.

A node in a seed file looks like this (abridged):

```json
{
  "nodeId": "af3f8d53-c25d-4f2e-abcc-892648c9bd49",
  "condition": "10+ PC, 3+ trefli, układ zrównoważony.",
  "pointsRange": { "lower": 10 },
  "clubsCardRange": { "lower": 3, "upper": 4 },
  "openerBid": false,
  "oneRoundForcing": false,
  "gameForcing": false,
  "goToOpenings": false,
  "isPreferred": false,
  "priority": 0,
  "isDisabled": false,
  "interjections": [ { "type": "Double", "color": "NoColor", "isFromSystem": false } ],
  "nextBids": [ ],
  "realizedGoal": "None",
  "type": "Submit",
  "color": "Clubs",
  "value": 2,
  "isFromSystem": false
}
```

Seed systems are in `Cdb.Server/Seed/` (`Naturalny.json`, `WJ Jassem.json` with about 3,000 nodes). They are the
best test input for the port.

## 6. The engine (`Bidding/AI/Engine/`)

### 6.1 State

One `BidEngine` sits in one seat for one deal. It is created with the seat's `Hand`, the shared `Auction`, the
`Position`, the `BiddingSystem` and a deal number (stored, unused). Between calls it keeps:

- `OwnBidsHistory`: the bids it returned;
- `Branches`: the list of `SystemBranch` objects describing where the pair is in the tree;
- `PartnerOpened`: recomputed on every call, otherwise unused.

`Get()` returns the next call. It throws `InvalidOperationException("The engine selected an illegal bid.")` when the
chosen call is illegal, returns a pass explained as "no matching bid in the system or naturally" when nothing was
chosen, and appends the result to `OwnBidsHistory`.

`Observe(made)` tells the engine what its seat really said, between `Get()` and the call entering the auction. It does
nothing when the call is the one `Get()` returned. Otherwise it takes the branches as they stood before the choice and
follows the call that was made:

- a call found among the children of the heads moves the branches there (only when partner has just bid, because after
  partner's pass the children are his answers);
- a pass the system does not describe leaves the branches where they were and does not count as an own bid;
- any other call turns every branch into an `ExtendedSystemBranch`;
- with no branches yet, the call is looked up among the openings and defences.

`Cdb.EngineLegacy` keeps no engine between calls. For every request it replays the auction through a fresh `BidEngine`,
calling `Get()` and `Observe()` at each earlier turn of the seat.

### 6.2 Choosing a call (`SelectOptimalBid`)

1. If the auction has no submit yet, try an opening (6.3) and return it, or null.
2. Read the last calls of partner, left opponent and right opponent, each with pass read as null, and the pair's
   sequence of non-pass calls (`GetBidSequence`).
3. If partner's last call is null (partner has not bid, or passed last time):
   - if both opponents' last calls are null too, throw `"Invalid auction."`;
   - if the pair has made more than one non-pass call, return a pass ("penalty bidding not implemented");
   - if this engine has not bid yet, return an opening (6.3) or, failing that, a defence (6.4) against the current
     interjection;
   - otherwise return a pass.
4. Otherwise update the branches with partner's last call (6.5) and let them choose (6.8).

Step 3 means a player who has not bid yet tries the openings tree first even after the opponents opened. An opening
that is legal at that point (an overcall at the same or higher level) wins over a defence.

### 6.3 Opening

From the top-level nodes of "Otwarcia": not disabled, legal now, matching the hand. Sort by `Priority` ascending, then
`IsPreferred` first, then by bid ascending (cheapest first), and take the first. If there is one, it is marked
`IsFromSystem`, its `Explanation` becomes its `Condition`, and the engine starts its branch list with a single branch
headed by this node (only when the list is empty).

### 6.4 Defence

From the top-level nodes of "Obrona": not disabled, accepting the current interjection (a node without interjections
never matches here), legal, matching the hand, with the same sort as openings. If the winner has `GoToOpenings`, the
result is whatever 6.3 returns. Otherwise it is marked and explained like an opening and starts the branch list.

### 6.5 Branches

A `SystemBranch` holds a `Head` node (the last call of the pair that the tree explains), the hand, the auction, the seat
and a `GameForcing` flag. Several branches can exist at once because the same sequence of calls can lead to several
nodes (for example a call that appears in two places, or a continuation).

`UpdateBranches(partnerCall)`:

- with an empty list, the list becomes one branch per node returned by `GetSequenceHeads([partnerCall])`, i.e. partner's
  call looked up as if it were the first call of the auction;
- otherwise each branch is replaced by the result of its `UpdateBranch(partnerCall)`.

`UpdateBranch(partnerCall)`:

1. Build the sequence `Head.GetPath() + partnerCall` and look up its heads with `GetSequenceHeads`.
2. No heads: partner's call is not in the system here. Return one `ExtendedSystemBranch` (6.7) carrying that call.
3. Otherwise keep the heads that are among `Head.GetNextBids()` and return a copy of this branch for each, with `Head`
   set to it and `GameForcing` or-ed with the new head's flag.

### 6.6 One branch chooses (`SystemBranch.GetNextBid`)

1. Candidates: `FilterByInterjection(Head.GetNextBids(), auction.GetInterjection())`, then nodes that match the hand
   and `MatchesEntirePath` the hand.
2. If some candidates are legal: sort by `Priority`, then `IsPreferred` first, then nodes with a `Convention` first,
   then cheapest; mark the winner `IsFromSystem` and return it as a system response.
3. Nothing legal from the system, so the branch bids naturally. It builds the pair's combined hand:
   `Head.Evaluate()` (what partner has shown) combined with the real hand (`HandEvaluation.Combine`, 6.9).
4. If the sequence settled a denomination (`Head.GetDeclaredGameColor()` is not null), return `BidSettledColor`;
   when that is a pass, return the forced bid if there is one.
5. Else, if some candidates matched the hand but were illegal (the opponents took the room away): bid 2 in the
   combined best suit when `CanShowWeakColorSupport` holds and 2 of it is still available; otherwise the branch gives up
   (null).
6. Else, if `AssertClaimedContract` finds that the current game-level contract is wrong, return its replacement.
7. Else return `ClaimGame`, or when that is null `InviteToGame`.

Every natural result goes through `ToNaturalResponse`: when the natural call is one of the "confusing bids" (6.8) it
is replaced by a pass, because partner would read it as the system bid.

`BidSettledColor(combined, settled)`:

- `GoodToPlayColor(settled)`: bid game in it or pass (`SubmitGameOrPass`);
- else, if the current contract is in `settled`: double when the opponents proposed it, pass otherwise;
- else bid `settled` at the lowest level, with no limit.

`ClaimGame(combined)`:

- `CanClaimColorContract(color)`: double if the last submit is the opponents' and `CanDouble` allows it; otherwise
  clear `GameForcing`, pass if the last submit already makes game, else bid game in `color` (or higher if needed);
- `CanClaimNoTrumpContract()`: the same with NT;
- otherwise the forced bid.

`InviteToGame(combined)`:

- `ShouldInviteToNoTrumpGame()`: lowest NT with limit 2 (see quirk Q4);
- `ShouldInviteToColorGame(color)`: lowest in `color` with limit 3 for a major, 4 for a minor;
- otherwise the forced bid.

`AssertClaimedContract(combined)` only acts when `Head` makes game and there is a contract. It accepts the contract
when it is NT and `FitsNoTrump()`, or a suit and `GoodToPlayColor`. Otherwise it takes the suit with the most certain
length (`GetLowerColorBoundries` first entry). It accepts the contract when that is the same denomination, or when
the contract is NT and the suit has fewer than 9 certain cards. Otherwise it bids game in that suit or passes.

`GetForcedBid(combined)`:

- when `GameForcing`: if the auction is at game level, clear the flag and return null; otherwise clear the flag and
  bid `FindFit()` at the lowest level;
- when forced for one round (`Head.OneRoundForcing` and no current interjection): bid the longest suit of the real hand
  at the lowest level;
- otherwise null.

`MakeNextBid` applies the result: a system response moves `Head` to the chosen node and ors `GameForcing` with its flag,
keeping the same branch object; a natural response returns a new `ExtendedSystemBranch` around it.

### 6.7 Off-system branch (`ExtendedSystemBranch`)

Created when the pair leaves the tree, with the off-system call and the branch it left. It stores the call list
(`_offSystemBids`) and `_partnersHand = baseBranch.Head.Evaluate()`. `Result` is the last off-system call,
`OnlySystem` is false, and the one-round force never applies.

`GetNextBid`:

1. Combined hand: `_partnersHand.Combine(Hand)`.
2. If the last off-system call is an invitation, answer it. A call is an invitation when it is a submit that does not
   make game, or makes game while the previous call (the `Head`, or the previous off-system call) made game too.
   - NT invitation: game in NT if `FitsNoTrump()`, else game in a suit if `CanClaimColorContract`, else, when
     `ShouldInviteToColorGame`, the lowest bid in that suit with a limit of 3/4 (major/minor) for 25+ certain points, 3
     for 23+, 2 for 21+; else the forced bid.
   - Suit invitation: game in it if `GoodToPlayColor`, else 3NT if `CanClaimNoTrumpContract`, else lowest NT with
     limit 2 if `ShouldInviteToNoTrumpGame` (quirk Q4), else for 25+ certain points a different suit from
     `ShouldInviteToColorGame` at the lowest level, limit 3/4; else the forced bid.
3. Otherwise the forced bid.

### 6.8 All branches together (`SystemBranchHelper.GetNextBid`)

1. With no branches, the result is null and the list stays empty.
2. Confusing bids: every branch must have the same path (same calls and interjections), otherwise this throws. The
   legal children of that path (`BiddingSystem.GetNextBids`) are the confusing bids.
3. Every branch runs `MakeNextBid`. Branches that return null are dropped.
4. None left: the result is null (the engine passes) and the list becomes empty.
5. All remaining branches are system branches: all their heads must be the same call
   (`EqualsByColorAndValue`), otherwise throw `"Multiple tree branches possible: ..."`. The result is the first head,
   with `Explanation = Condition`.
6. All are off-system: the result is the cheapest of their calls.
7. Mixed: throw `"Some branches are system, some are natural: ..."`.

### 6.9 Combined hand evaluation (`Bidding/AI/Eval/HandEvaluation.cs`)

Ranges for points (default 0-40) and the four suits (default 0-13), plus nullable aces and kings.

- `Evaluate(BidNode)` narrows the ranges with the node's ranges and takes the node's aces and kings when given. Stops,
  figures and distribution are ignored.
- `OnOwnHand(hand)`: exact ranges from the real hand (`Points`, suit lengths, aces, kings).
- `Combine(ownHand)`: `OnOwnHand(ownHand)` combined with this evaluation (points capped at 40, suits at 13, see
  `NumberRange.Combine`). Aces and kings are added and capped at 4, and become null when partner's count is unknown.

In the rules below, `P` is the combined points range, `L(s)` the lower bound of suit `s`, and `best` is the first
entry of `GetLowerColorBoundries()`: suits sorted by lower bound descending, then upper bound descending, then suit
descending, with value `L(best)` (null as 0). Comparisons follow 2.5, so `P >= 24` means `P.Lower >= 24`.

| Predicate | True when |
|---|---|
| `GoodToPlayColor(s)`, major | `P >= 24 && L >= 8`, or `P >= 23 && L >= 9`, or `P >= 22 && L >= 10` |
| `GoodToPlayColor(s)`, minor | `P >= 27 && L >= 8`, or `P >= 25 && L >= 9`, or `P >= 24 && L >= 10` |
| `CanClaimColorContract` (suit = best) | false below 8 cards; true from 11; major: `P >= 24` with 8-9 cards, `P >= 23` with 10; minor: `P >= 27` with 8, `P >= 26` with 9, `P >= 25` with 10 |
| `ShouldInviteToColorGame` (suit = best) | false below 7; true from 10; major: 24/7, 23/8, 22/9; minor: 26/7, 25/8, 24/9 (points/cards) |
| `CanShowWeakColorSupport` (suit = best) | best has 7+ cards and `21 <= P.Lower <= 25` |
| `CanClaimNoTrumpContract` | not `P.Upper <= 25`, and (every suit `L >= 4` or `P >= 28`) |
| `ShouldInviteToNoTrumpGame` | not `P.Upper <= 23`, and every suit `L >= 3` |
| `FitsNoTrump` | no suit with a known lower bound below 4 |
| `FindFit(except)` | longest suit by lower bound (majors win ties), or NT when that suit's upper bound is at most 7, or at most 8 for a minor |

`GetContractScore(color)` computes a number that ends up in `SystemBranchResponse.Score` and is never read. Port it
only if you need it:

```
r = 1
if NT:   r /= 28 - min(27, P.Lower ?? 1); for each suit r /= 5 - min(4, L(suit) ?? 1)
if suit: r /= major ? 27 - 0.25 * min(26, P.Lower ?? 1) : 29 - 0.25 * min(28, P.Lower ?? 1)
         t = L(trump); t <= 6: r = 0; t == 7: r /= 10; t == 8: r /= 1.25
score = round(sqrt(1 / (1 - 0.95 * r) - 1), 4)
```

### 6.10 Explanations

System calls are explained by the node's `Condition`. Natural calls carry a Polish sentence from the code
("Inwit do gry BA.", and so on; the full list is in section 9 of the [contract](engine-contract.md)). Engine exceptions are
in English.

## 7. Around the engine

### 7.1 Bots-only auction (`Bidding/BotAuction.cs`)

`Run(system, hands, dealer, dealIndex)` seats four engines on one auction, lets them bid until the auction completes,
and returns the auction, the players and an error. It stops with `TooLongError` after 60 calls (`MaxBids`), and an
exception from an engine becomes the error message. `Contract()` returns null when there is an error. `SeatBots`
creates the four players without starting the auction (the server uses it for tables with humans).

### 7.2 Legality for humans (`Bidding/AuctionRules.cs`)

Stricter than `Bid.IsBidLegal`, and what the server checks before accepting a human call:

- a submit is legal from `GetLowestLegalValue(color)` up to 7;
- a double is legal when the last non-pass call is a submit made by an opponent of the seat on turn (odd distance);
- a redouble is legal when the last non-pass call is a double made by an opponent;
- `Describe(auction)` returns the lowest level per denomination (8 means none) and both flags, for the bidding box;
- `Same(a, b)` compares type, colour and level exactly.

### 7.3 Explaining a human's call (`Bidding/BidExplainer.cs`)

`Explain(system, auction, seat, bid)` runs after the call is in the auction. A pass gets "Pas.". Otherwise it takes
the pair's non-pass sequence, finds its heads with `GetSequenceHeads`, sets `IsFromSystem` to whether any were found,
and sets the explanation to the found nodes' descriptions joined with ` · ` (or a Polish "not in the system" text).
`DescribeNode` uses the condition plus `⟨convention⟩`, or the description when both are empty.

`Check(bid, matches, hand, advice, index)` returns a `BidWarning` when a human's submit was wrong for the hand: none of
the matched nodes matches the hand and the engine's own advice for that seat was a different call. Passes, doubles and
redoubles are never judged.

### 7.4 Random numbers (`Dealing/DealRandom.cs`)

Every deal in the application comes from this generator. The web client (`deals.ts`) and the mobile app
(`logic.dart`) implement it bit for bit, so a named seed gives the same deals everywhere. It must stay identical in
Rust.

```
hash(text):              h = 0x811c9dc5; for each UTF-16 code unit c: h = (h ^ c) * 0x01000193   (u32, wrapping)
from_seed(seed):         empty or null -> random u32 state; else state = hash(seed)
for_deal(seed, index):   blank or null -> random state; else state = hash(trim(seed)) ^ (u32)index
next_double():           state += 0x6d2b79f5
                         t = (state ^ (state >> 15)) * (1 | state)
                         t = (t + (t ^ (t >> 7)) * (61 | t)) ^ t
                         return (t ^ (t >> 14)) / 4294967296.0
next(max):               (int)(next_double() * max)
shuffle(items):          for i = len-1 down to 1: j = next(i + 1); swap(i, j)
```

All arithmetic is wrapping `u32`. Hash the UTF-16 code units (`str::encode_utf16` in Rust), not the bytes: "Łódź-42"
has to give the same state as in .NET and JavaScript.

### 7.5 Dealing without conditions (`Dealing/DealGenerator.cs`)

- The deck is built clubs to spades, two to ace within each suit (52 cards in that order). The shuffle depends on it.
- `Generate(count, seed)`: one generator for the whole batch; deal `i` has dealer `i % 4` (N, E, S, W), and its deck
  is shuffled and split into four runs of 13 cards for N, E, S, W.
- `Validate(hands)` returns an English message, or null when there are four different seats, 13 cards each and no
  card twice.

### 7.6 Dealing for a bid (`Dealing/PracticeDealer.cs`)

`Deal(random, target, seat)` gives `seat` a hand that matches the node `target`; without a target it is a plain shuffle
and split.

1. Enumerate every shape (spades, hearts, diamonds, clubs) allowed by the node's suit ranges (missing bounds are 0 and
   13) whose lengths sum to 13. Weight each shape by the product of `C(13, length)` over its suits, so a shape comes up as
   often as in real deals. No shape: return null.
2. Up to 3,000 attempts:
   - shuffle each suit separately, in the order clubs, diamonds, hearts, spades;
   - pick a shape by weight (`next_double() * total`, subtract weights until the value drops to 0 or below);
   - take the first `length` cards of each suit, in the order spades, hearts, diamonds, clubs;
   - if the hand does not match the node, try again;
   - otherwise put the remaining cards in the same suit order, shuffle them, and split them in runs of 13 among the
     other three seats in N, E, S, W order.
3. Return null after 3,000 failures (the node's ranges contradict each other).

### 7.7 Searching for a convention (`Dealing/ConventionDealer.cs`)

Finds a deal on which the bots use a convention (or a chosen opening or defence), rotated so that the human's seat is
the one who bids it (`PracticeRole.Opener`) or has to answer it (`Responder`).

- `Key(name)`: letters and digits of the name, lower case; conventions are matched by this key.
- `NodesOf(system, key)`: nodes with that convention key and no disabled node on their path.
- `Find(system, targets, opening, defence, role, random, seat)`: up to 20,000 attempts or 4 seconds.
  - Aims: with a chosen opening, deal for it at the dealer; with a chosen defence, deal for it at the seat after the
    dealer; otherwise, for each target, its top-level ancestor if that is an opening (at the dealer) or a practisable
    defence (at the seat after the dealer).
  - Each attempt: `dealer = next(4)`; take an aim when there are aims and either one was chosen or
    `next_double() < 0.75`, choosing it with `next(count)` (the `next_double` call is skipped when one was chosen);
    deal with `PracticeDealer`.
  - Bid the deal out with `BotAuction`. It must have no error, must start with the chosen opening (compared by object
    identity), and must contain the chosen defence. The target bidder is the seat of the first call, from the defence
    on, that is one of the target nodes (again by identity).
  - Rotate the deal so the focus seat lands on `seat`, bid it out again, and accept it only when the same target
    bidder comes out after rotation.

The engine returns the system's own node objects as calls, and the search recognises a target by object identity. In
Rust, a call should carry the id of the node it came from.

### 7.8 Scoring (`Scoring/BridgeScoring.cs`)

Duplicate scoring without honours.

- Trick value: 20 for minors, 30 for majors and NT. Contract points: NT `40 + 30 * (level - 1)`, a suit
  `level * trick value`, times 2 doubled or 4 redoubled.
- Made: contract points; plus 300/500 (non-vulnerable/vulnerable) when contract points reach 100, else 50; plus
  500/750 for a small slam or 1000/1500 for a grand slam; plus overtricks (trick value undoubled, 100/200 doubled,
  200/400 redoubled); plus 50 doubled or 100 redoubled.
- Down undoubled: 50 or 100 per trick. Down doubled, non-vulnerable: 100, 300, 500, then +300 per trick; vulnerable:
  200, then +300 per trick. Redoubled is twice doubled.
- `Score(level, denomination, tricks, vulnerable, doubling)` returns the made score or the negative penalty.

### 7.9 Double dummy (`DoubleDummy/`)

The C# code calls a prebuilt DDS 3.x library through P/Invoke. In Rust the same functions are called through FFI on
DDS compiled into the crate.

Native functions used: `dds_c_create_solvercontext`, `dds_c_destroy_solvercontext`, `dds_c_calc_dd_table`,
`CalcAllTablesX`, `DealerParBin`, `GetDDSInfo`, `ErrorMessage`. DDS orders suits spades first, so the C# mapping uses
`dds_suit = 3 - CardColor`.

`DoubleDummySolver` is safe to call from many threads. Each `Solve` rents a native solver context from a pool, and the
pool grows to as many contexts as calls run at once. Par calls are serialized with a lock, and so are batches
(`SolveAll`, which runs DDS's own worker threads). Nothing is loaded until the first call; `IsAvailable` and
`UnavailableReason` report a missing library, the wrong version or the wrong architecture. `DoubleDummyOptions`
configures it: `Enabled`, `LargeTranspositionTable`, `TranspositionTableMb` (32), `MaximumTranspositionTableMb`
(128), `MaxConcurrency` (0 means half the cores, clamped to 1-2), `CacheMinutes` and `CacheSize` (the cache itself is
in the server). `Key(hands)` is a fingerprint of the deal for caching.

`DoubleDummyTable`: tricks for 4 declarers by 5 denominations (♣ ♦ ♥ ♠ NT). Per pair, `Tricks` takes the better of
the two seats, `MakeableLevel = max(0, tricks - 6)`, and `BetterSeat` breaks ties towards the first seat of the pair.

`DoubleDummyAnalysis` (table, dealer, vulnerability, par score from North-South's side, par contracts) is pure
arithmetic over the table:

- `Cells(declarer, level, color)`: per cell, the level the tricks make (null under 7 tricks) and, for the defending
  side only, how many down it would go overcalling the final contract at the cheapest outranking level;
- `Played(...)`: tricks, undertricks and score of the contract that was played;
- `Best(pair)`: the pair's best outcome. That is its best making contract when it outranks the opponents' best,
  otherwise the cheapest doubled sacrifice that costs less than defending, otherwise defending (opponents credited with
  making exactly);
- `Difference(pair, declarer, level, color, doubling)`: what the auction cost the pair and why (`CouldHaveBid`,
  `Overbid`, `CouldHaveDoubled`, `ShouldNotHaveDoubled`), counting only alternatives that were really available.

`ContractSimulation.Run` deals many hands for a pair that meets a `HandEvaluation` (whole-deck shuffle with
rejection, up to 5,000,000 shuffles; deals in the seat order of `Pair.Seats()` then the opponents), solves them in a
batch, and counts for every declarer, level and denomination how often the contract makes, or goes down doubled for at
most `penaltyLimit`. Its seed is an integer used directly as the generator state.

## 8. Editor features

The generator and the validator are described in the [editor reference](editor-reference.md).

## 9. How the server uses the engine

The server does not use Model. Everything goes through the interfaces of `Cdb.EngineStructure` (namespace `Cdb.Engine`), which is
the surface the Rust engine offers:

| Interface | What it does |
|---|---|
| `IEngineHost` | one per process: loads systems, creates engines, owns the DDS pool, describes auctions and hands, scores, analyses |
| `IBiddingSystem` | a loaded, immutable system: dump, lookups of openings, defences and conventions |
| `IBiddingEngine` | stateless bidding with one system: next call, whole auction, meaning and check of a call, practice deals |
| `ISystemEditor` | the generator and the validator, called from `BiddingSystemsController` |

The storage of trees (`BiddingSystemStore`, `BiddingSystemMapper`, `BidNodeRecord`) and the seed files (`DatabaseInitializer`,
`SeedExporter`, `LegacyDatabaseUpgrader`) use the document types of `Cdb.Engine.Documents`, which are plain data. `EngineProvider` turns a stored tree into an engine and keeps it for five
minutes after its last use.

`ContractSimulation` has no caller.

## 10. Quirks to reproduce

Each item is how the current code behaves, and most look unintended. The port reproduces all of them, because the only
proof that it is right is that it gives the same auctions as C#. They are fixed afterwards, in Rust only. Tests in
`Cdb.Engine.Tests/Engine/QuirkTests.cs` hold every item in place, numbered the same way.

- Q1. `Bid.IsBidLegal` compares the colour with the last non-pass call instead of the last submit. After 1♥ X, any
  1-level suit counts as legal for the engine, and `Auction.Submit` accepts it.
- Q2. `Bid.IsBidLegal` lets a player double partner's bid and redouble any double, and allows a double or redouble as
  the first call. Humans are protected by `AuctionRules`; bots are not.
- Q3. `Auction.GetCurrentContractColor(out proposedBy)` loops over the whole history without stopping, so it returns
  the colour of the first submit of the auction, and `proposedBy` is computed from that first submit. `BidSettledColor`
  relies on it when deciding whether to double.
- Q4. `SubmitLowest` with a limit returns a pass, never null. `InviteToGame` and `ResponseColorInvite` check the NT
  invitation for null so they can fall through to a suit invitation when 2NT is out of reach. It is never null, so
  they return a pass instead.
- Q5. `SubmitLowest` without a limit, `SubmitWithRaise` and `SubmitLowestLegalGameOrDouble` can produce a level above
  7, which makes `Get()` throw "illegal bid". `BotAuction` turns that into an error.
- Q6. When `UpdateBranch` creates an `ExtendedSystemBranch` because partner left the system, `Head` is the engine's own
  last node, so `_partnersHand = Head.Evaluate()` is what this player showed, not partner.
- Q7. An `ExtendedSystemBranch` keeps only the newest off-system call: making another natural call builds a new branch
  from the old system part with a one-element list. The two-call invitation rule never sees a second call. Its
  `UpdateBranch` also matches partner's next call against the children of the old system `Head`, so the pair can
  silently re-enter the tree with its own natural call skipped.
- Q8. When every branch dies, the list is empty, and the next partner call is looked up from the roots as if it were
  the first call of the auction (6.5).
- Q9. The engine marks tree nodes (`IsFromSystem`, `Explanation`) and returns them as its calls. The tree is shared by
  every engine using the system, so this is a write to shared data on every system call. It is harmless today because
  the values written are the same each time, but it is a data race between tables.
- Q10. `GoodToPlayColor(BidColor)` converts to a suit and throws for NT. A node with `OutputGameColor = NoTrump` makes
  `BidSettledColor` throw.
- Q11. `ColorDistribution` is never checked. `HandEvaluation` ignores stops and figures.
- Q12. When partner's last call was a pass, the engine ignores the branches it built. With two or more non-pass calls
  by the pair it always passes (no penalty doubles, no balancing). With one, it passes unless it has not bid itself,
  in which case it tries an opening or a defence.
- Q13. `BidNode.Evaluate()` sorts the player's nodes by bid, not by path order. Ranges do not care, but the last
  non-null `Aces` or `Kings` wins, and a double or redouble node sorts before every submit, so its counts are
  overwritten by any submit of the same player.
- Q14. `Bid.Equals` treats a missing level on the other side as "any level". Tree lookups rely on it for passes and
  doubles.
- Q15. `CanClaimNoTrumpContract` rejects a hand only when the upper bound of the points is at most 25. Opposite a bid
  with no upper bound ("12+") four cards in every suit are enough, so a hand with no high cards bids 3NT.
- Q16. `GoToOpenings` cannot lead to an opening. The engine tries a defence only after the openings gave nothing, so a
  defence with this flag repeats the same failed search and the engine passes, even when another defence matches.
- Q17. `GetSequenceHeads` searches openings and defences together. An enabled defence without interjections is therefore
  read as a second meaning of partner's opening, and most answers then end in an exception. `WJ Jassem` has five such
  defences (1♣ to 1NT, "Odzywka przeciwników."), all switched off.
- Q18. When two branches choose the same node, which happens when two meanings of partner's bid continue in the same place
  of the tree, `SystemBranchHelper` adds the node twice to a dictionary and fails with `An item with the same key has already
  been added. Key: 1♢`. They agree, so nothing should be wrong. No auction of the seed systems runs into it.

## 11. Notes for the Rust port

The task, the decisions already made and the order of work are in [../AGENTS.md](../AGENTS.md). What the crate has to offer is in the
[engine contract](engine-contract.md).

### 11.1 Data model suggestions

- Store the tree as a flat `Vec<Node>` with indices for parent, children and continuation, built once at load time. There
  are no reference cycles, and the identity of a node is its index.
- The engine's answer is a separate struct with the call, `node: Option<Uuid>` and the explanation. It replaces returning tree
  nodes (Q9) and keeps the identity that `ConventionDealer` needs (7.7).
- `NumberRange` becomes a struct with two `Option<i32>` bounds and named methods (`surely_at_least`, `surely_at_most`) in place of
  operator overloads, because the C# operators do not mean ordinary comparison (2.5). Do not narrow the type to `u8`: the
  validator reports bounds outside the domain, so it has to be able to read them.
- The state of a seat (branches, own calls) is a plain value that lives as long as one request. `SystemBranch` and
  `ExtendedSystemBranch` fit one struct with an optional off-system call.

### 11.2 How the C# engine became stateless

`BidEngine` still keeps state between calls. `BiddingEngine.NextCall` in `Cdb.EngineLegacy` rebuilds that state for every request by
replaying the auction (6.1), and tests show that both give the same calls in 1,000 auctions. Port both: the state machine as
a value, and the replay around it.

### 11.3 Proving that the port is right

`Cdb.Engine.Tests` pins the C# behaviour: unit tests, scenarios on small systems, the quirks of section 10, and the auctions of
500 deals for each frozen seed system.

- `Systems/*.json.gz` are the frozen systems, and `Snapshots/*.txt` the auctions. `Cdb.Engine/tests` has copies of both for the Rust tests. The deals come from
  `generate_deals(500, "snapshot")`.
- A snapshot line is `number|dealer|calls|contract`. A call is written `1C`, `3NT`, `p`, `X` or `XX`. A call from the system is followed by
  a colon and the first eight characters of its node id. The contract is `S 4H X`, or `passed out`. A failed auction ends with `! `
  and the error up to its first colon.
- Compare whole lines and report the first call that differs, together with the four hands.

### 11.4 C# to Rust mapping

The module layout of the crate (`Cdb.Engine/src`) follows this table. The modules `editor`, `host` and `engine::replay` do not
exist yet.

| Rust module | C# source |
|---|---|
| `cards` | `Enums/CardColor`, `CardValue`, `Card.cs`, `Hand.cs` |
| `seats` | `Enums/PlayerPosition`, `Pair`, `Vulnerability`, seat helpers of `Helpers/BiddingHelper.cs`, `Helpers/BoardHelper.cs` |
| `bidding::call` | `Enums/BidType`, `BidColor`, `Bidding/Bids/Bid.cs`, `InterruptedBid.cs` |
| `bidding::auction` | `Bidding/Auction.cs`, `Bidding/Contract.cs` |
| `bidding::rules` | `Bidding/AuctionRules.cs` |
| `bidding::explain` | `Bidding/BidExplainer.cs` |
| `system::range` | `Bidding/NumberRange.cs` |
| `system::tree` | `Bidding/Bids/BidNode.cs`, `Root.cs`, `Bidding/AI/BiddingSystem.cs` |
| `system::json` | `Bidding/AI/BiddingSystemJson.cs`, `Bidding/Bids/FigureRequirementsJsonConverter.cs` |
| `engine` | `Bidding/AI/Engine/BidEngine.cs` |
| `engine::branch` | `SystemBranch.cs`, `ExtendedSystemBranch.cs`, `SystemBranchHelper.cs`, `SystemBranchResponse.cs` |
| `engine::evaluation` | `Bidding/AI/Eval/HandEvaluation.cs` |
| `engine::bot_auction` | `Bidding/BotAuction.cs` |
| `dealing::random` | `Dealing/DealRandom.cs` |
| `dealing::generator` | `Dealing/DealGenerator.cs` |
| `dealing::practice` | `Dealing/PracticeDealer.cs` |
| `dealing::convention` | `Dealing/ConventionDealer.cs` |
| `scoring` | `Scoring/BridgeScoring.cs` |
| `dds` | `DoubleDummy/` |
| `editor::generator` | `Bidding/Generator/SystemGenerator.cs`, `SystemRule.cs` |
| `editor::validator` | `Bidding/Validation/TreeValidator.cs`, `ValidationIssue.cs`, `RangeRepair.cs`, `Constraints/` |
| `editor::condition` | `Bidding/Validation/ConditionReader.cs` |
| `host` | `Cdb.EngineLegacy/EngineHost.cs`, `WorkQueue.cs`, `AnalysisMapping.cs` |
| `engine::replay` | `Cdb.EngineLegacy/BiddingEngine.cs`, `PracticeDealing.cs` |
| `error` | `Cdb.EngineStructure/EngineException.cs` |
| `ffi` | new, the C ABI of the contract |

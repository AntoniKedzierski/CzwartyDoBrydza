# Editor reference: generator and validator

Two features of the system editor belong to the engine: building a system tree from rules, and checking a tree for
contradictions. The sources are `Model/Bidding/Generator` and `Model/Bidding/Validation`. Paths below are relative to `Model/Bidding`.

The server calls the Rust port of them through `ISystemEditor`, from `BiddingSystemsController`: `POST /api/bidding-systems/generate` and `/validate`.

## 1. Rules (`Generator/SystemRule.cs`)

A system document may carry the list of rules it was generated from, in `generator`.

| Field | Meaning |
|---|---|
| `ruleId` | GUID, part of the identity of every bid the rule creates |
| `section` | `Opening`, `Response`, `Defence`, `InterjectedResponse` |
| `priority` | 0 first |
| `after` | the bid the rule answers: partner's in responses, the opponents' in defences |
| `afterDefence` | the response is to partner's defence, not to an opening |
| `interjection` | the opponents' call, for `InterjectedResponse` |
| `bid` | the pattern of the bid itself |
| `pointsRange`, `bidSuitRange`, `partnerSuitRange`, `opponentSuitRange`, `otherSuitsRange` | conditions |
| `opponentStops` | stops in the opponents' suit |
| `higherFirst` | with several matching suits prefer the higher |
| `oneRoundForcing`, `gameForcing`, `signOff` | copied to the bid |
| `settlesColor` | the bid settles the color, copied to `outputGameColor` |
| `condition` | the text of the bid; `{kolor}` is replaced with the name of the bid's suit |

A bid pattern has `kind` (`Suit`, `NoTrump`, `Raise`, `Double`, `Redouble`), `level`, `suits` (`Any`, `Majors`, `Minors` or one suit) and
`jump`.

## 2. Generating (`SystemGenerator.Generate`)

The tree has two levels: openings or defences, and the responses to them. Later bids are natural.

**Contexts.** `Candidates(last, withDouble)` lists the opponents' calls worth considering: levels 1 to 3, clubs to no trump in
each, those that are high enough over `last`, and a double at the end when asked for. `Lowest(last, color)` is 1 without a last bid,
the level of `last` when `color` ranks above it, and one more otherwise.

**Order of work.**

1. Sort the rules by priority. The sort is stable.
2. Openings: expand every `Opening` rule with no context. Give each node its responses.
3. Defences: for every candidate opening of the opponents, expand the `Defence` rules whose `after` matches it. The parent id
   for the identity is `Id(opening)`, partner is absent, the last bid, the opponents' bid and the previous call are the opening.
   Give each node its responses.
4. The roots are "Otwarcia" with the sorted openings and "Obrona" with the compacted, then sorted, defences.

**Responses** to a partner's bid, for the rules with the right `afterDefence` and a matching `after`:

- plain: the `Response` rules, with the partner's bid as the last bid (or the opponents' opening when partner doubled);
- interjected: for every candidate over the last bid, with a double when partner made a bid, the `InterjectedResponse` rules whose
  `interjection` matches. When the interjection is a bid, it becomes both the last bid and the opponents' bid. Partner's context
  otherwise stays;
- the result is the compacted interjected nodes followed by the plain ones, sorted.

**Matching a pattern** against a call: no pattern matches everything. `Suit` needs a suit bid in the set, and the level when given.
`NoTrump` needs a no-trump bid, and the level when given. `Double` and `Redouble` need that call. `Raise` matches nothing.

**Expanding a pattern** into bids:

- `Suit`: the suits clubs to spades that are in the set and are neither partner's nor the opponents'. The level is the given one,
  or the lowest possible, plus one for a jump. A bid is made when the level is at most 7 and, for a jump, above the lowest,
  otherwise equal to it. A rule with a fixed level and no jump is therefore silent where that level is not the lowest.
- `NoTrump`: the given level or the lowest, when it is legal.
- `Raise`: partner's suit at the given level, or at game (4 in a major, 5 in a minor), when it is legal.
- `Double` when the previous call is a bid, `Redouble` when it is a double.

**The node.**

- `nodeId`: see below. `openerBid` is true on the first level and false on the second.
- `priority` is `rule.priority * 10`, plus `4 - color` when `higherFirst` is set and the bid is in a suit (`color` numbered from clubs 1).
- `interjections` holds the one interjection of the context, or nothing.
- The range of each suit is the first that is given of: `bidSuitRange` for the bid's suit, `partnerSuitRange` for partner's,
  `opponentSuitRange` for the opponents', and then `otherSuitsRange`. A range with neither bound counts as absent only at the
  moment it is copied to the node. An empty `bidSuitRange` therefore still hides `otherSuitsRange`.
- `opponentStops` goes to the opponents' suit.

**The identity.** `nodeId` is the MD5 of a UTF-8 text, read as a .NET GUID (`Uuid::from_bytes_le`). The text joins with `|`: the parent
id, the rule id, the bid and the interjection. Ids are written in lower case with hyphens, calls with their labels, and an absent
interjection is empty. For the opponents' opening the text is its label alone.

```
00000000-0000-0000-0000-000000000000|00000000-0000-0000-0000-000000000004|1♣|
gives 347877f0-e5ac-3836-50d1-23d4b9510d33
```

This example is the 1♣ opening of `Naturalny.json`. The ids have to stay the same, because hand-made changes are recognised by
them.

**The condition text.** A rule's own text wins, with `{kolor}` replaced by `trefli`, `kar`, `kierów` or `pików`, or by nothing when the bid has
no suit. Otherwise these parts are joined with a comma and a space, the first letter is capitalised, and a full stop is added:

1. points: `<range> PC`;
2. suits: `brak piątki` when all four suits have an upper bound of 4 and a lower bound of 0 or none; otherwise the given ranges from
   spades to clubs, as `<range> pików`;
3. stops: `bez zatrzymania w <suit>` for zero, otherwise `zatrzymanie w <suit>`, with `treflach`, `karach`, `kierach`, `pikach`;
4. `forsujące do końcówki`, or else `forsujące`;
5. `do gry` for a sign-off.

A range is written `5+`, `dokładnie 4` or `0-4`; a missing lower bound is 0. No parts give an empty text.

**Compacting.** Nodes that differ only in their interjection, including everything under them, become one node. The first keeps its
place and id, and receives the interjections of the others in order.

**Sorting.** Nodes with interjections first, then by bid (`Bid.CompareTo`), then by priority. The sort is stable.

## 3. Generating again (`SystemGenerator.Regenerate`)

`Regenerate(current, rules)` builds a tree from new rules and keeps what the author changed by hand. It compares three trees by node
id, within the two generated roots: `previous`, generated from the rules stored in the document; `own`, the document; and `next`,
generated from the new rules.

- The user changed a bid when it is in `previous` and is missing from `own` or has a different content.
- The rules changed a bid when it is in only one of `previous` and `next`, or its content differs between them.
- The content is every field except the id, the children, `aiSource`, `realizedGoal`, `isFromSystem`, `explanation` and the single `interjection`. Interjections
  are compared by their labels, in any order. An empty range equals an absent one, and stops are compared by value, so `1.0` equals `1`.

The new tree is `next`, with these exceptions, applied recursively:

- a bid the user changed and the rules did not is taken from `own`, or left out when the user deleted it;
- bids the user added (ids that are not in `previous`) are appended after the generated ones under the same parent, with all their
  children. The search for them does not go below an added bid.

Conflicts are bids that both sides changed, where the rules win, in the order of `previous`. After them come added bids whose
parent is gone. Each has the node id and a path of labels joined with spaces, with interjections before the bid in parentheses,
separated by `/`. The path comes from the tree the bid was found in.

Other roots of the document are appended unchanged. The result carries the new rules in `generator`.

## 4. Validating (`Validation/TreeValidator.cs`)

`Validate(system)` walks every root from top to bottom and returns a list of issues, all of severity `Error`. It carries what each
partner has shown so far, as ranges of points (0 to 40) and of the four suits (0 to 13). A player is told by `openerBid`.

For each bid, in this order:

1. **Alternation.** A bid of the same player as its parent is an issue.
2. **Ranges.** For points, clubs, diamonds, hearts and spades: a lower bound above the upper one, a lower bound outside the domain, an
   upper bound outside the domain. Each is a separate issue.
3. **Points.** Intersect the points with what the player has shown. An empty result is an issue and ends this branch.
4. **Points in the text.** Compare the points written in `condition` with the result of step 3 (below).
5. **Suits.** Intersect the suits, clubs to spades. The first empty result is an issue and ends this branch.
6. **Suits in the text** (below).
7. **Hand.** For the opener, then the responder: minimum lengths that add up to more than 13 are an issue and end the branch.
8. **Pair, points.** Minimum points above 40 in total are an issue and end the branch.
9. **Pair, suits.** For each suit, minimum lengths above 13 in total are an issue and end the branch.
10. The children, with the narrowed ranges.

Disabled bids are checked like any other. Continuations are not followed.

**Points in the text.** The first pattern that matches decides, in this order: `N-M PC` anywhere (with a hyphen or either dash),
`poniżej N PC` at the start (at most N), `powyżej N PC` at the start (at least N), `N+ PC` at the very start. Letter case does not matter.
A bound that is written and differs from the known one is an issue. When it is tighter than what is known, the ranges are behind
the text, and the issue carries a `repair` (`pointsRange`, `lower` or `upper`, the value). When it is looser, the text overstates,
and the issue carries a `conditionRepair`: the text with the matched part replaced by the known range (`12-14 PC`, `12+ PC` or
`Poniżej 9 PC`), or nothing when that changes nothing.

**Suits in the text** (`ConditionReader.cs`). The text is split at commas and each part is searched, ignoring case, for:

- `<n>+ <suit>`: at least n;
- `brak <n> <suit>`: at most n - 1;
- `dokładnie <n> <suit>` (also spelled with `l`): exactly n.

A suit is known by its first two letters: `tr` clubs, `ka` diamonds unless followed by `rt` (as in "kart"), `ki` hearts, `pi` spades. Bounds from
several parts are merged: a floor keeps the ceiling and the other way round, "exactly" replaces both. Within a part, all floors are
read first, then ceilings, then exact values. Only a text that promises more than the ranges is an issue, and it always carries
a `repair` for the suit's range.

**An issue** has `severity`, `message` (Polish), `path`, `nodeId`, `conventionContext`, `repair` (`field`, `bound`, `value`) and `conditionRepair`. The
path is the name of the root and the bids, joined with ` > `. Here the suits are the filled symbols `♣ ♦ ♥ ♠`, unlike the labels
elsewhere. An unnamed root is `<root>`. The convention context lists the conventions from the top down to this bid as `<bid>: <name>`,
joined with ` | `. The messages are in the source; copy them exactly.

## 5. Tests

The behaviour is pinned in `Cdb.Engine.Tests/Editor`, and for Rust in the tests of `editor::generator` and `editor::validator`:

- `TreeValidatorTests`: one small tree for each kind of issue and each text pattern, and the issues of both frozen systems in
  `Snapshots/<system> issues.txt`. `Naturalny` has none and `WJ Jassem` has 13. A line is `path | node id | conventions | message | range
  repair | text repair`.
- `SystemGeneratorTests`: patterns, contexts, compacting, ranges, texts, ids, and the tree generated from the rules of `Naturalny` in
  `Snapshots/Naturalny generated.txt`. The stored system differs from that tree, because the author has changed it by hand.
- `SystemRegenerationTests`: changed, deleted and added bids, with rules that leave them alone and rules that change them. Generating
  again over the stored `Naturalny` with its own rules gives it back unchanged, except that four stops written `1.0` become `1`.

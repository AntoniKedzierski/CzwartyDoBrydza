using Cdb.Engine;
using Cdb.Server.Contracts;

namespace Cdb.Server.Services;

/// <summary>
/// Three people and a bot playing with real cards. The table knows the hands because everybody enters his own, runs the auction, says who
/// changes places with the bot, and keeps the score.
/// </summary>
/// <remarks>
/// A command answers null when it was carried out, and otherwise what to tell the player who gave it. The auction is replayed from the calls of
/// the people, as at the other tables.
/// </remarks>
public sealed class TrioSession {

    public const int People = 3;

    public const int MaxRounds = 60;

    /// <summary>The place of the bot among the players.</summary>
    private const int Bot = People;

    private const string WrongMoment = "Teraz nie można tego zrobić.";
    private const string HostOnly = "To może zrobić tylko osoba, która założyła stół.";


    private sealed class Player(Guid id, string name) {
        public Guid Id { get; } = id;
        public string Name { get; } = name;
        public Guid? SystemId { get; set; }
        public IBiddingEngine? Engine { get; set; }
        public bool Ready { get; set; }
    }


    private sealed class PlayedBoard(int index, int[] seats) {
        public int Index { get; } = index;

        /// <summary>Who bids from each seat.</summary>
        public int[] Seats { get; } = seats;

        public Hand?[] Hands { get; } = new Hand?[People];
        public string?[] Problems { get; } = new string?[People];

        /// <summary>Set once all the cards are in and agree.</summary>
        public Deal? Deal { get; set; }

        public List<PracticeStoredBid> Bids { get; } = [];
        public TableReplay? Replay { get; set; }
        public TrioPlay? Play { get; set; }
        public int? Tricks { get; set; }
        public TrioResult? Result { get; set; }

        public PlayerPosition SeatOf(int player) => (PlayerPosition)Array.IndexOf(Seats, player);
        public PlayerPosition Dealer => Board.DealerOf(Index);
        public Vulnerability Vulnerability => Board.TournamentVulnerabilityOf(Index);
    }


    private readonly Lock _gate = new();
    private readonly IEngineHost _host;
    private readonly List<Player> _players = [];
    private readonly List<TrioRound> _history = [];

    /// <summary>In whose company the bot plays, deal after deal.</summary>
    private readonly int[] _order = [0, 1, 2];

    private int _rounds;
    private int _version;
    private PlayedBoard? _board;


    public TrioSession(IEngineHost host, Guid hostId, string hostName, int rounds) {
        _host = host;
        _rounds = rounds;
        HostId = hostId;
        _players.Add(new Player(hostId, hostName));
    }


    public Guid Id { get; } = Guid.NewGuid();

    public Guid HostId { get; }

    public int Rounds => _rounds;

    public bool InLobby => _board == null;

    /// <summary>Nothing is left to play, so whoever leaves now takes nothing away from the others.</summary>
    public bool IsOver {
        get {
            lock (_gate) {
                return _board?.Result != null && _board.Index + 1 >= _rounds;
            }
        }
    }

    public DateTimeOffset LastUsed { get; private set; } = DateTimeOffset.UtcNow;

    public IReadOnlyList<Guid> Members {
        get {
            lock (_gate) {
                return [.. _players.Select(player => player.Id)];
            }
        }
    }


    // --- The lobby ---

    public string? Join(Guid userId, string name) {
        lock (_gate) {
            if (!InLobby || _players.Count >= People) {
                return "Przy tym stole nie ma już wolnego miejsca.";
            }

            _players.Add(new Player(userId, name));
            return null;
        }
    }


    public void LeaveLobby(Guid userId) {
        lock (_gate) {
            if (InLobby) {
                _players.RemoveAll(player => player.Id == userId);
            }
        }
    }


    public string? SetRounds(Guid userId, int rounds) {
        lock (_gate) {
            if (userId != HostId) {
                return HostOnly;
            }

            if (!InLobby || rounds is < 1 or > MaxRounds) {
                return WrongMoment;
            }

            // Everybody agreed to another length of the game.
            _rounds = rounds;
            _players.ForEach(player => player.Ready = false);
            return null;
        }
    }


    public string? ChooseSystem(Guid userId, Guid systemId, IBiddingEngine engine) {
        return Act(userId, player => {
            if (!InLobby) {
                return WrongMoment;
            }

            (_players[player].SystemId, _players[player].Engine, _players[player].Ready) = (systemId, engine, false);
            return null;
        });
    }


    /// <summary>The game starts with the last of three who is ready.</summary>
    public string? SetReady(Guid userId, bool ready) {
        return Act(userId, player => {
            if (!InLobby) {
                return WrongMoment;
            }

            if (ready && _players[player].Engine == null) {
                return "Najpierw wybierz system, którym będzie licytował bot.";
            }

            _players[player].Ready = ready;
            if (_players.Count == People && _players.All(each => each.Ready)) {
                Random.Shared.Shuffle(_order);
                int[] seats = [Bot, _order[1], _order[0], _order[2]];
                var turn = Random.Shared.Next(4);
                StartEntering(new PlayedBoard(0, [.. seats.Select((_, seat) => seats[(seat + turn) % 4])]));
            }

            return null;
        });
    }


    // --- The deal ---

    public string? EnterCards(Guid userId, Hand hand) {
        return Act(userId, player => {
            if (_board is not { Deal: null } board) {
                return WrongMoment;
            }

            board.Hands[player] = hand;
            board.Problems[player] = null;
            _players[player].Ready = true;

            if (_players.All(each => each.Ready)) {
                Assemble(board);
            }

            return null;
        });
    }


    /// <summary>Takes his cards back to correct them, as long as the others are still entering theirs.</summary>
    public string? ReopenCards(Guid userId) {
        return Act(userId, player => {
            if (_board is not { Deal: null }) {
                return WrongMoment;
            }

            _players[player].Ready = false;
            return null;
        });
    }


    /// <summary>Goes back to entering the cards of this deal, because they were entered wrong or dealt anew.</summary>
    public string? RestartDeal(Guid userId) {
        lock (_gate) {
            if (userId != HostId) {
                return HostOnly;
            }

            if (_board is not { Result: null } board) {
                return WrongMoment;
            }

            var again = new PlayedBoard(board.Index, board.Seats);
            board.Hands.CopyTo(again.Hands, 0);
            StartEntering(again);
            return null;
        }
    }


    public string? Bid(Guid userId, PracticeStoredBid bid) {
        return Act(userId, player => {
            if (_board is not { Deal: not null } board || Replay(board) is not { Finished: false } replay || replay.Waiting != board.SeatOf(player)) {
                return "To nie jest teraz twoja kolej.";
            }

            if (!replay.Allows(bid)) {
                return "Ta odzywka jest nielegalna w tym miejscu licytacji.";
            }

            board.Bids.Add(bid);
            board.Replay = null;
            board.Play = PlanPlay(board, Replay(board));
            return null;
        });
    }


    /// <summary>The declarer says how many tricks were taken. He may correct himself until the next deal.</summary>
    public string? EnterTricks(Guid userId, int tricks) {
        return Act(userId, player => {
            if (_board?.Play is not TrioPlay play || tricks is < 0 or > 13) {
                return WrongMoment;
            }

            if (play.Players[(int)play.Declarer] != player) {
                return "Liczbę lew wpisuje rozgrywający.";
            }

            _board.Tricks = tricks;
            return null;
        });
    }


    /// <summary>
    /// Works out the points, once it is known how the deal ended. Solving takes a while, so it is done outside of the lock and dropped when
    /// something has changed in the meantime.
    /// </summary>
    public async Task ScoreAsync(IDoubleDummySolver solver) {
        PlayedBoard board;
        TableReplay replay;
        int? tricks;

        lock (_gate) {
            if (_board is not { Deal: not null } current || Replay(current) is not { Finished: true, Error: null } finished) {
                return;
            }

            if (finished.Status.Contract != null && current.Tricks == null) {
                return;
            }

            (board, replay, tricks) = (current, finished, current.Tricks);
        }

        var analysis = await solver.AnalyseAsync(board.Deal!, board.Vulnerability, replay.Status.Contract, CancellationToken.None);

        lock (_gate) {
            if (_board != board || board.Tricks != tricks) {
                return;
            }

            board.Result = Score(board, replay, analysis);
            var points = board.Result.Points.Select(each => each.Auction + each.Play).ToArray();

            _history.RemoveAll(round => round.Number == board.Index + 1);
            _history.Add(new TrioRound(board.Index + 1, board.Result.Deal.Contract, tricks, points));
        }
    }


    public string? NextDeal(Guid userId) {
        lock (_gate) {
            if (userId != HostId) {
                return HostOnly;
            }

            if (_board is not { Result: not null } board || board.Index + 1 >= _rounds) {
                return WrongMoment;
            }

            StartEntering(new PlayedBoard(board.Index + 1, SeatsAfter(board)));
            return null;
        }
    }


    // --- What the players see ---

    public TrioState? StateFor(Guid userId, IReadOnlyList<TrioInvitation> invited, Func<Guid, bool> isConnected) {
        lock (_gate) {
            var you = _players.FindIndex(player => player.Id == userId);
            if (you < 0) {
                return null;
            }

            var totals = Enumerable.Range(0, People + 1).Select(player => _history.Sum(round => round.Points[player])).ToArray();
            var players = _players.Select((player, index) => new TrioPlayer(
                player.Id,
                player.Name,
                player.Id == HostId,
                isConnected(player.Id),
                player.Ready,
                player.SystemId,
                player.Engine?.System.Name,
                totals[index])).ToList();

            if (_board != null) {
                players.Add(new TrioPlayer(null, "Bot", false, true, true, null, null, totals[Bot]));
            }

            return new TrioState(Id, ++_version, Phase(), _rounds, you, players, invited, _board == null ? null : Describe(_board, you), [.. _history]);
        }
    }


    private TrioPhase Phase() => _board switch {
        null => TrioPhase.Lobby,
        { Deal: null } => TrioPhase.Cards,
        { Result: not null } => TrioPhase.Result,
        { Play: not null } => TrioPhase.Play,
        _ => TrioPhase.Auction
    };


    private TrioDeal Describe(PlayedBoard board, int you) {
        var replay = board.Deal == null ? null : Replay(board);

        // The one who took the place of the bot plays its cards now.
        var seat = board.Play is TrioPlay play ? (PlayerPosition)play.Players.ToList().IndexOf(you) : board.SeatOf(you);
        var hand = board.Deal == null ? board.Hands[you] : board.Deal[seat];

        return new TrioDeal(
            board.Index + 1,
            board.Dealer,
            board.Vulnerability,
            board.Seats,
            hand == null ? null : AuctionMapping.MapHand(_host, seat, hand.Value),
            board.Problems[you],
            replay == null ? [] : [.. replay.Bidding.Select(bid => Disclosed(board, bid))],
            replay?.Waiting,
            replay == null ? null : AuctionMapping.Map(replay.Status.Legal),
            replay?.Error,
            board.Play,
            board.Result);
    }


    /// <summary>The engine reads every call with the system of the bot. For a pair of people that would be made up.</summary>
    private static SimulationBid Disclosed(PlayedBoard board, SimulationBid bid) {
        return PairOf(bid.Bidder) == PairOf(board.SeatOf(Bot)) ? bid : bid with { Explanation = "Ustalenia dwojga graczy. Zapytaj przy stole.", IsFromSystem = false };
    }


    // --- The rules ---

    private string? Act(Guid userId, Func<int, string?> action) {
        lock (_gate) {
            var player = _players.FindIndex(each => each.Id == userId);
            LastUsed = DateTimeOffset.UtcNow;
            return player < 0 ? "Nie siedzisz przy tym stole." : action(player);
        }
    }


    private void StartEntering(PlayedBoard board) {
        _board = board;
        _players.ForEach(player => player.Ready = false);
    }


    /// <summary>The bot holds what nobody else does. Cards entered twice send everybody who has them back to look again.</summary>
    private void Assemble(PlayedBoard board) {
        for (var player = 0; player < People; player++) {
            var others = Enumerable.Range(0, People).Where(other => other != player).Aggregate(0UL, (bits, other) => bits | board.Hands[other]!.Value.Bits);
            var repeated = board.Hands[player]!.Value.Cards.Where(card => (others >> card.Index & 1) == 1).ToList();

            if (repeated.Count > 0) {
                board.Problems[player] = $"Te karty wpisał też ktoś inny: {string.Join(", ", repeated)}. Sprawdź swoją rękę.";
                _players[player].Ready = false;
            }
        }

        if (_players.Any(player => !player.Ready)) {
            return;
        }

        var rest = ((1UL << 52) - 1) & ~board.Hands.Aggregate(0UL, (bits, hand) => bits | hand!.Value.Bits);
        Hand At(PlayerPosition seat) => board.Seats[(int)seat] == Bot ? new Hand(rest) : board.Hands[board.Seats[(int)seat]]!.Value;
        board.Deal = new Deal(board.Dealer, At(PlayerPosition.North), At(PlayerPosition.East), At(PlayerPosition.South), At(PlayerPosition.West));
    }


    /// <summary>The bot bids with the system its partner of this deal has chosen for it.</summary>
    private IBiddingEngine EngineOf(PlayedBoard board) => _players[board.Seats[(int)PartnerOf(board.SeatOf(Bot))]].Engine!;


    private TableReplay Replay(PlayedBoard board) {
        var people = Enum.GetValues<PlayerPosition>().Where(seat => board.Seats[(int)seat] != Bot).ToArray();
        return board.Replay ??= TableEngine.Replay(_host, EngineOf(board), board.Deal!, people, board.Bids, checkBids: false, keepGoing: true);
    }


    /// <summary>
    /// The bot always ends up as the dummy: whoever would be one takes its place. When the bot was to lead, it names the card first, since the
    /// one who moves knows the hand of the dummy. Null until the auction ends in a contract.
    /// </summary>
    private TrioPlay? PlanPlay(PlayedBoard board, TableReplay replay) {
        if (!replay.Finished || replay.Status.Contract is not Contract contract) {
            return null;
        }

        var (declarer, dummy, bot) = (contract.Declarer, PartnerOf(contract.Declarer), board.SeatOf(Bot));
        var leader = (PlayerPosition)(((int)declarer + 1) % 4);
        var seats = board.Seats.ToArray();
        SimulationCard? lead = null;

        if (bot == leader) {
            var auction = new Auction(board.Dealer, replay.Bidding.Select(bid => TableEngine.ToCall(new PracticeStoredBid(bid.Type, bid.Color, bid.Value))!.Value));
            var card = EngineOf(board).OpeningLead(board.Deal![bot], auction);
            lead = new SimulationCard(card.Value, card.Color, card.ToString());
        }

        (seats[(int)bot], seats[(int)dummy]) = (seats[(int)dummy], seats[(int)bot]);

        // How strong the pair is would tell the defenders too much.
        var bought = AuctionMapping.MapContract(_host, board.Deal!, contract) with { PairPoints = null, TrumpCount = null };
        return bot == dummy
            ? new TrioPlay(bought, declarer, dummy, leader, null, null, null, seats)
            : new TrioPlay(bought, declarer, dummy, leader, lead, seats[(int)bot], bot, seats);
    }


    /// <summary>
    /// The contract is scored double dummy against par, for the pairs of the auction. What the play added or lost goes to the pairs that played, so
    /// that nobody who has changed sides plays against his own result.
    /// </summary>
    private TrioResult Score(PlayedBoard board, TableReplay replay, DealAnalysis analysis) {
        int score = 0, solved = 0;

        if (replay.Status.Contract is Contract contract) {
            var pair = PairOf(contract.Declarer);
            var vulnerable = board.Vulnerability == Vulnerability.Both || (int)board.Vulnerability == (int)pair + 1;
            var sign = pair == Pair.NorthSouth ? 1 : -1;
            score = sign * _host.Score(contract, board.Tricks!.Value, vulnerable);
            solved = sign * analysis.Played!.Score;
        }

        var auction = _host.Imps(solved - analysis.ParScore);
        var play = _host.Imps(score - solved);
        var played = board.Play?.Players ?? board.Seats;

        return new TrioResult(
            TableEngine.Result(_host, replay, board.Index) with { Bidding = [.. replay.Bidding.Select(bid => Disclosed(board, bid))] },
            board.Tricks,
            analysis.Played?.Tricks,
            score,
            solved,
            analysis.ParScore,
            [.. analysis.ParContracts.Select(par => par.Label).Distinct()],
            [.. Enumerable.Range(0, People + 1).Select(player => new TrioPoints(For(board.Seats, player, auction), For(played, player, play)))]);

        static int For(IReadOnlyList<int> seats, int player, int northSouth) {
            return seats[(int)PlayerPosition.North] == player || seats[(int)PlayerPosition.South] == player ? northSouth : -northSouth;
        }
    }


    /// <summary>
    /// People stay where the play has left them, but for the one who changes places with the bot, so that it sits opposite whoever is next to have it.
    /// </summary>
    private int[] SeatsAfter(PlayedBoard board) {
        var seats = (board.Play?.Players ?? board.Seats).ToArray();
        var next = _order[(board.Index + 1) % People];
        var bot = Array.IndexOf(seats, Bot);
        var opposite = (Array.IndexOf(seats, next) + 2) % 4;

        (seats[bot], seats[opposite]) = (seats[opposite], seats[bot]);
        return seats;
    }


    private static PlayerPosition PartnerOf(PlayerPosition seat) => (PlayerPosition)(((int)seat + 2) % 4);

    private static Pair PairOf(PlayerPosition seat) => (Pair)((int)seat % 2);
}

//! Seats, pairs, vulnerability. C#: `Enums/PlayerPosition.cs`, `Pair.cs`, `Vulnerability.cs`, `Helpers/BiddingHelper.cs`, `Helpers/BoardHelper.cs`.

use crate::numbered::numbered;

numbered!(Seat { North, East, South, West });
numbered!(Pair { NorthSouth, EastWest });
numbered!(Vulnerability {
    None,
    NorthSouth,
    EastWest,
    Both
});

impl Seat {
    /// The seat this many places further round the table.
    pub fn plus(self, places: usize) -> Seat {
        Seat::ALL[(self as usize + places) % 4]
    }

    pub fn partner(self) -> Seat {
        self.plus(2)
    }

    pub fn left_opponent(self) -> Seat {
        self.plus(1)
    }

    pub fn right_opponent(self) -> Seat {
        self.plus(3)
    }

    pub fn pair(self) -> Pair {
        Pair::ALL[self as usize % 2]
    }
}

impl Pair {
    pub fn opponents(self) -> Pair {
        Pair::ALL[1 - self as usize]
    }

    pub fn seats(self) -> [Seat; 2] {
        let first = Seat::ALL[self as usize];
        [first, first.partner()]
    }
}

impl Vulnerability {
    pub fn includes(self, pair: Pair) -> bool {
        self == Vulnerability::Both || self as usize == pair as usize + 1
    }
}

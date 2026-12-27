//! Duplicate scoring. C#: `Scoring/BridgeScoring.cs`.

use crate::bidding::auction::Contract;
use crate::bidding::call::BidColor;
use crate::numbered::numbered;

numbered!(Doubling { None, Doubled, Redoubled });

/// Points to the declaring side, negative when the contract goes down.
pub fn score(contract: &Contract, tricks: i32, vulnerable: bool) -> i32 {
    let over = tricks - contract.level - 6;
    if over >= 0 {
        made(contract, over, vulnerable)
    } else {
        -penalty(-over, vulnerable, contract.doubling)
    }
}

fn trick_value(color: BidColor) -> i32 {
    match color {
        BidColor::NoColor => 0,
        BidColor::Clubs | BidColor::Diamonds => 20,
        _ => 30,
    }
}

fn made(contract: &Contract, overtricks: i32, vulnerable: bool) -> i32 {
    let by_vulnerability = |without, with| if vulnerable { with } else { without };
    let undoubled = if contract.color == BidColor::NoTrump {
        40 + (contract.level - 1) * 30
    } else {
        contract.level * trick_value(contract.color)
    };
    let points = undoubled << contract.doubling as i32;

    let game = if points >= 100 { by_vulnerability(300, 500) } else { 50 };
    let slam = match contract.level {
        6 => by_vulnerability(500, 750),
        7 => by_vulnerability(1000, 1500),
        _ => 0,
    };
    let (overtrick, insult) = match contract.doubling {
        Doubling::None => (trick_value(contract.color), 0),
        Doubling::Doubled => (by_vulnerability(100, 200), 50),
        Doubling::Redoubled => (by_vulnerability(200, 400), 100),
    };

    points + game + slam + overtricks * overtrick + insult
}

/// What a contract costs when it goes down, as a positive number.
pub fn penalty(undertricks: i32, vulnerable: bool, doubling: Doubling) -> i32 {
    if undertricks <= 0 {
        return 0;
    }
    if doubling == Doubling::None {
        return undertricks * if vulnerable { 100 } else { 50 };
    }

    let doubled = match (vulnerable, undertricks) {
        (true, _) => 200 + (undertricks - 1) * 300,
        (false, 1) => 100,
        (false, 2) => 300,
        (false, _) => 500 + (undertricks - 3) * 300,
    };
    doubled * doubling as i32
}

/// The smallest difference in points worth one IMP, two IMPs and so on.
const IMP_SCALE: [i32; 24] = [
    20, 50, 90, 130, 170, 220, 270, 320, 370, 430, 500, 600, 750, 900, 1100, 1300, 1500, 1750, 2000, 2250, 2500, 3000, 3500, 4000,
];

/// A difference in points on the scale of team matches, with the sign it had. Not in the C# engine.
pub fn imps(difference: i32) -> i32 {
    let size = difference.unsigned_abs();
    let imps = IMP_SCALE.iter().take_while(|&&least| size >= least as u32).count() as i32;
    imps * difference.signum()
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::seats::Seat;
    use crate::testing::call;

    fn check(cases: &[(&str, i32, i32, i32)], doubling: Doubling) {
        for &(text, tricks, expected, vulnerable) in cases {
            let bid = call(text);
            let contract = Contract {
                declarer: Seat::North,
                level: bid.level.unwrap(),
                color: bid.color,
                doubling,
            };
            assert_eq!(expected, score(&contract, tricks, false), "{text} {tricks}");
            assert_eq!(vulnerable, score(&contract, tricks, true), "{text} {tricks} vulnerable");
        }
    }

    #[test]
    fn undoubled() {
        let cases = [
            ("1C", 7, 70, 70),
            ("1NT", 7, 90, 90),
            ("2S", 9, 140, 140),
            ("3NT", 9, 400, 600),
            ("3NT", 11, 460, 660),
            ("4S", 10, 420, 620),
            ("5C", 11, 400, 600),
            ("6NT", 12, 990, 1440),
            ("6D", 12, 920, 1370),
            ("7S", 13, 1510, 2210),
            ("4S", 8, -100, -200),
        ];
        check(&cases, Doubling::None);
    }

    #[test]
    fn doubled() {
        let cases = [
            ("1NT", 7, 180, 180),
            ("2S", 8, 470, 670),
            ("4S", 11, 690, 990),
            ("4S", 9, -100, -200),
            ("4S", 8, -300, -500),
            ("4S", 7, -500, -800),
            ("4S", 6, -800, -1100),
        ];
        check(&cases, Doubling::Doubled);
    }

    #[test]
    fn redoubled() {
        check(
            &[("1NT", 7, 560, 760), ("2S", 9, 840, 1240), ("4S", 8, -600, -1000)],
            Doubling::Redoubled,
        );
    }

    #[test]
    fn differences_in_imps() {
        let cases = [
            (0, 0),
            (10, 0),
            (20, 1),
            (-40, -1),
            (50, 2),
            (420, 9),
            (430, 10),
            (-590, -11),
            (600, 12),
            (3990, 23),
            (4000, 24),
            (-9000, -24),
        ];
        for (difference, expected) in cases {
            assert_eq!(expected, imps(difference), "{difference}");
        }
    }
}

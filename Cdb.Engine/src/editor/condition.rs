//! Points and suit lengths written in the text of a bid. C#: `Bidding/Validation/ConditionReader.cs`, `TreeValidator.cs`.

use std::ops::Range;
use std::sync::LazyLock;

use regex::Regex;

use crate::cards::CardColor;
use crate::system::range::NumberRange;

const PATTERN: &str = "the patterns are fixed and valid";

/// The first one that matches decides. The bounds are the groups `lower` and `upper`.
static POINTS: LazyLock<[Regex; 4]> = LazyLock::new(|| {
    [
        r"(?i)(?<lower>[0-9]{1,2})\s*[-–—]\s*(?<upper>[0-9]{1,2})\s*PC\b",
        r"(?i)^\s*poniżej\s+(?<upper>[0-9]{1,2})\s*PC\b",
        r"(?i)^\s*powyżej\s+(?<lower>[0-9]{1,2})\s*PC\b",
        r"(?i)^(?<lower>[0-9]{1,2})\+\s*PC\b",
    ]
    .map(|pattern| Regex::new(pattern).expect(PATTERN))
});

/// At least, at most and exactly, in the order they are read in.
static LENGTHS: LazyLock<[Regex; 3]> = LazyLock::new(|| {
    [
        r"(?i)([0-9]{1,2})\s*\+\s*(tr|ka|ki|pi)",
        r"(?i)brak\s+([0-9]{1,2})\s*(tr|ka|ki|pi)",
        r"(?i)dok[łl]adnie\s+([0-9]{1,2})\s*(tr|ka|ki|pi)",
    ]
    .map(|pattern| Regex::new(pattern).expect(PATTERN))
});

/// The points a text names, and where. "Poniżej 9 PC" includes nine.
pub fn read_points(text: &str) -> Option<(NumberRange, Range<usize>)> {
    let found = POINTS.iter().find_map(|pattern| pattern.captures(text))?;
    let bound = |name| found.name(name).and_then(|digits| digits.as_str().parse::<i32>().ok());
    Some((NumberRange::new(bound("lower"), bound("upper")), found.get(0)?.range()))
}

/// Suit lengths a text promises, in the order it names the suits. What it does not understand is prose.
pub fn read_suit_lengths(text: &str) -> Vec<(CardColor, NumberRange)> {
    let mut lengths: Vec<(CardColor, NumberRange)> = Vec::new();

    for section in text.split(',') {
        for (kind, pattern) in LENGTHS.iter().enumerate() {
            for found in pattern.captures_iter(section) {
                let (_, [digits, marker]) = found.extract();
                let after = found.get(0).map_or("", |whole| &section[whole.end()..]);
                let Ok(count) = digits.parse::<i32>() else {
                    continue;
                };
                let color = match marker.to_lowercase().as_str() {
                    "tr" => CardColor::Clubs,
                    // "Kart", "karty" and "kartowy" count cards and do not name diamonds.
                    "ka" if after.get(..2).is_some_and(|next| next.eq_ignore_ascii_case("rt")) => continue,
                    "ka" => CardColor::Diamonds,
                    "ki" => CardColor::Hearts,
                    _ => CardColor::Spades,
                };

                let known = lengths.iter().position(|(known, _)| *known == color).unwrap_or_else(|| {
                    lengths.push((color, NumberRange::default()));
                    lengths.len() - 1
                });
                let range = &mut lengths[known].1;
                match kind {
                    0 => range.lower = Some(count),
                    1 => range.upper = Some((count - 1).max(0)),
                    _ => *range = NumberRange::exactly(count),
                }
            }
        }
    }
    lengths
}

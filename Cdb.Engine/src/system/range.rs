//! A range with optional bounds. C#: `Bidding/NumberRange.cs`.

use std::fmt;

use serde::{Deserialize, Serialize};

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(default)]
pub struct NumberRange {
    #[serde(skip_serializing_if = "Option::is_none")]
    pub lower: Option<i32>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub upper: Option<i32>,
}

impl NumberRange {
    pub fn new(lower: impl Into<Option<i32>>, upper: impl Into<Option<i32>>) -> Self {
        Self {
            lower: lower.into(),
            upper: upper.into(),
        }
    }

    pub fn exactly(value: i32) -> Self {
        Self::new(value, value)
    }

    pub fn contains(&self, value: i32) -> bool {
        self.lower.is_none_or(|lower| value >= lower) && self.upper.is_none_or(|upper| value <= upper)
    }

    /// `range >= number` of C#: false when the bound is open.
    pub fn surely_at_least(&self, number: i32) -> bool {
        self.lower.is_some_and(|lower| lower >= number)
    }

    /// `range <= number` of C#: false when the bound is open.
    pub fn surely_at_most(&self, number: i32) -> bool {
        self.upper.is_some_and(|upper| upper <= number)
    }

    pub fn narrow(&mut self, other: Option<NumberRange>) {
        let Some(other) = other else {
            return;
        };
        // An open lower bound is less than every number, an open upper one has to be told apart.
        self.lower = self.lower.max(other.lower);
        self.upper = [self.upper, other.upper].into_iter().flatten().min();
    }

    /// What two hands have together.
    pub fn combine(&mut self, other: NumberRange, limit: i32) {
        let sum = |left: Option<i32>, right: Option<i32>| {
            (left.is_some() || right.is_some()).then(|| left.unwrap_or(0).saturating_add(right.unwrap_or(0)))
        };

        self.lower = sum(self.lower, other.lower);
        self.upper = sum(self.upper, other.upper).map(|upper| upper.min(limit));
        if let (Some(lower), Some(upper)) = (self.lower, self.upper) {
            self.lower = Some(lower.min(upper));
        }
    }
}

impl fmt::Display for NumberRange {
    fn fmt(&self, formatter: &mut fmt::Formatter) -> fmt::Result {
        match (self.lower, self.upper) {
            (None, None) => formatter.write_str("<"),
            (None, Some(upper)) => write!(formatter, "<{upper}"),
            (Some(lower), None) => write!(formatter, "{lower}+"),
            (Some(lower), Some(upper)) => write!(formatter, "{lower}-{upper}"),
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn comparisons_ask_whether_we_are_sure() {
        let range = NumberRange::new(12, 14);
        assert!(range.surely_at_least(12) && !range.surely_at_least(13));
        assert!(range.surely_at_most(14) && !range.surely_at_most(13));
        assert!(!NumberRange::new(None, 14).surely_at_least(0));
        assert!(!NumberRange::new(12, None).surely_at_most(40));
    }

    #[test]
    fn narrow_and_combine() {
        let mut narrowed = NumberRange::new(0, 40);
        narrowed.narrow(Some(NumberRange::new(12, None)));
        narrowed.narrow(Some(NumberRange::new(10, 17)));

        let mut combined = NumberRange::exactly(5);
        combined.combine(NumberRange::new(3, 13), 13);

        assert_eq!(("12-17", "8-13"), (narrowed.to_string().as_str(), combined.to_string().as_str()));
    }
}

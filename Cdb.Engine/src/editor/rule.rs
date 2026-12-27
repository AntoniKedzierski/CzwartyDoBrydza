//! What a system is generated from. C#: `Bidding/Generator/SystemRule.cs`.

use serde::{Deserialize, Serialize};
use uuid::Uuid;

use crate::numbered::numbered;
use crate::system::json::Stops;
use crate::system::range::NumberRange;

numbered!(RuleSection {
    Opening,
    Response,
    Defence,
    InterjectedResponse
});
numbered!(RuleBidKind {
    Suit,
    NoTrump,
    Raise,
    Double,
    Redouble
});
numbered!(SuitSet {
    Any,
    Majors,
    Minors,
    Clubs,
    Diamonds,
    Hearts,
    Spades
});

#[derive(Clone, Debug, Default, Serialize, Deserialize)]
#[serde(default)]
pub struct RuleBid {
    pub kind: RuleBidKind,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub level: Option<i32>,
    pub suits: SuitSet,
    pub jump: bool,
}

#[derive(Clone, Debug, Default, Serialize, Deserialize)]
#[serde(default, rename_all = "camelCase")]
pub struct SystemRule {
    #[serde(default = "Uuid::new_v4")]
    pub rule_id: Uuid,
    pub section: RuleSection,
    pub priority: i32,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub after: Option<RuleBid>,
    pub after_defence: bool,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub interjection: Option<RuleBid>,
    pub bid: RuleBid,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub points_range: Option<NumberRange>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub bid_suit_range: Option<NumberRange>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub partner_suit_range: Option<NumberRange>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub opponent_suit_range: Option<NumberRange>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub other_suits_range: Option<NumberRange>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub opponent_stops: Option<Stops>,
    pub higher_first: bool,
    pub one_round_forcing: bool,
    pub game_forcing: bool,
    pub sign_off: bool,
    pub settles_color: bool,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub condition: Option<String>,
}

//! The document of a system: seed files, database blobs and the API all speak it, and a dump gives back the text C# writes.
//! C#: `Bidding/AI/BiddingSystemJson.cs`, `Bidding/Bids/FigureRequirementsJsonConverter.cs`.

use std::fmt;
use std::io;

use serde::de::{self, DeserializeOwned, MapAccess, Visitor};
use serde::ser::SerializeMap;
use serde::{Deserialize, Deserializer, Serialize, Serializer};
use serde_json::ser::{CharEscape, CompactFormatter, Formatter, PrettyFormatter};
use serde_json::value::RawValue;
use uuid::Uuid;

use super::range::NumberRange;
use crate::bidding::call::{Bid, BidColor, BidType};
use crate::cards::{Card, CardColor, CardValue, Hand};
use crate::editor::rule::SystemRule;
use crate::error::{EngineError, ErrorKind};
use crate::numbered::numbered;

pub const OPENINGS: &str = "Otwarcia";
pub const DEFENCES: &str = "Obrona";

const NULL_IN_A_LIST: &str = "The bidding system has a null where a list of roots or bids belongs.";

numbered!(BiddingGoal {
    None,
    Pass,
    Game,
    GameForcing,
    Premium,
    MinLoss,
    Penalty
});

#[derive(Clone, Debug, Default, Serialize, Deserialize)]
#[serde(default, rename_all = "camelCase")]
pub struct SystemDocument {
    pub system_name: String,
    #[serde(deserialize_with = "without_nulls")]
    pub roots: Vec<Root>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub generator: Option<Vec<SystemRule>>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub details: Option<SystemDetails>,
}

/// Agreements outside of the tree. Nothing here reads them, they only have to survive the way through the engine.
#[derive(Clone, Debug, Default, Serialize, Deserialize)]
#[serde(default, rename_all = "camelCase")]
pub struct SystemDetails {
    #[serde(skip_serializing_if = "Option::is_none")]
    pub responses: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub leads: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub discards: Option<String>,
}

#[derive(Clone, Debug, Default, Serialize, Deserialize)]
#[serde(default)]
pub struct Root {
    #[serde(skip_serializing_if = "Option::is_none")]
    pub name: Option<String>,
    #[serde(deserialize_with = "without_nulls")]
    pub bids: Vec<BidNode>,
}

#[derive(Clone, Debug, Default, Serialize, Deserialize)]
#[serde(default, rename_all = "camelCase")]
pub struct BidNode {
    #[serde(default = "Uuid::new_v4")]
    pub node_id: Uuid,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub description: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub condition: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub convention: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub points_range: Option<NumberRange>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub spades_card_range: Option<NumberRange>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub hearts_card_range: Option<NumberRange>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub diamonds_card_range: Option<NumberRange>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub clubs_card_range: Option<NumberRange>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub spades_stops: Option<Stops>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub hearts_stops: Option<Stops>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub diamonds_stops: Option<Stops>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub clubs_stops: Option<Stops>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub color_distribution: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub aces: Option<i32>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub kings: Option<i32>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub figures: Option<Figures>,
    pub opener_bid: bool,
    pub sign_off: bool,
    pub one_round_forcing: bool,
    pub game_forcing: bool,
    pub automatic_response: bool,
    pub go_to_openings: bool,
    pub is_preferred: bool,
    pub priority: i32,
    pub alert: bool,
    pub is_disabled: bool,
    #[serde(deserialize_with = "without_nulls", skip_serializing_if = "Vec::is_empty")]
    pub interjections: Vec<PlainBid>,
    #[serde(deserialize_with = "without_nulls")]
    pub next_bids: Vec<BidNode>,
    pub realized_goal: BiddingGoal,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub ai_source: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub continuation_node_id: Option<Uuid>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub output_game_color: Option<BidColor>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub input_bid_color: Option<BidColor>,
    pub try_premium_contract: bool,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub slam_convention_index: Option<i32>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub interjection: Option<PlainBid>,
    #[serde(rename = "type")]
    pub kind: BidType,
    pub color: BidColor,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub value: Option<i32>,
    pub is_from_system: bool,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub explanation: Option<String>,
}

#[derive(Clone, Debug, Default, Serialize, Deserialize)]
#[serde(default, rename_all = "camelCase")]
pub struct PlainBid {
    #[serde(rename = "type")]
    pub kind: BidType,
    pub color: BidColor,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub value: Option<i32>,
    pub is_from_system: bool,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub explanation: Option<String>,
}

impl PlainBid {
    pub fn bid(&self) -> Bid {
        Bid {
            kind: self.kind,
            color: self.color,
            level: self.value,
        }
    }
}

impl From<Bid> for PlainBid {
    fn from(bid: Bid) -> Self {
        PlainBid {
            kind: bid.kind,
            color: bid.color,
            value: bid.level,
            ..Default::default()
        }
    }
}

impl BidNode {
    pub fn bid(&self) -> Bid {
        Bid {
            kind: self.kind,
            color: self.color,
            level: self.value,
        }
    }

    pub fn suit_range(&self, color: CardColor) -> Option<NumberRange> {
        match color {
            CardColor::Clubs => self.clubs_card_range,
            CardColor::Diamonds => self.diamonds_card_range,
            CardColor::Hearts => self.hearts_card_range,
            CardColor::Spades => self.spades_card_range,
        }
    }

    pub fn stops(&self, color: CardColor) -> Option<&Stops> {
        match color {
            CardColor::Clubs => self.clubs_stops.as_ref(),
            CardColor::Diamonds => self.diamonds_stops.as_ref(),
            CardColor::Hearts => self.hearts_stops.as_ref(),
            CardColor::Spades => self.spades_stops.as_ref(),
        }
    }

    pub fn matches(&self, hand: Hand) -> bool {
        self.points_range.is_none_or(|range| range.contains(hand.points()))
            && CardColor::ALL
                .iter()
                .all(|&color| self.suit_range(color).is_none_or(|range| range.contains(hand.count(color))))
            && self.aces.is_none_or(|aces| hand.count_of(CardValue::Ace) == aces)
            && self.kings.is_none_or(|kings| hand.count_of(CardValue::King) == kings)
            && self.figures.as_ref().is_none_or(|figures| figures.accept(hand))
            && CardColor::ALL
                .iter()
                .all(|&color| self.stops(color).is_none_or(|stops| stops.accept(hand.half_stops(color))))
    }
}

/// Stops asked for in a suit. The digits stay as they were written, because `1.50` and `1.5` are different documents.
#[derive(Clone, Debug, PartialEq)]
pub struct Stops {
    text: String,
    number: f64,
}

impl Stops {
    pub fn parse(text: &str) -> Option<Stops> {
        let number: f64 = text.parse().ok()?;
        let text = if text.contains(['e', 'E']) {
            number.to_string()
        } else {
            text.to_string()
        };
        number.is_finite().then_some(Stops { text, number })
    }

    pub fn number(&self) -> f64 {
        self.number
    }

    /// Zero asks for no stop at all, any other number for at least that many.
    fn accept(&self, half_stops: i32) -> bool {
        if self.number == 0.0 {
            half_stops == 0
        } else {
            f64::from(half_stops) >= self.number * 2.0
        }
    }
}

impl fmt::Display for Stops {
    fn fmt(&self, formatter: &mut fmt::Formatter) -> fmt::Result {
        formatter.write_str(&self.text)
    }
}

impl Serialize for Stops {
    fn serialize<S: Serializer>(&self, serializer: S) -> Result<S::Ok, S::Error> {
        RawValue::from_string(self.text.clone())
            .map_err(serde::ser::Error::custom)?
            .serialize(serializer)
    }
}

impl<'de> Deserialize<'de> for Stops {
    fn deserialize<D: Deserializer<'de>>(deserializer: D) -> Result<Self, D::Error> {
        let raw = Box::<RawValue>::deserialize(deserializer)?;
        Stops::parse(raw.get()).ok_or_else(|| de::Error::custom(format!("{raw} is not a number of stops")))
    }
}

/// Cards the hand must hold (`true`) or must not (`false`), written as `"Ace.Spades": true`.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct Figures(pub Vec<(Card, bool)>);

impl Figures {
    fn accept(&self, hand: Hand) -> bool {
        self.0.iter().all(|&(card, wanted)| hand.holds(card) == wanted)
    }
}

impl Serialize for Figures {
    fn serialize<S: Serializer>(&self, serializer: S) -> Result<S::Ok, S::Error> {
        let mut sorted = self.0.clone();
        sorted.sort_by_key(|(card, _)| std::cmp::Reverse((card.value, card.color)));

        let mut map = serializer.serialize_map(Some(sorted.len()))?;
        for (card, wanted) in sorted {
            map.serialize_entry(&format!("{}.{}", card.value.name(), card.color.name()), &wanted)?;
        }
        map.end()
    }
}

impl<'de> Deserialize<'de> for Figures {
    fn deserialize<D: Deserializer<'de>>(deserializer: D) -> Result<Self, D::Error> {
        struct Requirements;

        impl<'de> Visitor<'de> for Requirements {
            type Value = Figures;

            fn expecting(&self, formatter: &mut fmt::Formatter) -> fmt::Result {
                formatter.write_str("figure requirements such as {\"Ace.Spades\": true}")
            }

            fn visit_map<A: MapAccess<'de>>(self, mut map: A) -> Result<Figures, A::Error> {
                let mut figures = Vec::new();
                while let Some((key, wanted)) = map.next_entry::<String, bool>()? {
                    let card =
                        card_named(&key).ok_or_else(|| de::Error::custom(format!("'{key}' is not a valid figure requirement key")))?;
                    figures.push((card, wanted));
                }
                Ok(Figures(figures))
            }
        }

        deserializer.deserialize_map(Requirements)
    }
}

fn card_named(key: &str) -> Option<Card> {
    let (value, color) = key.split_once('.')?;
    Some(Card {
        value: *CardValue::ALL.iter().find(|known| known.name() == value.trim())?,
        color: *CardColor::ALL.iter().find(|known| known.name() == color.trim())?,
    })
}

fn without_nulls<'de, D: Deserializer<'de>, T: DeserializeOwned>(deserializer: D) -> Result<Vec<T>, D::Error> {
    let items = Option::<Vec<Option<T>>>::deserialize(deserializer)?;
    items
        .and_then(|items| items.into_iter().collect())
        .ok_or_else(|| de::Error::custom(NULL_IN_A_LIST))
}

/// Reads a document that may still be missing its roots, which is how the editor sends it.
pub fn read(json: &str) -> Result<SystemDocument, EngineError> {
    let refuse = |message| Err(EngineError::new(ErrorKind::InvalidSystem, message));
    match serde_json::from_str(json) {
        Ok(Some(document)) => Ok(document),
        Ok(None) => refuse(NULL_IN_A_LIST.to_string()),
        Err(error) if error.to_string().starts_with(NULL_IN_A_LIST) => refuse(NULL_IN_A_LIST.to_string()),
        Err(error) => refuse(format!("The bidding system is not valid JSON: {error}")),
    }
}

/// Reads and checks a document an engine is to bid with. The tree is not linked yet.
pub fn parse(json: &str) -> Result<SystemDocument, EngineError> {
    let document = read(json)?;
    for name in [OPENINGS, DEFENCES] {
        if !document.roots.iter().any(|root| root.name.as_deref() == Some(name)) {
            let message = format!("The bidding system has no root named '{name}'.");
            return Err(EngineError::new(ErrorKind::InvalidSystem, message));
        }
    }
    Ok(document)
}

/// Writes any part of a document. Indented is the form that goes into the repository.
pub fn dump<T: Serialize>(value: &T, indented: bool) -> String {
    let mut output = Vec::new();
    let written = if indented {
        value.serialize(&mut serde_json::Serializer::with_formatter(
            &mut output,
            DotNet(PrettyFormatter::new()),
        ))
    } else {
        value.serialize(&mut serde_json::Serializer::with_formatter(&mut output, DotNet(CompactFormatter)))
    };

    // Neither can fail: the output is memory, and the keys are strings.
    written.ok().and_then(|()| String::from_utf8(output).ok()).unwrap_or_default()
}

/// Escapes what `System.Text.Json` escapes, which is everything outside ASCII and whatever could matter in HTML.
struct DotNet<F>(F);

macro_rules! forward {
    ($($name:ident($($argument:ident: $type:ty),*);)+) => {
        $(fn $name<W: ?Sized + io::Write>(&mut self, writer: &mut W $(, $argument: $type)*) -> io::Result<()> {
            self.0.$name(writer $(, $argument)*)
        })+
    };
}

impl<F: Formatter> Formatter for DotNet<F> {
    forward! {
        begin_array();
        end_array();
        begin_array_value(first: bool);
        end_array_value();
        begin_object();
        end_object();
        begin_object_key(first: bool);
        end_object_key();
        begin_object_value();
        end_object_value();
    }

    fn write_string_fragment<W: ?Sized + io::Write>(&mut self, writer: &mut W, fragment: &str) -> io::Result<()> {
        let mut plain = 0;
        for (index, character) in fragment.char_indices() {
            if character.is_ascii() && !matches!(character, '&' | '\'' | '+' | '<' | '>' | '`' | '\u{7f}') {
                continue;
            }

            writer.write_all(&fragment.as_bytes()[plain..index])?;
            for unit in character.encode_utf16(&mut [0; 2]) {
                write!(writer, "\\u{unit:04X}")?;
            }
            plain = index + character.len_utf8();
        }
        writer.write_all(&fragment.as_bytes()[plain..])
    }

    fn write_char_escape<W: ?Sized + io::Write>(&mut self, writer: &mut W, escape: CharEscape) -> io::Result<()> {
        match escape {
            CharEscape::Quote => writer.write_all(b"\\u0022"),
            CharEscape::AsciiControl(byte) => write!(writer, "\\u{byte:04X}"),
            other => self.0.write_char_escape(writer, other),
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::testing::{SEEDS, document, node, seed_json};

    fn with_bids(bids: &str) -> String {
        format!(r#"{{"systemName":"Test","roots":[{{"name":"Otwarcia","bids":[{bids}]}},{{"name":"Obrona","bids":[]}}]}}"#)
    }

    fn first_bid(bids: &str) -> BidNode {
        parse(&with_bids(bids)).unwrap().roots[0].bids[0].clone()
    }

    #[test]
    fn seed_survives_a_load_and_a_dump() {
        for name in SEEDS {
            let json = seed_json(name);
            let dumped = dump(&parse(&json).unwrap(), true);
            let differing = json
                .lines()
                .zip(dumped.lines())
                .enumerate()
                .find(|(_, (before, after))| before != after);
            assert_eq!(None, differing, "{name}");
            assert!(json == dumped, "{name}");
        }
    }

    #[test]
    fn figures_are_written_by_card_name() {
        let bid = first_bid(r#"{"figures":{"King.Hearts":false,"Ace.Spades":true}}"#);
        assert!(dump(&bid, false).contains(r#""figures":{"Ace.Spades":true,"King.Hearts":false}"#));
    }

    #[test]
    fn stops_keep_their_digits() {
        let bid = first_bid(r#"{"spadesStops":1.50,"heartsStops":1.0,"clubsStops":1}"#);
        assert!(dump(&bid, false).contains(r#""spadesStops":1.50,"heartsStops":1.0,"clubsStops":1,"#));
    }

    #[test]
    fn enums_are_read_from_names_and_numbers() {
        for text in [
            r#"{"type":"Submit","color":"Spades"}"#,
            r#"{"type":1,"color":4}"#,
            r#"{"type":"submit","color":"SPADES"}"#,
        ] {
            let bid = first_bid(text);
            assert_eq!((BidType::Submit, BidColor::Spades), (bid.kind, bid.color));
        }
    }

    #[test]
    fn text_is_escaped_like_dotnet_does() {
        let text = "a\"&'+<>`\\/ż♠𝄞\n\u{1}\u{7f}";
        assert_eq!(
            r#""a\u0022\u0026\u0027\u002B\u003C\u003E\u0060\\/\u017C\u2660\uD834\uDD1E\n\u0001\u007F""#,
            dump(&text, false)
        );
    }

    #[test]
    fn broken_document_is_refused() {
        let cases = [
            ("{", "not valid JSON"),
            ("null", "null where"),
            (r#"{"roots":null}"#, "null where"),
            (r#"{"roots":[null]}"#, "null where"),
            (
                r#"{"roots":[{"name":"Otwarcia","bids":[{"nextBids":[null]}]},{"name":"Obrona"}]}"#,
                "null where",
            ),
            (
                r#"{"roots":[{"name":"Otwarcia","bids":[{"interjections":[null]}]},{"name":"Obrona"}]}"#,
                "null where",
            ),
            (r#"{"roots":[{"name":"Obrona","bids":[]}]}"#, "'Otwarcia'"),
            (r#"{"roots":[{"name":"Otwarcia","bids":[]}]}"#, "'Obrona'"),
            (
                r#"{"roots":[{"name":"Otwarcia","bids":[{"figures":{"Joker.Spades":true}}]}]}"#,
                "not valid JSON",
            ),
        ];
        for (json, reason) in cases {
            let error = parse(json).unwrap_err();
            assert_eq!(ErrorKind::InvalidSystem, error.kind);
            assert!(error.message.contains(reason), "{json}: {}", error.message);
        }
    }

    #[test]
    fn empty_interjections_and_missing_links_stay_out_of_the_json() {
        let system = document(vec![(OPENINGS, vec![node("1S").next([node("2S")])]), (DEFENCES, vec![])]);
        let json = dump(&system, false);
        for name in ["interjections", "parent", "continuation"] {
            assert!(!json.contains(&format!("\"{name}\"")), "{name}");
        }
        assert!(parse(&json).unwrap().roots[0].bids[0].interjections.is_empty());
    }
}

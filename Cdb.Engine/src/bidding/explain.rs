//! What a human call means in the system, and whether the hand could make it. C#: `Bidding/BidExplainer.cs`.

use super::auction::Auction;
use crate::system::System;
use crate::system::json::BidNode;
use crate::system::tree::{NodeIndex, Step};

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct CallMeaning {
    pub from_system: bool,
    pub explanation: String,
}

/// Reads the last call of the auction. The nodes it landed on say whether a hand could make it. None when there is no call.
pub fn explain(system: &System, auction: &Auction) -> Option<(CallMeaning, Vec<NodeIndex>)> {
    let index = auction.calls().len().checked_sub(1)?;
    if auction.calls()[index].is_pass() {
        let meaning = CallMeaning {
            from_system: false,
            explanation: "Pas.".to_string(),
        };
        return Some((meaning, Vec::new()));
    }

    let sequence: Vec<_> = auction.pair_sequence(auction.bidder(index)).into_iter().map(Step::Call).collect();
    let nodes = system.sequence_heads(&sequence);

    let mut descriptions: Vec<String> = Vec::new();
    for &node in &nodes {
        let description = describe(&system.node(node).written);
        if !descriptions.contains(&description) {
            descriptions.push(description);
        }
    }

    let explanation = if nodes.is_empty() {
        "Odzywka spoza systemu - drzewo nie przewiduje jej w tym miejscu licytacji.".to_string()
    } else {
        descriptions.join("  ·  ")
    };
    let meaning = CallMeaning {
        from_system: !nodes.is_empty(),
        explanation,
    };
    Some((meaning, nodes))
}

fn describe(node: &BidNode) -> String {
    let text = |field: &Option<String>| field.as_deref().map(str::trim).filter(|text| !text.is_empty()).map(str::to_string);
    let convention = text(&node.convention).map(|name| format!("⟨{name}⟩"));
    let parts: Vec<_> = [text(&node.condition), convention].into_iter().flatten().collect();

    if parts.is_empty() {
        text(&node.description).unwrap_or_else(|| "Odzywka z systemu, bez opisu.".to_string())
    } else {
        parts.join(" ")
    }
}

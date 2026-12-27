//! Every struct that crosses the C ABI. The same ones are in `Cdb.EngineNative/Layout.cs`, and both files are checked against
//! `abi-layout.txt`: change all three together and raise `ABI_VERSION`.
//!
//! Numbers of enums are those of the contract. A call is 0 pass, 1 double, 2 redouble, and `3 + (level - 1) * 5 + (color - 1)`
//! for a bid, so 3 is 1♣ and 37 is 7NT. Node ids are in the byte order they are written in.

/// UTF-8 text that somebody else owns. No text at all is a null pointer.
#[repr(C)]
#[derive(Clone, Copy)]
pub struct CdbText {
    pub ptr: *const u8,
    pub len: usize,
}

/// Bit `color * 13 + value` for every card held. The hands are north, east, south, west.
#[repr(C)]
#[derive(Clone, Copy)]
pub struct CdbDeal {
    pub hands: [u64; 4],
    pub dealer: u8,
}

#[repr(C)]
#[derive(Clone, Copy)]
pub struct CdbAuction {
    pub dealer: u8,
    pub count: u8,
    pub calls: [u8; 62],
}

/// A contract, with its result where there is one. Level 0 means that there is no contract.
#[repr(C)]
#[derive(Clone, Copy)]
pub struct CdbContract {
    /// Points to the pair the contract is listed for.
    pub score: i32,
    /// A seat, or 4 north-south and 5 east-west when either hand of the pair will do.
    pub declarer: u8,
    pub level: u8,
    pub color: u8,
    /// 0 undoubled, 1 doubled, 2 redoubled.
    pub doubling: u8,
    pub tricks: u8,
}

/// Where an auction stands. The lowest levels go from clubs to no trump, 8 when a color is gone.
#[repr(C)]
#[derive(Clone, Copy)]
pub struct CdbStatus {
    pub contract: CdbContract,
    pub lowest_level: [u8; 5],
    pub completed: u8,
    pub can_double: u8,
    pub can_redouble: u8,
}

/// A call and what it means. The node id counts only when the call is from the system.
#[repr(C)]
#[derive(Clone, Copy)]
pub struct CdbDecision {
    pub explanation: CdbText,
    pub convention: CdbText,
    pub node_id: [u8; 16],
    pub from_system: u8,
    pub call: u8,
}

#[repr(C)]
#[derive(Clone, Copy)]
pub struct CdbPractice {
    pub seed: CdbText,
    pub convention: CdbText,
    pub opening_id: [u8; 16],
    pub defence_id: [u8; 16],
    pub index: i32,
    pub has_opening: u8,
    pub has_defence: u8,
    /// 0 opener, 1 responder.
    pub role: u8,
    pub seat_count: u8,
    pub seats: [u8; 4],
}

/// What a deal was worth, next to the contracts `cdb_analyse` lists. In the pairs of values north-south comes first.
#[repr(C)]
#[derive(Clone, Copy)]
pub struct CdbAnalysis {
    pub par_score: i32,
    /// Points the auction cost each pair, and why. Reason 0 means that it cost nothing.
    pub lost: [i32; 2],
    pub miss: [u8; 2],
    pub par_count: u8,
    /// Undertricks of taking the contract away, in the order of a trick table, -1 where there is no answer.
    pub down: [i8; 20],
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::mem::{align_of, offset_of, size_of};

    fn field_size<T, F>(_: fn(&T) -> &F) -> usize {
        size_of::<F>()
    }

    macro_rules! describe {
        ($name:ident { $($field:ident),+ }) => {{
            let mut lines = vec![format!("{} size {} align {}", stringify!($name), size_of::<$name>(), align_of::<$name>())];
            $(lines.push(format!("  {} at {} size {}", stringify!($field), offset_of!($name, $field), field_size(|value: &$name| &value.$field)));)+
            lines.join("\n")
        }};
    }

    #[test]
    fn layout_is_the_agreed_one() {
        let actual = [
            describe!(CdbText { ptr, len }),
            describe!(CdbDeal { hands, dealer }),
            describe!(CdbAuction { dealer, count, calls }),
            describe!(CdbContract {
                score,
                declarer,
                level,
                color,
                doubling,
                tricks
            }),
            describe!(CdbStatus {
                contract,
                lowest_level,
                completed,
                can_double,
                can_redouble
            }),
            describe!(CdbDecision {
                explanation,
                convention,
                node_id,
                from_system,
                call
            }),
            describe!(CdbPractice {
                seed,
                convention,
                opening_id,
                defence_id,
                index,
                has_opening,
                has_defence,
                role,
                seat_count,
                seats
            }),
            describe!(CdbAnalysis {
                par_score,
                lost,
                miss,
                par_count,
                down
            }),
        ]
        .join("\n");

        let agreed = include_str!("../../abi-layout.txt").replace("\r\n", "\n");
        assert_eq!(agreed.trim_end(), actual);
    }
}

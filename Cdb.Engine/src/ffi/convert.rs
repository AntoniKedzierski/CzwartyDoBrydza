//! Between the structs of the C ABI and the types of the crate, and the rules every exported function follows.

use std::any::Any;
use std::panic::{AssertUnwindSafe, catch_unwind};
use std::ptr::NonNull;

use super::layout::{CdbAuction, CdbContract, CdbDeal, CdbDecision, CdbText};
use super::{BAD_ARGUMENT, CdbMemory, OK, PANIC};
use crate::bidding::auction::Contract;
use crate::bidding::call::{Bid, BidColor, BidType};
use crate::cards::Hand;
use crate::dds::analysis::SolvedContract;
use crate::dealing::generator::Deal;
use crate::engine::replay::CallDecision;
use crate::error::{EngineError, ErrorKind};
use crate::scoring::Doubling;
use crate::seats::Seat;

pub enum Failure {
    Engine(EngineError),
    /// A null pointer, bad UTF-8 or a number out of range, which is a bug of the caller.
    Argument(&'static str),
}

impl From<EngineError> for Failure {
    fn from(error: EngineError) -> Self {
        Failure::Engine(error)
    }
}

pub type Checked<T> = Result<T, Failure>;

/// The texts of one answer. They are handed over in a `CdbMemory` once the function has succeeded.
#[derive(Default)]
pub struct Texts(Vec<String>);

impl Texts {
    pub fn keep(&mut self, text: impl Into<String>) -> CdbText {
        let text = text.into();
        // Moving the string later does not move its characters.
        let kept = borrowed(&text);
        self.0.push(text);
        kept
    }

    pub fn keep_some(&mut self, text: Option<String>) -> CdbText {
        text.map_or(NO_TEXT, |text| self.keep(text))
    }
}

pub const NO_TEXT: CdbText = CdbText {
    ptr: std::ptr::null(),
    len: 0,
};

pub fn borrowed(text: &str) -> CdbText {
    CdbText {
        ptr: text.as_ptr(),
        len: text.len(),
    }
}

/// Runs the body of a function with the last parameter `memory`: catches panics and passes on texts and messages.
///
/// # Safety
/// `memory` is null or can be written to.
pub unsafe fn answer(memory: *mut *mut CdbMemory, body: impl FnOnce(&mut Texts) -> Checked<()>) -> i32 {
    let Some(memory) = NonNull::new(memory) else {
        return BAD_ARGUMENT;
    };

    let mut texts = Texts::default();
    let (status, message) = match catch_unwind(AssertUnwindSafe(|| body(&mut texts))) {
        Ok(Ok(())) => (OK, None),
        Ok(Err(Failure::Engine(error))) => (error.kind as i32, Some(error.message)),
        Ok(Err(Failure::Argument(message))) => (BAD_ARGUMENT, Some(message.to_string())),
        Err(panic) => (PANIC, Some(panic_message(panic))),
    };

    let kept = CdbMemory {
        texts: if status == OK { texts.0 } else { Vec::new() },
        message,
    };
    let empty = kept.texts.is_empty() && kept.message.is_none();
    let handle = if empty {
        std::ptr::null_mut()
    } else {
        Box::into_raw(Box::new(kept))
    };
    // SAFETY: not null, and the caller promises the rest.
    unsafe { memory.write(handle) };
    status
}

/// For the functions that only free something, where there is nobody to tell the message to.
pub fn quiet(body: impl FnOnce()) -> i32 {
    catch_unwind(AssertUnwindSafe(body)).map_or(PANIC, |()| OK)
}

fn panic_message(panic: Box<dyn Any + Send>) -> String {
    let text = panic
        .downcast_ref::<String>()
        .map(String::as_str)
        .or_else(|| panic.downcast_ref::<&str>().copied());
    format!("The engine panicked: {}", text.unwrap_or("no message"))
}

/// # Safety
/// The pointer is null or points to a value that stays there for as long as the reference is used.
pub unsafe fn given<'a, T>(pointer: *const T) -> Checked<&'a T> {
    // SAFETY: the promise of the caller.
    unsafe { pointer.as_ref() }.ok_or(Failure::Argument("A pointer that must not be null is null."))
}

/// A place for an answer. Checked before the work and written after it, so that an error leaves it as it was.
pub struct Output<T>(NonNull<T>);

impl<T> Output<T> {
    /// # Safety
    /// The pointer is null or can be written to until the function returns.
    pub unsafe fn new(pointer: *mut T) -> Checked<Output<T>> {
        NonNull::new(pointer)
            .map(Output)
            .ok_or(Failure::Argument("A pointer to an output is null."))
    }

    pub fn set(self, value: T) {
        // SAFETY: the promise made to `new`.
        unsafe { self.0.write(value) }
    }

    /// # Safety
    /// There is room for all the values.
    pub unsafe fn set_all(self, values: impl IntoIterator<Item = T>) {
        for (index, value) in values.into_iter().enumerate() {
            // SAFETY: the promise of the caller.
            unsafe { self.0.add(index).write(value) }
        }
    }
}

/// # Safety
/// The text points to as many bytes as it says, and they stay there for as long as the answer is used.
pub unsafe fn text<'a>(text: CdbText) -> Checked<Option<&'a str>> {
    if text.ptr.is_null() {
        return Ok(None);
    }
    // SAFETY: the promise of the caller.
    let bytes = unsafe { std::slice::from_raw_parts(text.ptr, text.len) };
    std::str::from_utf8(bytes)
        .map(Some)
        .map_err(|_| Failure::Argument("A text is not valid UTF-8."))
}

/// # Safety
/// As for [`text`].
pub unsafe fn required<'a>(given: CdbText) -> Checked<&'a str> {
    // SAFETY: the promise of the caller.
    unsafe { text(given) }?.ok_or(Failure::Argument("A text that must be given is null."))
}

pub fn flag(value: u8) -> Checked<bool> {
    match value {
        0 => Ok(false),
        1 => Ok(true),
        _ => Err(Failure::Argument("A flag is neither 0 nor 1.")),
    }
}

pub fn seat(number: u8) -> Checked<Seat> {
    Seat::from_number(number.into()).ok_or(Failure::Argument("There is no seat with this number."))
}

pub fn deal(deal: &CdbDeal) -> Checked<Deal> {
    let dealer = seat(deal.dealer)?;
    let [north, east, south, west] = deal.hands.map(Hand::from_bits);
    Ok(Deal::new(dealer, [north?, east?, south?, west?])?)
}

pub fn write_deal(deal: &Deal) -> CdbDeal {
    CdbDeal {
        hands: deal.hands.map(Hand::bits),
        dealer: deal.dealer as u8,
    }
}

/// The dealer and the calls.
pub fn auction(auction: &CdbAuction) -> Checked<(Seat, Vec<Bid>)> {
    let calls = auction
        .calls
        .get(..auction.count.into())
        .ok_or(Failure::Argument("An auction has too many calls."))?;
    Ok((seat(auction.dealer)?, calls.iter().map(|&code| call(code)).collect::<Checked<_>>()?))
}

fn call(code: u8) -> Checked<Bid> {
    match code {
        0 => Ok(Bid::PASS),
        1 => Ok(Bid::DOUBLE),
        2 => Ok(Bid::REDOUBLE),
        3..=37 => Ok(Bid::submit(
            i32::from(code - 3) / 5 + 1,
            BidColor::ALL[usize::from(code - 3) % 5 + 1],
        )),
        _ => Err(Failure::Argument("There is no call with this number.")),
    }
}

/// A system may hold bids that do not exist, and the engine may choose one. C#: `Cdb.EngineStructure/Call.cs`.
fn write_call(bid: Bid) -> Result<u8, EngineError> {
    match (bid.kind, bid.level, bid.color) {
        (BidType::Pass, None, BidColor::NoColor) => Ok(0),
        (BidType::Double, None, BidColor::NoColor) => Ok(1),
        (BidType::Redouble, None, BidColor::NoColor) => Ok(2),
        (BidType::Submit, Some(level @ 1..=7), color) if color != BidColor::NoColor => Ok((3 + (level - 1) * 5) as u8 + color as u8 - 1),
        (kind, level, color) => {
            let level = level.map_or("none".to_string(), |level| level.to_string());
            let message = format!(
                "There is no call of type {} with level {level} and color {}.",
                kind.name(),
                color.name()
            );
            Err(EngineError::new(ErrorKind::InvalidCall, message))
        }
    }
}

/// None for level 0.
pub fn contract(contract: &CdbContract) -> Checked<Option<Contract>> {
    if contract.level == 0 {
        return Ok(None);
    }
    let color = BidColor::from_number(contract.color.into()).filter(|&color| color != BidColor::NoColor);
    let doubling = Doubling::from_number(contract.doubling.into());
    match (contract.level, color, doubling) {
        (1..=7, Some(color), Some(doubling)) => Ok(Some(Contract {
            declarer: seat(contract.declarer)?,
            level: contract.level.into(),
            color,
            doubling,
        })),
        _ => Err(Failure::Argument("There is no such contract.")),
    }
}

pub fn required_contract(given: &CdbContract) -> Checked<Contract> {
    contract(given)?.ok_or(Failure::Argument("A contract that must be given is missing."))
}

pub const NO_CONTRACT: CdbContract = CdbContract {
    score: 0,
    declarer: 0,
    level: 0,
    color: 0,
    doubling: 0,
    tricks: 0,
};

pub fn write_contract(contract: Option<Contract>) -> CdbContract {
    contract.map_or(NO_CONTRACT, |contract| CdbContract {
        declarer: contract.declarer as u8,
        level: contract.level as u8,
        color: contract.color as u8,
        doubling: contract.doubling as u8,
        ..NO_CONTRACT
    })
}

pub fn write_solved(contract: Option<SolvedContract>) -> CdbContract {
    contract.map_or(NO_CONTRACT, |contract| CdbContract {
        score: contract.score,
        declarer: contract.declarer.map_or(4 + contract.pair as u8, |seat| seat as u8),
        level: contract.level as u8,
        color: contract.color as u8,
        tricks: contract.tricks as u8,
        doubling: 0,
    })
}

pub fn write_decision(decision: CallDecision, texts: &mut Texts) -> Result<CdbDecision, EngineError> {
    Ok(CdbDecision {
        call: write_call(decision.call)?,
        from_system: decision.node_id.is_some().into(),
        node_id: decision.node_id.unwrap_or_default().into_bytes(),
        explanation: texts.keep_some(decision.explanation),
        convention: texts.keep_some(decision.convention),
    })
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::dealing::generator::generate;

    #[test]
    fn every_call_has_one_number() {
        for code in 0..=37 {
            let bid = call(code).ok().unwrap();
            assert_eq!(code, write_call(bid).unwrap());
        }
        assert_eq!(Bid::submit(1, BidColor::Clubs), call(3).ok().unwrap());
        assert_eq!(Bid::submit(7, BidColor::NoTrump), call(37).ok().unwrap());
        assert!(call(38).is_err());
        assert!(write_call(Bid::submit(8, BidColor::Clubs)).is_err());
        assert!(write_call(Bid::submit(1, BidColor::NoColor)).is_err());

        let double = Bid {
            level: Some(6),
            color: BidColor::Clubs,
            ..Bid::DOUBLE
        };
        assert_eq!(
            "There is no call of type Double with level 6 and color Clubs.",
            write_call(double).unwrap_err().message
        );
    }

    #[test]
    fn there_is_no_number_for_an_impossible_call() {
        let bid = |kind, color, level| Bid { kind, color, level };
        let cases = [
            bid(BidType::Submit, BidColor::Spades, None),
            bid(BidType::Submit, BidColor::Spades, Some(0)),
            bid(BidType::Submit, BidColor::Spades, Some(8)),
            bid(BidType::Submit, BidColor::NoColor, Some(1)),
            bid(BidType::Pass, BidColor::Spades, None),
            bid(BidType::Double, BidColor::NoColor, Some(1)),
        ];
        for bid in cases {
            assert_eq!(ErrorKind::InvalidCall, write_call(bid).unwrap_err().kind, "{bid:?}");
        }
        assert!(call(38).is_err() && seat(4).is_err());
    }

    #[test]
    fn deals_survive_the_way_there_and_back() {
        for generated in generate(200, Some("mapping")) {
            assert_eq!(Some(generated), deal(&write_deal(&generated)).ok());
        }
    }
}

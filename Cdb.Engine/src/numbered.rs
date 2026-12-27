//! Enums whose numbers and names are shared with C#. Documents write the name and may hold either.

macro_rules! numbered {
    ($(#[$meta:meta])* $name:ident { $first:ident $(, $rest:ident)* $(,)? }) => {
        $(#[$meta])*
        #[derive(Clone, Copy, Debug, Default, PartialEq, Eq, PartialOrd, Ord, Hash)]
        #[repr(u8)]
        pub enum $name {
            #[default]
            $first,
            $($rest),*
        }

        impl $name {
            pub const ALL: &'static [$name] = &[$name::$first $(, $name::$rest)*];

            pub fn from_number(number: u64) -> Option<Self> {
                Self::ALL.get(usize::try_from(number).ok()?).copied()
            }

            pub fn name(self) -> &'static str {
                match self {
                    $name::$first => stringify!($first),
                    $($name::$rest => stringify!($rest)),*
                }
            }
        }

        impl serde::Serialize for $name {
            fn serialize<S: serde::Serializer>(&self, serializer: S) -> Result<S::Ok, S::Error> {
                serializer.serialize_str(self.name())
            }
        }

        impl<'de> serde::Deserialize<'de> for $name {
            fn deserialize<D: serde::Deserializer<'de>>(deserializer: D) -> Result<Self, D::Error> {
                struct Names;

                impl serde::de::Visitor<'_> for Names {
                    type Value = $name;

                    fn expecting(&self, formatter: &mut std::fmt::Formatter) -> std::fmt::Result {
                        formatter.write_str(concat!("a value of ", stringify!($name)))
                    }

                    fn visit_str<E: serde::de::Error>(self, text: &str) -> Result<$name, E> {
                        let found = $name::ALL.iter().find(|value| value.name().eq_ignore_ascii_case(text));
                        found.copied().ok_or_else(|| E::invalid_value(serde::de::Unexpected::Str(text), &self))
                    }

                    fn visit_u64<E: serde::de::Error>(self, number: u64) -> Result<$name, E> {
                        $name::from_number(number).ok_or_else(|| E::invalid_value(serde::de::Unexpected::Unsigned(number), &self))
                    }
                }

                deserializer.deserialize_any(Names)
            }
        }
    };
}

pub(crate) use numbered;

#[cfg(test)]
mod tests {
    use crate::bidding::call::{BidColor, BidType};
    use crate::cards::{CardColor, CardValue};
    use crate::dds::analysis::BiddingMiss;
    use crate::dealing::request::PracticeRole;
    use crate::seats::{Pair, Seat, Vulnerability};

    /// Documents and the C ABI rely on both the names and the numbers.
    #[test]
    fn enums_keep_their_names_and_numbers() {
        macro_rules! check {
            ($name:ident, $expected:literal) => {
                let names: Vec<_> = $name::ALL.iter().map(|value| value.name()).collect();
                assert_eq!($expected, names.join(" "));
                for (number, &value) in $name::ALL.iter().enumerate() {
                    assert_eq!((number, Some(value)), (value as usize, $name::from_number(number as u64)));
                    assert_eq!(format!("\"{}\"", value.name()), serde_json::to_string(&value).unwrap());
                }
            };
        }

        check!(CardColor, "Clubs Diamonds Hearts Spades");
        check!(CardValue, "Two Three Four Five Six Seven Eight Nine Ten Jack Queen King Ace");
        check!(Seat, "North East South West");
        check!(BidType, "Pass Submit Double Redouble");
        check!(BidColor, "NoColor Clubs Diamonds Hearts Spades NoTrump");
        check!(Pair, "NorthSouth EastWest");
        check!(Vulnerability, "None NorthSouth EastWest Both");
        check!(PracticeRole, "Opener Responder");
        check!(BiddingMiss, "None CouldHaveBid Overbid CouldHaveDoubled ShouldNotHaveDoubled");
    }
}

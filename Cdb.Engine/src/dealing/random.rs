//! Mulberry32 seeded with FNV-1a, bit for bit the same as the clients. C#: `Dealing/DealRandom.cs`.

use uuid::Uuid;

pub struct DealRandom {
    state: u32,
}

impl DealRandom {
    /// No seed, or an empty one, gives genuinely random deals.
    pub fn from_seed(seed: Option<&str>) -> DealRandom {
        match seed {
            Some(seed) if !seed.is_empty() => DealRandom { state: hash(seed) },
            _ => DealRandom::unseeded(),
        }
    }

    /// The generator of one deal of a session, so any deal can be rebuilt on its own.
    pub fn for_deal(seed: Option<&str>, index: i32) -> DealRandom {
        match seed.map(str::trim) {
            Some(seed) if !seed.is_empty() => DealRandom {
                state: hash(seed) ^ index as u32,
            },
            _ => DealRandom::unseeded(),
        }
    }

    fn unseeded() -> DealRandom {
        DealRandom {
            state: Uuid::new_v4().as_fields().0,
        }
    }

    /// A number in [0, 1).
    pub fn next_double(&mut self) -> f64 {
        self.state = self.state.wrapping_add(0x6d2b_79f5);
        let mut t = (self.state ^ self.state >> 15).wrapping_mul(1 | self.state);
        t = t.wrapping_add((t ^ t >> 7).wrapping_mul(61 | t)) ^ t;
        f64::from(t ^ t >> 14) / 4_294_967_296.0
    }

    /// A number below the limit.
    pub fn next(&mut self, limit: usize) -> usize {
        (self.next_double() * limit as f64) as usize
    }

    pub fn shuffle<T>(&mut self, items: &mut [T]) {
        for i in (1..items.len()).rev() {
            let j = self.next(i + 1);
            items.swap(i, j);
        }
    }
}

/// Over UTF-16 code units, which is what C# and JavaScript hash.
fn hash(text: &str) -> u32 {
    text.encode_utf16()
        .fold(0x811c_9dc5, |hash, unit| (hash ^ u32::from(unit)).wrapping_mul(0x0100_0193))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn sequence_matches_the_clients() {
        let cases = [
            ("test", 2949673445, [3079946387, 1488242721, 1149230787, 1078269322, 3765337915]),
            ("Łódź-42", 4184220056, [525293879, 1709248319, 4203151308, 1911107704, 2168900345]),
        ];
        for (seed, expected_hash, expected) in cases {
            let mut random = DealRandom::from_seed(Some(seed));
            assert_eq!(expected_hash, hash(seed));
            assert_eq!(expected, [(); 5].map(|()| (random.next_double() * 4_294_967_296.0) as u32));
        }
    }

    #[test]
    fn deal_of_a_session_is_rebuilt_on_its_own() {
        let first = |seed, index| DealRandom::for_deal(Some(seed), index).next_double();
        assert_eq!(first("test", 7), first("  test ", 7));
        assert_ne!(first("test", 7), first("test", 8));
    }
}

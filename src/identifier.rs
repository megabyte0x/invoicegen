//! Random identifiers, in the version 4 UUID form that the Mac app reads.

use std::collections::hash_map::RandomState;
use std::fmt::Write;
use std::fs::File;
use std::hash::BuildHasher;
use std::io::Read;

const SIZE_BYTES: usize = 16;
const TEXT_LENGTH: usize = 36;

/// Two digits for each byte, and four dashes between the five groups.
const _: () = assert!(TEXT_LENGTH == SIZE_BYTES * 2 + 4);

pub fn new_id() -> String {
    let mut bytes = random_bytes();
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;

    let mut text = String::with_capacity(TEXT_LENGTH);
    for (index, byte) in bytes.iter().enumerate() {
        if matches!(index, 4 | 6 | 8 | 10) {
            text.push('-');
        }
        write!(text, "{byte:02x}").expect("writing to a string cannot fail");
    }
    assert_eq!(text.len(), TEXT_LENGTH);
    assert_eq!(&text[14..15], "4", "the version digit");
    text
}

fn random_bytes() -> [u8; SIZE_BYTES] {
    let mut bytes = [0_u8; SIZE_BYTES];
    let read = File::open("/dev/urandom").and_then(|mut file| file.read_exact(&mut bytes));
    if read.is_ok() {
        return bytes;
    }
    // Windows has no such file. The standard library asks the system for random keys to seed its
    // hash maps, so a hash under fresh keys is random too.
    let state = RandomState::new();
    bytes[..8].copy_from_slice(&state.hash_one(0_u8).to_be_bytes());
    bytes[8..].copy_from_slice(&state.hash_one(1_u8).to_be_bytes());
    bytes
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::collections::BTreeSet;

    #[test]
    fn identifiers_are_well_formed_and_differ() {
        let ids: BTreeSet<String> = (0..1_000).map(|_| new_id()).collect();
        assert_eq!(ids.len(), 1_000);
        for id in ids {
            let groups: Vec<usize> = id.split('-').map(str::len).collect();
            assert_eq!(groups, [8, 4, 4, 4, 12]);
            assert!(matches!(&id[19..20], "8" | "9" | "a" | "b"), "the variant digit: {id}");
        }
    }
}

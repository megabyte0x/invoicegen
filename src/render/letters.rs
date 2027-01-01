//! What a character needs before it can stand on a page.

use std::ops::RangeInclusive;

/// Scripts whose letters join, move or stand on top of each other. Their glyphs are chosen by the
/// rules in the font. Hebrew and Arabic also run from right to left.
const SHAPED: [RangeInclusive<u32>; 5] = [
    0x0300..=0x036f, // Accents that are their own character.
    0x0590..=0x05ff, // Hebrew.
    0x0600..=0x06ff, // Arabic.
    0x0900..=0x0aff, // Devanagari, Bengali, Gurmukhi and Gujarati.
    0x0e00..=0x0eff, // Thai and Lao.
];

/// Scripts of India, where many vowel signs stand next to their consonant.
const WIDE_SIGNS: RangeInclusive<u32> = 0x0900..=0x0aff;

const RIGHT_TO_LEFT: RangeInclusive<u32> = 0x0590..=0x06ff;

/// Scripts that pdfc cannot put together yet. Their letters next to each other are not the word
/// that was typed, and a client must not get that.
const UNSUPPORTED: [RangeInclusive<u32>; 7] = [
    0x0700..=0x08ff,
    0x0b00..=0x0dff,
    0x0f00..=0x109f,
    0x1100..=0x11ff,
    0x1700..=0x1cff,
    0xa800..=0xa95f,
    0xa980..=0xabff,
];

pub fn is_shaped(character: char) -> bool {
    is_in(&SHAPED, character) || is_joiner(character)
}

pub fn is_right_to_left(character: char) -> bool {
    RIGHT_TO_LEFT.contains(&u32::from(character))
}

pub fn has_wide_signs(character: char) -> bool {
    WIDE_SIGNS.contains(&u32::from(character))
}

pub fn is_unsupported(character: char) -> bool {
    is_in(&UNSUPPORTED, character)
}

/// Characters without a shape of their own that say whether their neighbors join.
pub fn is_joiner(character: char) -> bool {
    matches!(character, '\u{200c}' | '\u{200d}')
}

/// Chinese and Japanese have no spaces between words, so a line may end after any character.
pub fn can_end_line_after(character: char) -> bool {
    matches!(u32::from(character), 0x2e80..=0x9fff | 0xf900..=0xfaff | 0xff00..=0xffef)
        || matches!(u32::from(character), 0x20000..=0x3ffff)
}

fn is_in(ranges: &[RangeInclusive<u32>], character: char) -> bool {
    ranges.iter().any(|range| range.contains(&u32::from(character)))
}

/// Replaces what would show as a box or as nothing: tabs, control characters, spaces of unusual
/// widths, and marks that only tell a text editor something.
pub fn clean(line: &str) -> String {
    assert!(!line.contains('\n'), "lines are split before they are cleaned");
    let has_shaped = line.chars().any(|character| is_in(&SHAPED, character));
    let mut cleaned = String::with_capacity(line.len());
    for character in line.chars() {
        match character {
            '\t' => cleaned.push_str("    "),
            '\u{2007}' | '\u{202f}' => cleaned.push('\u{a0}'),
            '\u{2010}' | '\u{2011}' => cleaned.push('-'),
            character if is_joiner(character) && !has_shaped => {}
            character if is_hint(character) => {}
            character if character.is_control() => cleaned.push(' '),
            '\u{a0}' | '\u{3000}' => cleaned.push(character),
            character if character.is_whitespace() => cleaned.push(' '),
            character => cleaned.push(character),
        }
    }
    cleaned
}

/// Marks that tell a text editor where to break, which way to go and which look to prefer.
fn is_hint(character: char) -> bool {
    matches!(
        character,
        '\u{ad}'
            | '\u{61c}'
            | '\u{200b}'
            | '\u{200e}'..='\u{200f}'
            | '\u{202a}'..='\u{202e}'
            | '\u{2060}'..='\u{206f}'
            | '\u{fe00}'..='\u{fe0f}'
            | '\u{feff}'
    )
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn text_is_cleaned_without_losing_letters() {
        for (line, cleaned) in [
            ("a\tb\u{7}", "a    b "),
            ("1\u{202f}200 \u{20ac}\r", "1\u{a0}200 \u{20ac} "),
            ("co\u{ad}op\u{200b}er\u{2011}ate\u{feff}", "cooper-ate"),
            ("\u{2764}\u{fe0f} \u{200d}x", "\u{2764} x"),
            ("\u{6a9}\u{200c}\u{6a9}", "\u{6a9}\u{200c}\u{6a9}"),
            ("", ""),
        ] {
            assert_eq!(clean(line), cleaned, "{line:?}");
        }
    }

    #[test]
    fn scripts_are_told_apart() {
        assert!(!"Zo\u{eb} \u{141}\u{f3}d\u{17a} \u{8acb}\u{6c42}".chars().any(is_shaped));
        assert!("\u{5d0}\u{628}\u{939}\u{e01}".chars().all(is_shaped));
        assert!("\u{5d0}\u{628}".chars().all(is_right_to_left));
        assert!("\u{b95}\u{1780}".chars().all(is_unsupported));
        assert!("\u{8acb}\u{30b0}".chars().all(can_end_line_after));
    }
}

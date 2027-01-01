//! Amounts of money: whole numbers of minor units, such as cents.
//!
//! Every operation is checked. An amount that does not fit gives `None` and later an error, never
//! a number that wrapped around or was rounded in silence.

use crate::error::CliError;

const MINOR_UNITS_PER_MAJOR: u64 = 100;
const FRACTION_DIGITS: usize = 2;

const _: () = assert!(MINOR_UNITS_PER_MAJOR == 10_u64.pow(FRACTION_DIGITS as u32));

/// Reads `1,234.50` as 123450. The Mac app reads amounts by the same rules.
pub fn parse_minor_units(value: &str) -> Result<i64, CliError> {
    minor_units(value).ok_or_else(|| CliError::invalid_value(format!("Invalid amount: {value}")))
}

/// Writes 123450 as `USD 1234.50`.
#[must_use]
pub fn format_money(minor_units: i64, currency_code: &str) -> String {
    format!("{currency_code} {}", format_amount(minor_units))
}

/// Writes 123450 as `1234.50`.
pub fn format_amount(minor_units: i64) -> String {
    let sign = if minor_units < 0 { "-" } else { "" };
    let magnitude = minor_units.unsigned_abs();
    let major = magnitude / MINOR_UNITS_PER_MAJOR;
    let minor = magnitude % MINOR_UNITS_PER_MAJOR;
    assert_eq!(major * MINOR_UNITS_PER_MAJOR + minor, magnitude);
    format!("{sign}{major}.{minor:02}")
}

/// Adds amounts up. One amount that could not be calculated makes the sum unknown too.
pub fn checked_sum(amounts: impl IntoIterator<Item = Option<i64>>) -> Option<i64> {
    let mut total: i64 = 0;
    for amount in amounts {
        total = total.checked_add(amount?)?;
    }
    Some(total)
}

/// Multiplies an amount by a quantity or a rate, and rounds half away from zero.
///
/// This is where money meets floating point numbers, because the store holds quantities and tax
/// rates as such. The Mac app does the same calculation, so both show the same total.
pub fn checked_rounded_product(minor_units: i64, multiplier: f64) -> Option<i64> {
    // The bounds are powers of two, so they are exact. `i64::MAX` is not, so it is left out.
    const LOWER: f64 = -9_223_372_036_854_775_808.0;
    const UPPER_EXCLUSIVE: f64 = 9_223_372_036_854_775_808.0;
    let product = (minor_units as f64 * multiplier).round();
    // The range has no place for a product that is not a number.
    let fits = (LOWER..UPPER_EXCLUSIVE).contains(&product);
    fits.then_some(product as i64)
}

fn minor_units(value: &str) -> Option<i64> {
    let text = value.trim().replace(',', "");
    let (is_negative, unsigned) = match text.strip_prefix('-') {
        Some(unsigned) => (true, unsigned),
        None => (false, text.strip_prefix('+').unwrap_or(&text)),
    };
    let (major_text, minor_text) = unsigned.split_once('.').unwrap_or((unsigned, ""));
    let major = digits(major_text)?;
    let minor = if minor_text.is_empty() {
        0
    } else {
        if minor_text.len() > FRACTION_DIGITS {
            return None;
        }
        // One digit counts tenths: 12.3 is 12.30.
        let tens = if minor_text.len() < FRACTION_DIGITS { 10 } else { 1 };
        digits(minor_text)? * tens
    };
    assert!(minor < MINOR_UNITS_PER_MAJOR);

    let magnitude = major.checked_mul(MINOR_UNITS_PER_MAJOR)?.checked_add(minor)?;
    if is_negative {
        // Not a negation of the magnitude, because the smallest integer has no positive twin.
        0_i64.checked_sub_unsigned(magnitude)
    } else {
        i64::try_from(magnitude).ok()
    }
}

/// `str::parse` alone would accept a second sign.
fn digits(text: &str) -> Option<u64> {
    let is_digits = !text.is_empty() && text.bytes().all(|byte| byte.is_ascii_digit());
    if is_digits {
        text.parse().ok()
    } else {
        None
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn amounts_survive_a_round_trip() {
        for amount in [0, 1, 9, 10, 99, 100, 101, 123_450, i64::MAX, -1, -100, i64::MIN] {
            let text = format_money(amount, "USD");
            let amount_text = text.strip_prefix("USD ").expect("the code comes first");
            assert_eq!(parse_minor_units(amount_text), Ok(amount), "{text}");
        }
    }

    #[test]
    fn typed_amounts() {
        for (text, amount) in [
            ("1", 100),
            ("1.", 100),
            ("1.5", 150),
            ("1.05", 105),
            (" 1,234.50 ", 123_450),
            ("-0.01", -1),
            ("0", 0),
            ("007", 700),
            ("+5", 500),
            ("-12.3", -1_230),
        ] {
            assert_eq!(parse_minor_units(text), Ok(amount), "{text}");
        }
        for text in [
            "",
            " ",
            "-",
            ".",
            ".5",
            "1.234",
            "1.2.3",
            "+-5",
            "--5",
            "1e3",
            "1 000",
            "$5",
            "abc",
            "1.-5",
            "1.+5",
            "\u{661}",
            "92233720368547758.08",
            "99999999999999999999999",
        ] {
            assert!(parse_minor_units(text).is_err(), "accepted {text:?}");
        }
    }

    #[test]
    fn products_round_half_away_from_zero_and_never_wrap() {
        assert_eq!(checked_rounded_product(333, 0.5), Some(167));
        assert_eq!(checked_rounded_product(-333, 0.5), Some(-167));
        assert_eq!(checked_rounded_product(10_000, 2.0), Some(20_000));
        assert_eq!(checked_rounded_product(i64::MAX, 1.0), None);
        assert_eq!(checked_rounded_product(1, f64::NAN), None);
        assert_eq!(checked_rounded_product(1, f64::INFINITY), None);
        assert_eq!(checked_rounded_product(i64::MIN, 1.0), Some(i64::MIN));
    }

    #[test]
    fn a_sum_is_known_only_if_every_part_is() {
        assert_eq!(checked_sum([]), Some(0));
        assert_eq!(checked_sum([Some(1), Some(2)]), Some(3));
        assert_eq!(checked_sum([Some(1), None]), None);
        assert_eq!(checked_sum([Some(i64::MAX), Some(1)]), None);
    }
}

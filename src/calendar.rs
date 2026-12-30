//! Dates as the store holds them: text such as `2026-02-01T00:00:00Z`.
//!
//! The model keeps the text. Versions before 0.3 accepted a day that does not exist, such as
//! 2026-02-31, and left out checks on the time. Such a store still opens, so reading is lenient
//! here. What a person types now is checked in full by `normalize_date_input`, because the Mac app
//! refuses to open a store with a date that it cannot read.

use crate::error::CliError;
use std::time::{SystemTime, UNIX_EPOCH};

pub const EPOCH_ISO: &str = "1970-01-01T00:00:00Z";

pub const DAY_SECONDS: i64 = 86_400;
const HOUR_SECONDS: i64 = 3_600;
const MINUTE_SECONDS: i64 = 60;

/// The calendar repeats after 400 years.
const ERA_YEARS: i64 = 400;
const ERA_DAYS: i64 = 146_097;

/// From 0000-03-01, where the arithmetic starts, to 1970-01-01.
const EPOCH_DAYS: i64 = 719_468;

const MONTH_NAMES: [&str; 12] =
    ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];

const _: () = assert!(DAY_SECONDS == 24 * HOUR_SECONDS);
const _: () = assert!(HOUR_SECONDS == 60 * MINUTE_SECONDS);

/// The fields are in the order in which dates compare.
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord)]
struct Date {
    year: i64,
    month: i64,
    day: i64,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord)]
struct Moment {
    date: Date,
    day_seconds: i64,
}

pub fn now_iso() -> String {
    // A clock before 1970 is wrong, and the start of 1970 is as good as any other wrong date.
    let elapsed = SystemTime::now().duration_since(UNIX_EPOCH).unwrap_or_default();
    let seconds = i64::try_from(elapsed.as_secs()).unwrap_or(0);
    iso_from_unix_seconds(seconds)
}

/// Accepts `2026-02-01`, `2026-02-01T10:30:00Z` and `2026-02-01T10:30:00+05:30`, and gives the
/// same moment in the one form that the store uses.
pub fn normalize_date_input(value: &str) -> Result<String, CliError> {
    let normalized = parse_strict(value.trim()).ok_or_else(|| {
        CliError::invalid_value(format!("invalid date: {value}; use YYYY-MM-DD or ISO-8601"))
    })?;
    assert!(parse_strict(&normalized).as_ref() == Some(&normalized), "normal form is final");
    Ok(normalized)
}

/// Gives the text back unchanged when it is not a date.
pub fn add_days_iso(value: &str, days: i64) -> String {
    let Some(moment) = parse_moment(value) else {
        return value.to_string();
    };
    let shifted = moment.date.to_days().saturating_add(days);
    iso(Moment { date: Date::from_days(shifted), ..moment })
}

/// Gives the text back unchanged when it is not a date.
pub fn add_seconds_iso(value: &str, seconds: i64) -> String {
    match unix_seconds_from_iso(value) {
        Some(start) => iso_from_unix_seconds(start.saturating_add(seconds)),
        None => value.to_string(),
    }
}

/// How long it is from one date to the next, or `None` if one of them is not a date.
pub fn seconds_between_iso(start: &str, end: &str) -> Option<i64> {
    unix_seconds_from_iso(end)?.checked_sub(unix_seconds_from_iso(start)?)
}

pub fn is_date(value: &str) -> bool {
    parse_moment(value).is_some()
}

pub fn date_before(left: &str, right: &str) -> bool {
    match (parse_moment(left), parse_moment(right)) {
        (Some(left), Some(right)) => left < right,
        _ => left < right,
    }
}

pub fn year_from_date(value: &str) -> Option<i64> {
    parse_date(value).map(|date| date.year)
}

/// Writes `Feb 1, 2026`, as the Mac app does.
pub fn format_date_medium(value: &str) -> String {
    let Some(Date { year, month, day }) = parse_date(value) else {
        return value.to_string();
    };
    let month_index = usize::try_from(month - 1).expect("months count from 1");
    format!("{} {day}, {year}", MONTH_NAMES[month_index])
}

impl Date {
    /// Days since 1970-01-01.
    ///
    /// Howard Hinnant's `days_from_civil`. It counts years from March, so that the leap day is the
    /// last day of the year and the lengths of the months follow a straight line.
    fn to_days(self) -> i64 {
        assert!((1..=12).contains(&self.month));
        assert!((1..=31).contains(&self.day));
        let is_before_march = self.month <= 2;
        let year = if is_before_march { self.year - 1 } else { self.year };
        let month = if is_before_march { self.month + 9 } else { self.month - 3 };

        let era = year.div_euclid(ERA_YEARS);
        let era_year = year.rem_euclid(ERA_YEARS);
        let year_day = (153 * month + 2) / 5 + self.day - 1;
        let era_day = era_year * 365 + era_year / 4 - era_year / 100 + year_day;
        era * ERA_DAYS + era_day - EPOCH_DAYS
    }

    fn from_days(days: i64) -> Self {
        let days = days.saturating_add(EPOCH_DAYS);
        let era = days.div_euclid(ERA_DAYS);
        let era_day = days.rem_euclid(ERA_DAYS);
        let era_year = (era_day - era_day / 1_460 + era_day / 36_524 - era_day / 146_096) / 365;
        assert!((0..ERA_YEARS).contains(&era_year));

        let year_day = era_day - (365 * era_year + era_year / 4 - era_year / 100);
        let month = (5 * year_day + 2) / 153;
        let day = year_day - (153 * month + 2) / 5 + 1;
        let is_before_march = month >= 10;
        let year = era * ERA_YEARS + era_year + i64::from(is_before_march);
        let month = if is_before_march { month - 9 } else { month + 3 };
        assert!((1..=12).contains(&month));
        assert!((1..=31).contains(&day));
        Self { year, month, day }
    }
}

fn iso(moment: Moment) -> String {
    let Moment { date: Date { year, month, day }, day_seconds } = moment;
    let hour = day_seconds / HOUR_SECONDS;
    let minute = day_seconds % HOUR_SECONDS / MINUTE_SECONDS;
    let second = day_seconds % MINUTE_SECONDS;
    format!("{year:04}-{month:02}-{day:02}T{hour:02}:{minute:02}:{second:02}Z")
}

fn iso_from_unix_seconds(seconds: i64) -> String {
    let date = Date::from_days(seconds.div_euclid(DAY_SECONDS));
    iso(Moment { date, day_seconds: seconds.rem_euclid(DAY_SECONDS) })
}

fn unix_seconds_from_iso(value: &str) -> Option<i64> {
    let moment = parse_moment(value)?;
    moment.date.to_days().checked_mul(DAY_SECONDS)?.checked_add(moment.day_seconds)
}

/// Reads the date in the first ten characters and ignores what follows.
fn parse_date(value: &str) -> Option<Date> {
    let text = value.get(..10)?;
    let separators = text.as_bytes();
    if separators[4] != b'-' || separators[7] != b'-' {
        return None;
    }
    let year = digits(text.get(..4)?)?;
    let month = digits(text.get(5..7)?)?;
    let day = digits(text.get(8..)?)?;
    let is_in_range = (1..=12).contains(&month) && (1..=31).contains(&day);
    is_in_range.then_some(Date { year, month, day })
}

/// Reads a date, and the time of day if there is one.
fn parse_moment(value: &str) -> Option<Moment> {
    let date = parse_date(value)?;
    let day_seconds = match value.get(11..19) {
        Some(time) => parse_time(time)?,
        None => 0,
    };
    Some(Moment { date, day_seconds })
}

/// Reads `10:30:00`. The separators are not checked and the fields may run over, because stores
/// from before 0.3 can hold such times.
fn parse_time(time: &str) -> Option<i64> {
    let hour = digits(time.get(..2)?)?;
    let minute = digits(time.get(3..5)?)?;
    let second = digits(time.get(6..8)?)?;
    Some(hour * HOUR_SECONDS + minute * MINUTE_SECONDS + second)
}

fn parse_strict(value: &str) -> Option<String> {
    let date = parse_date(value)?;
    if Date::from_days(date.to_days()) != date {
        // The day does not exist, such as February 31, and would turn into one in March.
        return None;
    }
    if value.len() == 10 {
        return Some(iso(Moment { date, day_seconds: 0 }));
    }
    if value.get(10..11)? != "T" {
        return None;
    }
    let day_seconds = parse_time_strict(value.get(11..19)?)?;
    let offset_seconds = parse_offset(value.get(19..)?)?;
    let start_seconds = date.to_days().checked_mul(DAY_SECONDS)?;
    let text = iso_from_unix_seconds(start_seconds + day_seconds - offset_seconds);
    // Moving to UTC at the very end or start of the calendar can leave the four-digit years.
    parse_date(&text)?;
    Some(text)
}

fn parse_time_strict(time: &str) -> Option<i64> {
    let bytes = time.as_bytes();
    if bytes.len() != 8 || bytes[2] != b':' || bytes[5] != b':' {
        return None;
    }
    let hour = digits(time.get(..2)?)?;
    let minute = digits(time.get(3..5)?)?;
    let second = digits(time.get(6..)?)?;
    let is_in_range = hour < 24 && minute < 60 && second < 60;
    is_in_range.then_some(hour * HOUR_SECONDS + minute * MINUTE_SECONDS + second)
}

/// Reads `Z` or `+05:30`, and gives the seconds east of UTC.
fn parse_offset(offset: &str) -> Option<i64> {
    if offset == "Z" {
        return Some(0);
    }
    let sign = match offset.get(..1)? {
        "+" => 1,
        "-" => -1,
        _ => return None,
    };
    let time = offset.get(1..)?;
    if time.len() != 5 || time.get(2..3)? != ":" {
        return None;
    }
    let hour = digits(time.get(..2)?)?;
    let minute = digits(time.get(3..)?)?;
    let is_in_range = hour < 24 && minute < 60;
    is_in_range.then_some(sign * (hour * HOUR_SECONDS + minute * MINUTE_SECONDS))
}

/// `str::parse` alone would accept a sign.
fn digits(text: &str) -> Option<i64> {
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

    /// Every day from the year 1 to 9999 comes back as itself, and follows the day before it.
    #[test]
    fn days_and_dates_agree() {
        let first = Date { year: 1, month: 1, day: 1 }.to_days();
        let last = Date { year: 9_999, month: 12, day: 31 }.to_days();
        assert_eq!(last - first, 3_652_058);
        let mut previous = Date::from_days(first - 1);
        for days in first..=last {
            let date = Date::from_days(days);
            assert_eq!(date.to_days(), days);
            assert!(date > previous);
            previous = date;
        }
        assert_eq!(Date::from_days(0), Date { year: 1_970, month: 1, day: 1 });
    }

    #[test]
    fn typed_dates_are_checked_in_full() {
        let normalize = |value: &str| normalize_date_input(value).ok();
        let expected = Some("2026-02-01T00:00:00Z".to_string());
        assert_eq!(normalize("2026-02-01"), expected);
        assert_eq!(normalize(" 2026-02-01 "), expected);
        assert_eq!(normalize("2026-02-01T00:00:00Z"), expected);
        assert_eq!(normalize("2026-02-01T05:30:00+05:30"), expected);
        assert_eq!(normalize("2026-01-31T19:00:00-05:00"), expected);
        assert!(normalize("2028-02-29").is_some(), "a leap day");

        for value in [
            "",
            "today",
            "2026-02-29",
            "2026-02-31",
            "2026-04-31",
            "2026-13-01",
            "2026-00-10",
            "2026-01-00",
            "2026-1-1",
            "26-01-01",
            "+026-01-01",
            "2026/01/01",
            "2026-02-01x",
            "2026-02-01T10:00",
            "2026-02-01T10:00:00",
            "2026-02-01T24:00:00Z",
            "2026-02-01T10:60:00Z",
            "2026-02-01T10:00:00.5Z",
            "2026-02-01T10:00:00+5",
            "2026-02-01 10:00:00Z",
            "9999-12-31T23:59:59-01:00",
            "2026-02-0\u{e9}",
        ] {
            assert!(normalize(value).is_none(), "accepted {value:?}");
        }
    }

    #[test]
    fn old_stores_with_impossible_dates_still_work() {
        assert!(is_date("2026-02-31T00:00:00Z"));
        assert_eq!(add_days_iso("2026-02-31T00:00:00Z", 1), "2026-03-04T00:00:00Z");
        assert_eq!(add_days_iso("someday", 1), "someday");
        assert!(date_before("2026-01-01", "2026-01-01T00:00:01Z"));
        assert!(!is_date(""));
    }

    #[test]
    fn far_dates_do_not_overflow() {
        assert_eq!(add_days_iso("9999-12-31T00:00:00Z", 1), "10000-01-01T00:00:00Z");
        let far = add_seconds_iso("9999-12-31T00:00:00Z", i64::MAX);
        assert!(!far.is_empty());
        let far = add_days_iso("9999-12-31T00:00:00Z", i64::MAX);
        assert!(!far.is_empty());
    }
}

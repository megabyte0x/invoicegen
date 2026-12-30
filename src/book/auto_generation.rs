use super::fields::Fields;
use crate::calendar::{add_days_iso, DAY_SECONDS, EPOCH_ISO};
use crate::json::{self, JsonValue};
use crate::limits::AUTO_GENERATION_INTERVAL_DAYS;

const INTERVAL_DAYS_DEFAULT: i64 = 30;

/// When an invoice repeats.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct InvoiceAutoGenerationSettings {
    pub is_enabled: bool,
    pub interval_days: i64,
    pub next_generation_date: String,
}

impl InvoiceAutoGenerationSettings {
    pub fn disabled() -> Self {
        Self {
            is_enabled: false,
            interval_days: INTERVAL_DAYS_DEFAULT,
            next_generation_date: EPOCH_ISO.to_string(),
        }
    }

    pub fn interval_days_clamped(interval_days: i64) -> i64 {
        let interval_days = interval_days
            .clamp(*AUTO_GENERATION_INTERVAL_DAYS.start(), *AUTO_GENERATION_INTERVAL_DAYS.end());
        assert!(interval_days > 0, "an interval always moves forward");
        interval_days
    }

    pub fn date_after(&self, date: &str) -> String {
        add_days_iso(date, Self::interval_days_clamped(self.interval_days))
    }

    pub fn decode(value: &JsonValue) -> Result<Self, String> {
        let fields = Fields::of(value, "autoGeneration")?;
        let interval_days = match fields.integer("intervalDays")? {
            Some(interval_days) => Self::interval_days_clamped(interval_days),
            // The first version counted seconds.
            None => match fields.integer("intervalSeconds")? {
                Some(interval_seconds) => Self::interval_days_from_seconds(interval_seconds),
                None => INTERVAL_DAYS_DEFAULT,
            },
        };
        Ok(Self {
            is_enabled: fields.flag("isEnabled")?.unwrap_or(false),
            interval_days,
            next_generation_date: fields
                .text("nextGenerationDate")?
                .unwrap_or_else(|| EPOCH_ISO.to_string()),
        })
    }

    pub fn encode(&self) -> JsonValue {
        json::object([
            ("intervalDays", json::integer(self.interval_days)),
            ("isEnabled", JsonValue::Bool(self.is_enabled)),
            ("nextGenerationDate", json::string(&self.next_generation_date)),
        ])
    }

    /// Rounds up, so that part of a day never becomes no day at all.
    fn interval_days_from_seconds(interval_seconds: i64) -> i64 {
        let is_partial_day = interval_seconds.rem_euclid(DAY_SECONDS) > 0;
        let interval_days = interval_seconds.div_euclid(DAY_SECONDS) + i64::from(is_partial_day);
        Self::interval_days_clamped(interval_days)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn intervals_in_seconds_round_up_to_days() {
        for (seconds, days) in [
            (i64::MIN, 1),
            (0, 1),
            (1, 1),
            (DAY_SECONDS, 1),
            (DAY_SECONDS + 1, 2),
            (7 * DAY_SECONDS, 7),
            (i64::MAX, 3_650),
        ] {
            assert_eq!(InvoiceAutoGenerationSettings::interval_days_from_seconds(seconds), days);
        }
    }
}

//! Every limit in one place, because everything has one and a limit that is written down can be
//! checked and tested.
//!
//! The Mac app has the same limits under the same names in `Sources/InvoiceCore/Limits.swift`. Both
//! read and write one store file, so a value that one of them accepts and the other refuses would
//! leave a person with a store that only opens in one program. Change both or neither.

use std::ops::RangeInclusive;

/// A store of this size holds hundreds of thousands of invoices. A larger file is not a store, and
/// reading it whole would only take the memory away from other programs.
pub const STORE_SIZE_BYTES_MAX: u64 = 256 * 1_024 * 1_024;

/// The config holds two settings.
pub const CONFIG_SIZE_BYTES_MAX: u64 = 1_024 * 1_024;

/// A store nests five levels deep. The rest is room for fields that a later version may add.
pub const JSON_DEPTH_MAX: u32 = 64;

pub const QUANTITY_MAX: f64 = 1_000_000.0;
pub const MONEY_MINOR_UNITS_MAX: i64 = 100_000_000_000;
pub const TAX_RATE_PERCENT_MAX: f64 = 100.0;

pub const MONEY_MINOR_UNITS: RangeInclusive<i64> = 0..=MONEY_MINOR_UNITS_MAX;
pub const PAYMENT_TERMS_DAYS: RangeInclusive<i64> = 0..=120;
pub const AUTO_GENERATION_INTERVAL_DAYS: RangeInclusive<i64> = 1..=3_650;

/// How many missed invoices one run writes for one source invoice. After a long absence the rest
/// follow in later runs, so that a single run stays short.
pub const AUTOMATIC_INVOICES_PER_RUN_MAX: u32 = 24;

/// Commands nest two levels deep: `invoice list`.
pub const COMMAND_DEPTH_MAX: u32 = 2;

// The largest line amount, with the highest tax on top, must fit in an i64 with room to spare.
// Validation relies on this: inside the limits, the amount of one line can always be calculated.
const _: () = assert!(MONEY_MINOR_UNITS_MAX as i128 * QUANTITY_MAX as i128 * 2 < i64::MAX as i128);
const _: () = assert!(TAX_RATE_PERCENT_MAX as i64 == 100);
const _: () = assert!(CONFIG_SIZE_BYTES_MAX < STORE_SIZE_BYTES_MAX);

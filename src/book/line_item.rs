use super::fields::Fields;
use crate::identifier::new_id;
use crate::json::{self, JsonValue};
use crate::limits::{MONEY_MINOR_UNITS, QUANTITY_MAX, TAX_RATE_PERCENT_MAX};
use crate::money::checked_rounded_product;

/// One line of an invoice.
#[derive(Clone, Debug, PartialEq)]
pub struct InvoiceLineItem {
    pub id: String,
    pub title: String,
    pub details: String,
    pub tax_code: String,
    pub quantity: f64,
    pub unit_price_minor_units: i64,
    pub tax_rate_percent: f64,
}

impl InvoiceLineItem {
    pub fn new(title: String, unit_price_minor_units: i64) -> Self {
        Self {
            id: new_id(),
            title,
            details: String::new(),
            tax_code: String::new(),
            quantity: 1.0,
            unit_price_minor_units,
            tax_rate_percent: 0.0,
        }
    }

    pub fn subtotal_minor_units(&self) -> Option<i64> {
        checked_rounded_product(self.unit_price_minor_units, self.quantity)
    }

    pub fn tax_minor_units(&self) -> Option<i64> {
        checked_rounded_product(self.subtotal_minor_units()?, self.tax_rate_percent / 100.0)
    }

    pub fn total_minor_units(&self) -> Option<i64> {
        self.subtotal_minor_units()?.checked_add(self.tax_minor_units()?)
    }

    /// False for a quantity that is not a number, because no comparison with one is true.
    pub fn quantity_is_valid(&self) -> bool {
        self.quantity > 0.0 && self.quantity <= QUANTITY_MAX
    }

    pub fn unit_price_is_valid(&self) -> bool {
        MONEY_MINOR_UNITS.contains(&self.unit_price_minor_units)
    }

    pub fn tax_rate_is_valid(&self) -> bool {
        (0.0..=TAX_RATE_PERCENT_MAX).contains(&self.tax_rate_percent)
    }

    pub fn amounts_are_valid(&self) -> bool {
        let is_valid =
            self.quantity_is_valid() && self.unit_price_is_valid() && self.tax_rate_is_valid();
        // The limits are chosen so that a line inside them always has a total.
        assert!(!is_valid || self.total_minor_units().is_some());
        is_valid
    }

    pub fn decode(value: &JsonValue) -> Result<Self, String> {
        let fields = Fields::of(value, "line item")?;
        Ok(Self {
            id: fields.text_required("id")?,
            title: fields.text("title")?.unwrap_or_default(),
            details: fields.text("details")?.unwrap_or_default(),
            tax_code: fields.text("taxCode")?.unwrap_or_default(),
            quantity: fields.float("quantity")?.unwrap_or(1.0),
            unit_price_minor_units: fields.integer("unitPriceMinorUnits")?.unwrap_or(0),
            tax_rate_percent: fields.float("taxRatePercent")?.unwrap_or(0.0),
        })
    }

    pub fn encode(&self) -> JsonValue {
        json::object([
            ("details", json::string(&self.details)),
            ("id", json::string(&self.id)),
            ("quantity", json::float(self.quantity)),
            ("taxCode", json::string(&self.tax_code)),
            ("taxRatePercent", json::float(self.tax_rate_percent)),
            ("title", json::string(&self.title)),
            ("unitPriceMinorUnits", json::integer(self.unit_price_minor_units)),
        ])
    }
}

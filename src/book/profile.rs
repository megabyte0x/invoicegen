use super::fields::Fields;
use crate::json::{self, JsonValue};
use crate::limits::PAYMENT_TERMS_DAYS;

/// The person or company that sends the invoices.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct BusinessProfile {
    pub name: String,
    pub email: String,
    pub address: String,
    pub tax_identifier: String,
    pub currency_code: String,
    pub payment_terms_days: i64,
}

impl Default for BusinessProfile {
    fn default() -> Self {
        Self {
            name: "My Business".to_string(),
            email: String::new(),
            address: String::new(),
            tax_identifier: String::new(),
            currency_code: "USD".to_string(),
            payment_terms_days: 14,
        }
    }
}

impl BusinessProfile {
    /// The terms for a new invoice. The store can hold any number, and one far outside the limits
    /// would put the due date in a year that no program can write.
    pub fn payment_terms_days_clamped(&self) -> i64 {
        self.payment_terms_days.clamp(*PAYMENT_TERMS_DAYS.start(), *PAYMENT_TERMS_DAYS.end())
    }

    pub fn decode(value: &JsonValue) -> Result<Self, String> {
        let fields = Fields::of(value, "businessProfile")?;
        let default = Self::default();
        Ok(Self {
            name: fields.text("name")?.unwrap_or(default.name),
            email: fields.text("email")?.unwrap_or(default.email),
            address: fields.text("address")?.unwrap_or(default.address),
            tax_identifier: fields.text("taxIdentifier")?.unwrap_or(default.tax_identifier),
            currency_code: fields.text("currencyCode")?.unwrap_or(default.currency_code),
            payment_terms_days: fields
                .integer("paymentTermsDays")?
                .unwrap_or(default.payment_terms_days),
        })
    }

    pub fn encode(&self) -> JsonValue {
        json::object([
            ("address", json::string(&self.address)),
            ("currencyCode", json::string(&self.currency_code)),
            ("email", json::string(&self.email)),
            ("name", json::string(&self.name)),
            ("paymentTermsDays", json::integer(self.payment_terms_days)),
            ("taxIdentifier", json::string(&self.tax_identifier)),
        ])
    }
}

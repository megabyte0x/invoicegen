use super::fields::Fields;
use crate::calendar::now_iso;
use crate::identifier::new_id;
use crate::json::{self, JsonValue};

/// Money that a client has paid towards an invoice.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Payment {
    pub id: String,
    pub amount_minor_units: i64,
    pub paid_at: String,
    pub reference: String,
    pub notes: String,
}

/// A way to pay, such as a bank account, that invoices can list.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct PaymentAcceptanceDetail {
    pub id: String,
    pub kind: PaymentAcceptanceKind,
    pub label: String,
    pub details: String,
    pub created_at: String,
    pub updated_at: String,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum PaymentAcceptanceKind {
    BankDetails,
    Cryptocurrency,
}

impl Payment {
    pub fn new(amount_minor_units: i64, now: &str) -> Self {
        Self {
            id: new_id(),
            amount_minor_units,
            paid_at: now.to_string(),
            reference: String::new(),
            notes: String::new(),
        }
    }

    pub fn decode(value: &JsonValue) -> Result<Self, String> {
        let fields = Fields::of(value, "payment")?;
        Ok(Self {
            id: fields.text_required("id")?,
            amount_minor_units: fields.integer("amountMinorUnits")?.unwrap_or(0),
            paid_at: fields.text("paidAt")?.unwrap_or_else(now_iso),
            reference: fields.text("reference")?.unwrap_or_default(),
            notes: fields.text("notes")?.unwrap_or_default(),
        })
    }

    pub fn encode(&self) -> JsonValue {
        json::object([
            ("amountMinorUnits", json::integer(self.amount_minor_units)),
            ("id", json::string(&self.id)),
            ("notes", json::string(&self.notes)),
            ("paidAt", json::string(&self.paid_at)),
            ("reference", json::string(&self.reference)),
        ])
    }
}

impl PaymentAcceptanceDetail {
    pub fn new(kind: PaymentAcceptanceKind, now: &str) -> Self {
        let label = match kind {
            PaymentAcceptanceKind::BankDetails => "Bank account",
            PaymentAcceptanceKind::Cryptocurrency => "Crypto wallet",
        };
        Self {
            id: new_id(),
            kind,
            label: label.to_string(),
            details: String::new(),
            created_at: now.to_string(),
            updated_at: now.to_string(),
        }
    }

    pub fn decode(value: &JsonValue) -> Result<Self, String> {
        let fields = Fields::of(value, "payment acceptance detail")?;
        let kind = match fields.text("kind")? {
            Some(name) => PaymentAcceptanceKind::parse(&name)?,
            None => PaymentAcceptanceKind::BankDetails,
        };
        Ok(Self {
            id: fields.text_required("id")?,
            kind,
            label: fields.text("label")?.unwrap_or_default(),
            details: fields.text("details")?.unwrap_or_default(),
            created_at: fields.text("createdAt")?.unwrap_or_else(now_iso),
            updated_at: fields.text("updatedAt")?.unwrap_or_else(now_iso),
        })
    }

    pub fn encode(&self) -> JsonValue {
        json::object([
            ("createdAt", json::string(&self.created_at)),
            ("details", json::string(&self.details)),
            ("id", json::string(&self.id)),
            ("kind", json::string(self.kind.as_str())),
            ("label", json::string(&self.label)),
            ("updatedAt", json::string(&self.updated_at)),
        ])
    }
}

impl PaymentAcceptanceKind {
    pub fn as_str(self) -> &'static str {
        match self {
            Self::BankDetails => "bankDetails",
            Self::Cryptocurrency => "cryptocurrency",
        }
    }

    pub fn label(self) -> &'static str {
        match self {
            Self::BankDetails => "Bank Details",
            Self::Cryptocurrency => "Cryptocurrency",
        }
    }

    /// Reads the name from a store and the name from the command line.
    pub fn parse(name: &str) -> Result<Self, String> {
        match name {
            "bankDetails" | "bank-details" | "bank" => Ok(Self::BankDetails),
            "cryptocurrency" | "crypto" => Ok(Self::Cryptocurrency),
            _ => Err(format!("unknown payment detail kind: {name}")),
        }
    }
}

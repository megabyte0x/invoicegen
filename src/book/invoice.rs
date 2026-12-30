use super::auto_generation::InvoiceAutoGenerationSettings;
use super::fields::Fields;
use super::line_item::InvoiceLineItem;
use super::payment::Payment;
use super::with_references;
use crate::calendar::date_before;
use crate::identifier::new_id;
use crate::json::{self, JsonValue};
use crate::money::checked_sum;

const TERMS_DEFAULT: &str = "Payment due on receipt.";

#[derive(Clone, Debug, PartialEq)]
pub struct Invoice {
    pub id: String,
    pub number: String,
    pub client_id: Option<String>,
    pub project_id: Option<String>,
    pub issue_date: String,
    pub due_date: String,
    pub status: InvoiceStatus,
    pub currency_code: String,
    pub line_items: Vec<InvoiceLineItem>,
    pub payments: Vec<Payment>,
    pub notes: String,
    pub terms: String,
    pub accepted_payment_detail_ids: Vec<String>,
    pub auto_generation: InvoiceAutoGenerationSettings,
    pub created_at: String,
    pub updated_at: String,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum InvoiceStatus {
    Draft,
    Sent,
    Paid,
    Overdue,
    Void,
}

impl Invoice {
    pub fn new(number: String, due_date: String, now: &str) -> Self {
        Self {
            id: new_id(),
            number,
            client_id: None,
            project_id: None,
            issue_date: now.to_string(),
            due_date,
            status: InvoiceStatus::Draft,
            currency_code: "USD".to_string(),
            line_items: Vec::new(),
            payments: Vec::new(),
            notes: String::new(),
            terms: TERMS_DEFAULT.to_string(),
            accepted_payment_detail_ids: Vec::new(),
            auto_generation: InvoiceAutoGenerationSettings::disabled(),
            created_at: now.to_string(),
            updated_at: now.to_string(),
        }
    }

    pub fn subtotal_minor_units(&self) -> Option<i64> {
        checked_sum(self.line_items.iter().map(InvoiceLineItem::subtotal_minor_units))
    }

    pub fn tax_minor_units(&self) -> Option<i64> {
        checked_sum(self.line_items.iter().map(InvoiceLineItem::tax_minor_units))
    }

    pub fn total_minor_units(&self) -> Option<i64> {
        self.subtotal_minor_units()?.checked_add(self.tax_minor_units()?)
    }

    pub fn paid_minor_units(&self) -> Option<i64> {
        checked_sum(self.payments.iter().map(|payment| Some(payment.amount_minor_units)))
    }

    /// What is still to be paid. Paying too much leaves nothing due, not a negative amount.
    pub fn balance_due_minor_units(&self) -> Option<i64> {
        let balance = self.total_minor_units()?.checked_sub(self.paid_minor_units()?)?;
        Some(balance.max(0))
    }

    /// The number as people see it, or the identifier when there is none.
    pub fn display_number(&self) -> &str {
        let number = self.number.trim();
        if number.is_empty() {
            &self.id
        } else {
            number
        }
    }

    /// Two numbers are the same if they differ only in case or in the space around them.
    pub fn number_key(number: &str) -> String {
        number.trim().to_lowercase()
    }

    /// Brings the status in line with the payments and the calendar. A draft stays a draft until
    /// someone sends it or it is paid, and a void invoice stays void.
    pub fn refresh_status(&mut self, now: &str) {
        if self.status == InvoiceStatus::Void {
            return;
        }
        self.updated_at = now.to_string();
        let (Some(total), Some(paid)) = (self.total_minor_units(), self.paid_minor_units()) else {
            // The amounts of a damaged store say nothing about the status, so it stays.
            return;
        };
        let is_paid = total > 0 && paid >= total;
        if is_paid {
            self.status = InvoiceStatus::Paid;
        } else if self.status != InvoiceStatus::Draft {
            self.status = self.status_unpaid(now);
        }
    }

    pub fn mark_unpaid(&mut self, now: &str) {
        if self.status == InvoiceStatus::Void {
            return;
        }
        self.payments.clear();
        self.status = self.status_unpaid(now);
        self.updated_at = now.to_string();
    }

    fn status_unpaid(&self, now: &str) -> InvoiceStatus {
        if date_before(&self.due_date, now) {
            InvoiceStatus::Overdue
        } else {
            InvoiceStatus::Sent
        }
    }

    pub fn decode(value: &JsonValue) -> Result<Self, String> {
        let fields = Fields::of(value, "invoice")?;
        let issue_date = fields.text_required("issueDate")?;
        let created_at = fields.text("createdAt")?.unwrap_or_else(|| issue_date.clone());
        let status = match fields.text("status")? {
            Some(name) => InvoiceStatus::parse(&name)?,
            None => InvoiceStatus::Draft,
        };
        let auto_generation = match fields.value("autoGeneration") {
            Some(value) => InvoiceAutoGenerationSettings::decode(value)?,
            None => InvoiceAutoGenerationSettings::disabled(),
        };
        Ok(Self {
            id: fields.text_required("id")?,
            number: fields.text_required("number")?,
            client_id: fields.reference("clientId")?,
            project_id: fields.reference("projectId")?,
            issue_date,
            due_date: fields.text_required("dueDate")?,
            status,
            currency_code: fields.text("currencyCode")?.unwrap_or_else(|| "USD".to_string()),
            line_items: fields.list("lineItems", InvoiceLineItem::decode)?,
            payments: fields.list("payments", Payment::decode)?,
            notes: fields.text("notes")?.unwrap_or_default(),
            terms: fields.text("terms")?.unwrap_or_else(|| TERMS_DEFAULT.to_string()),
            accepted_payment_detail_ids: fields
                .list("acceptedPaymentDetailIDs", decode_payment_detail_id)?,
            auto_generation,
            updated_at: fields.text("updatedAt")?.unwrap_or_else(|| created_at.clone()),
            created_at,
        })
    }

    pub fn encode(&self) -> JsonValue {
        let payment_detail_ids =
            json::array(&self.accepted_payment_detail_ids, |id| json::string(id));
        let invoice = json::object([
            ("acceptedPaymentDetailIDs", payment_detail_ids),
            ("autoGeneration", self.auto_generation.encode()),
            ("createdAt", json::string(&self.created_at)),
            ("currencyCode", json::string(&self.currency_code)),
            ("dueDate", json::string(&self.due_date)),
            ("id", json::string(&self.id)),
            ("issueDate", json::string(&self.issue_date)),
            ("lineItems", json::array(&self.line_items, InvoiceLineItem::encode)),
            ("notes", json::string(&self.notes)),
            ("number", json::string(&self.number)),
            ("payments", json::array(&self.payments, Payment::encode)),
            ("status", json::string(self.status.as_str())),
            ("terms", json::string(&self.terms)),
            ("updatedAt", json::string(&self.updated_at)),
        ]);
        with_references(invoice, &[("clientId", &self.client_id), ("projectId", &self.project_id)])
    }
}

impl InvoiceStatus {
    pub fn as_str(self) -> &'static str {
        match self {
            Self::Draft => "draft",
            Self::Sent => "sent",
            Self::Paid => "paid",
            Self::Overdue => "overdue",
            Self::Void => "void",
        }
    }

    pub fn label(self) -> &'static str {
        match self {
            Self::Draft => "Draft",
            Self::Sent => "Sent",
            Self::Paid => "Paid",
            Self::Overdue => "Overdue",
            Self::Void => "Void",
        }
    }

    pub fn parse(name: &str) -> Result<Self, String> {
        match name {
            "draft" => Ok(Self::Draft),
            "sent" => Ok(Self::Sent),
            "paid" => Ok(Self::Paid),
            "overdue" => Ok(Self::Overdue),
            "void" => Ok(Self::Void),
            _ => Err(format!("unknown invoice status: {name}")),
        }
    }
}

fn decode_payment_detail_id(value: &JsonValue) -> Result<String, String> {
    match value {
        JsonValue::String(id) => Ok(id.clone()),
        _ => Err("acceptedPaymentDetailIDs in invoice must be a list of text".to_string()),
    }
}

//! Everything in one store: the business, its clients, projects and invoices.

mod auto_generation;
mod automatic;
mod client;
mod fields;
mod invoice;
mod line_item;
mod numbering;
mod payment;
mod profile;
mod project;
mod sample;
mod validation;

pub use auto_generation::InvoiceAutoGenerationSettings;
pub use client::Client;
pub use invoice::{Invoice, InvoiceStatus};
pub use line_item::InvoiceLineItem;
pub use payment::{Payment, PaymentAcceptanceDetail, PaymentAcceptanceKind};
pub use profile::BusinessProfile;
pub use project::Project;

use crate::json::{self, JsonValue};
use fields::Fields;

/// The Mac app writes the same number. A store with a higher one comes from a later version.
pub const SCHEMA_VERSION_CURRENT: i64 = 2;

#[derive(Clone, Debug, Default, PartialEq)]
pub struct InvoiceBook {
    pub business_profile: BusinessProfile,
    pub clients: Vec<Client>,
    pub projects: Vec<Project>,
    pub payment_acceptance_details: Vec<PaymentAcceptanceDetail>,
    pub invoices: Vec<Invoice>,
}

impl InvoiceBook {
    pub fn refresh_invoice_statuses(&mut self, now: &str) {
        for invoice in &mut self.invoices {
            invoice.refresh_status(now);
        }
    }

    pub fn client_for(&self, invoice: &Invoice) -> Option<&Client> {
        self.client(invoice.client_id.as_deref()?)
    }

    pub fn project_for(&self, invoice: &Invoice) -> Option<&Project> {
        self.project(invoice.project_id.as_deref()?)
    }

    pub fn client(&self, id: &str) -> Option<&Client> {
        self.clients.iter().find(|client| client.id == id)
    }

    pub fn project(&self, id: &str) -> Option<&Project> {
        self.projects.iter().find(|project| project.id == id)
    }

    pub fn payment_acceptance_detail(&self, id: &str) -> Option<&PaymentAcceptanceDetail> {
        self.payment_acceptance_details.iter().find(|detail| detail.id == id)
    }

    /// Reads a store of any earlier version. A store of a later version is refused: this version
    /// would drop the fields it does not know, and the next save would make that permanent.
    pub fn decode(value: &JsonValue) -> Result<Self, String> {
        let fields = Fields::of(value, "store root")?;
        let schema_version = fields.integer("schemaVersion")?.unwrap_or(SCHEMA_VERSION_CURRENT);
        if schema_version > SCHEMA_VERSION_CURRENT {
            return Err(format!(
                "this store has format {schema_version}, which is newer than format \
                 {SCHEMA_VERSION_CURRENT}; update InvoiceGen to open it"
            ));
        }
        let business_profile = match fields.value("businessProfile") {
            Some(value) => BusinessProfile::decode(value)?,
            None => BusinessProfile::default(),
        };
        Ok(Self {
            business_profile,
            clients: fields.list("clients", Client::decode)?,
            projects: fields.list("projects", Project::decode)?,
            payment_acceptance_details: fields
                .list("paymentAcceptanceDetails", PaymentAcceptanceDetail::decode)?,
            invoices: fields.list("invoices", Invoice::decode)?,
        })
    }

    pub fn encode(&self) -> JsonValue {
        let payment_details =
            json::array(&self.payment_acceptance_details, PaymentAcceptanceDetail::encode);
        json::object([
            ("businessProfile", self.business_profile.encode()),
            ("clients", json::array(&self.clients, Client::encode)),
            ("invoices", json::array(&self.invoices, Invoice::encode)),
            ("paymentAcceptanceDetails", payment_details),
            ("projects", json::array(&self.projects, Project::encode)),
            ("schemaVersion", json::integer(SCHEMA_VERSION_CURRENT)),
        ])
    }
}

/// Adds the references that are set. The Mac app leaves the others out too.
fn with_references(object: JsonValue, references: &[(&str, &Option<String>)]) -> JsonValue {
    let JsonValue::Object(mut entries) = object else {
        unreachable!("only objects have references");
    };
    for (key, id) in references {
        if let Some(id) = id {
            let replaced = entries.insert((*key).to_string(), json::string(id));
            assert!(replaced.is_none(), "two entries share the key {key}");
        }
    }
    JsonValue::Object(entries)
}

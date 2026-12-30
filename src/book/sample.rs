//! The book that `seed-sample` writes, for trying the tool out. The Mac app has the same one.

use super::{
    BusinessProfile, Client, Invoice, InvoiceBook, InvoiceLineItem, InvoiceStatus,
    PaymentAcceptanceDetail, PaymentAcceptanceKind, Project,
};
use crate::calendar::{add_days_iso, year_from_date};

impl InvoiceBook {
    pub fn sample(now: &str) -> Self {
        let clients = sample_clients(now);
        let project = sample_project(&clients[0], now);
        let payment_details = sample_payment_details(now);
        let invoices = sample_invoices(&clients, &project, &payment_details, now);
        let mut book = Self {
            business_profile: BusinessProfile {
                name: "Local Invoice Creative".to_string(),
                email: "hello@localinvoice.local".to_string(),
                address: "Local-only business profile".to_string(),
                tax_identifier: "TAX-LOCAL".to_string(),
                currency_code: "USD".to_string(),
                payment_terms_days: 14,
            },
            clients: clients.to_vec(),
            projects: vec![project],
            payment_acceptance_details: payment_details.to_vec(),
            invoices,
        };
        book.refresh_invoice_statuses(now);
        assert!(book.validate_for_save().is_ok(), "the sample can be saved");
        book
    }
}

fn sample_clients(now: &str) -> [Client; 2] {
    let mut studio = Client::new("Northstar Studio".to_string(), now);
    studio.company = "Northstar Studio LLC".to_string();
    studio.email = "accounts@northstar.example".to_string();
    studio.address = "12 Market Street\nSan Francisco, CA".to_string();
    studio.notes = "Prefers monthly billing with itemized project notes.".to_string();

    let mut person = Client::new("Avery Patel".to_string(), now);
    person.company = "Patel Works".to_string();
    person.email = "avery@patel.example".to_string();
    person.address = "88 Lake Road\nAustin, TX".to_string();
    person.notes = "Pays by bank transfer.".to_string();
    [studio, person]
}

fn sample_project(client: &Client, now: &str) -> Project {
    let mut project = Project::new("Brand refresh".to_string(), "USD".to_string(), now);
    project.client_id = Some(client.id.clone());
    project.summary = "Identity system, landing page direction, and launch assets.".to_string();
    project.hourly_rate_minor_units = 12_500;
    project
}

fn sample_payment_details(now: &str) -> [PaymentAcceptanceDetail; 2] {
    let mut bank = PaymentAcceptanceDetail::new(PaymentAcceptanceKind::BankDetails, now);
    bank.label = "Primary business account".to_string();
    bank.details = "Bank: Example Federal Bank\nAccount: 123456789\nRouting: 987654321".to_string();

    let mut wallet = PaymentAcceptanceDetail::new(PaymentAcceptanceKind::Cryptocurrency, now);
    wallet.label = "USDC wallet".to_string();
    wallet.details = "USDC on Base: 0x1234abcd5678ef901234abcd5678ef901234abcd".to_string();
    [bank, wallet]
}

fn sample_invoices(
    clients: &[Client; 2],
    project: &Project,
    payment_details: &[PaymentAcceptanceDetail; 2],
    now: &str,
) -> Vec<Invoice> {
    let year = year_from_date(now).expect("the clock gives a date");
    let [bank, wallet] = payment_details;

    let mut current = Invoice::new(format!("INV-{year}-0001"), add_days_iso(now, 14), now);
    current.client_id = Some(clients[0].id.clone());
    current.project_id = Some(project.id.clone());
    current.status = InvoiceStatus::Sent;
    current.line_items = vec![
        sample_item("Discovery workshop", "Stakeholder interviews and synthesis", 150_000),
        sample_item("Design direction", "Visual territory and component starter kit", 280_000),
    ];
    current.notes = "Thank you for the continued partnership.".to_string();
    current.terms = "Net 14.".to_string();
    current.accepted_payment_detail_ids = vec![bank.id.clone(), wallet.id.clone()];

    let mut late = Invoice::new(format!("INV-{year}-0002"), add_days_iso(now, -4), now);
    late.client_id = Some(clients[1].id.clone());
    late.issue_date = add_days_iso(now, -18);
    late.status = InvoiceStatus::Sent;
    late.line_items = vec![sample_item("Retainer", "June advisory retainer", 220_000)];
    late.terms = "Net 14.".to_string();
    late.accepted_payment_detail_ids = vec![bank.id.clone()];
    vec![current, late]
}

fn sample_item(title: &str, details: &str, unit_price_minor_units: i64) -> InvoiceLineItem {
    let mut item = InvoiceLineItem::new(title.to_string(), unit_price_minor_units);
    item.details = details.to_string();
    item
}

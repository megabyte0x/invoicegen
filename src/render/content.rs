//! Decides what an invoice says on paper and in which order.
//!
//! The Mac app says the same in `InvoiceDocumentPaginator.swift`, with one difference: here the
//! amounts stand right below the items, so that the sum is never alone on a second page.

use super::amounts::{format_quantity, Amounts};
use super::block::{
    Align, Block, Column, Content, Overflow, Rule, Section, Shade, Style, Text, BODY, BODY_STRONG,
    BODY_WIDTH_POINTS, BUSINESS_NAME, CAPTION, CAPTION_STRONG, INVOICE_TITLE, ITEM, LABEL,
    TABLE_HEADER,
};
use crate::book::{Invoice, InvoiceBook, InvoiceLineItem};
use crate::calendar::format_date_medium;
use crate::money::{format_amount, format_money};

const TABLE_PADDING_POINTS: f64 = 8.0;
const TABLE_SPACING_POINTS: f64 = 6.0;
const CODE_WIDTH_POINTS: f64 = 66.0;
const QUANTITY_WIDTH_POINTS: f64 = 42.0;
const UNIT_PRICE_WIDTH_POINTS: f64 = 82.0;
const TAX_WIDTH_POINTS: f64 = 42.0;
const TOTAL_WIDTH_POINTS: f64 = 90.0;
const SUMMARY_WIDTH_POINTS: f64 = 220.0;
const SUMMARY_LABEL_WIDTH_POINTS: f64 = 84.0;

const RULE_SHADE: Shade = 0.85;
const TABLE_HEADER_SHADE: Shade = 0.94;

const _: () = assert!(SUMMARY_LABEL_WIDTH_POINTS < SUMMARY_WIDTH_POINTS);
const _: () = assert!(SUMMARY_WIDTH_POINTS < BODY_WIDTH_POINTS);

pub fn invoice_content(invoice: &Invoice, book: &InvoiceBook, amounts: &Amounts) -> Content {
    assert_eq!(amounts.line_totals.len(), invoice.line_items.len());
    // The column takes room from the descriptions, so it is only there when a line uses it.
    let shows_codes = invoice.line_items.iter().any(|item| !item.tax_code.trim().is_empty());
    let mut sections = vec![identity(invoice, book), billing(invoice, book)];
    for (item, total) in invoice.line_items.iter().zip(&amounts.line_totals) {
        sections.push(line_item(item, *total, shows_codes));
    }
    sections.push(summary(amounts, &invoice.currency_code));
    sections.extend(titled_text("Notes", &invoice.notes));
    sections.extend(titled_text("Terms & Conditions", &invoice.terms));
    sections.extend(payment_details(invoice, book));
    Content { table_header: table_header(shows_codes), sections }
}

fn identity(invoice: &Invoice, book: &InvoiceBook) -> Section {
    let business = &book.business_profile;
    let tax_identifier = match business.tax_identifier.as_str() {
        "" => String::new(),
        identifier => format!("Tax ID: {identifier}"),
    };
    let sender = texts(
        4.0,
        [
            (&business.name, BUSINESS_NAME),
            (&business.email, CAPTION),
            (&business.address, CAPTION),
            (&tax_identifier, CAPTION),
        ],
    );
    let title = texts(2.0, [("INVOICE", INVOICE_TITLE), (invoice.number.as_str(), BODY)]);
    let rule = Rule { gap_before_points: 20.0, left_points: 0.0, shade: RULE_SHADE };
    Section::of(Block {
        rule: Some(rule),
        padding_bottom_points: 20.0,
        ..Block::two_columns(330.0, sender, title)
    })
}

fn billing(invoice: &Invoice, book: &InvoiceBook) -> Section {
    let client = book.client_for(invoice);
    let field = |value: Option<&String>| value.cloned().unwrap_or_default();
    let project = match book.project_for(invoice).map(|project| project.name.as_str()) {
        None | Some("") => String::new(),
        Some(name) => format!("Project: {name}"),
    };
    let recipient = texts(
        4.0,
        [
            ("BILL TO", LABEL),
            (client.map_or("Unassigned client", |client| client.name.as_str()), BODY_STRONG),
            (&field(client.map(|client| &client.company)), BODY),
            (&field(client.map(|client| &client.address)), BODY),
            (&field(client.map(|client| &client.email)), BODY),
            (&project, BODY),
        ],
    );
    let issue_date = format!("Issue Date: {}", format_date_medium(&invoice.issue_date));
    let due_date = format!("Due Date: {}", format_date_medium(&invoice.due_date));
    let dates = texts(6.0, [(&issue_date, BODY), (&due_date, BODY_STRONG)]);
    let block = Block::two_columns(320.0, recipient, dates);
    Section::of(Block { padding_bottom_points: 22.0, ..block })
}

fn table_header(shows_codes: bool) -> Block {
    let titles = ["Description", "Code", "Qty", "Unit Price", "Tax", "Total"];
    let cells = titles.map(|title| texts(0.0, [(title, TABLE_HEADER)]));
    Block {
        background: Some(TABLE_HEADER_SHADE),
        padding_top_points: 10.0,
        ..table_block(cells, shows_codes)
    }
}

fn line_item(item: &InvoiceLineItem, total_minor_units: i64, shows_codes: bool) -> Section {
    let amount = |text: String, style: Style| texts(0.0, [(text.as_str(), style)]);
    // The code is smaller than the title next to it and has to stand on the same line.
    let mut code = texts(0.0, [(item.tax_code.trim(), CAPTION)]);
    if let Some(code) = code.first_mut() {
        code.gap_before_points = 2.0;
    }
    let cells = [
        texts(2.0, [(&item.title, ITEM), (&item.details, CAPTION)]),
        code,
        amount(format_quantity(item.quantity), ITEM),
        amount(format_amount(item.unit_price_minor_units), ITEM),
        amount(format!("{}%", format_quantity(item.tax_rate_percent)), ITEM),
        amount(format_amount(total_minor_units), BODY_STRONG),
    ];
    let block = table_block(cells, shows_codes);
    Section { is_table_row: true, ..Section::of(Block { padding_top_points: 10.0, ..block }) }
}

/// Puts six cells in the columns of the table. Without codes, the description gets their room.
fn table_block(cells: [Vec<Text>; 6], shows_codes: bool) -> Block {
    let code_width_points =
        if shows_codes { CODE_WIDTH_POINTS + TABLE_SPACING_POINTS } else { 0.0 };
    let amounts_width_points = QUANTITY_WIDTH_POINTS
        + UNIT_PRICE_WIDTH_POINTS
        + TAX_WIDTH_POINTS
        + TOTAL_WIDTH_POINTS
        + 4.0 * TABLE_SPACING_POINTS;
    let description_width_points =
        BODY_WIDTH_POINTS - 2.0 * TABLE_PADDING_POINTS - code_width_points - amounts_width_points;
    assert!(description_width_points > 0.0, "the columns leave room for a description");

    let layout = [
        (description_width_points, Align::Left, Overflow::Wrap),
        (CODE_WIDTH_POINTS, Align::Left, Overflow::Wrap),
        (QUANTITY_WIDTH_POINTS, Align::Center, Overflow::Shrink),
        (UNIT_PRICE_WIDTH_POINTS, Align::Right, Overflow::Shrink),
        (TAX_WIDTH_POINTS, Align::Right, Overflow::Shrink),
        (TOTAL_WIDTH_POINTS, Align::Right, Overflow::Shrink),
    ];
    let mut columns: Vec<Column> = Vec::with_capacity(layout.len());
    let mut left_points = TABLE_PADDING_POINTS;
    for (index, ((width_points, align, overflow), texts)) in
        layout.into_iter().zip(cells).enumerate()
    {
        let is_code = index == 1;
        if is_code && !shows_codes {
            continue;
        }
        columns.push(Column { left_points, width_points, align, overflow, texts });
        left_points += width_points + TABLE_SPACING_POINTS;
    }
    let rule = Rule { gap_before_points: 10.0, left_points: 0.0, shade: RULE_SHADE };
    Block { rule: Some(rule), ..Block::of(columns) }
}

fn titled_text(title: &str, body: &str) -> Option<Section> {
    let content = texts(4.0, [(title, LABEL), (body, CAPTION)]);
    let block = Block { padding_top_points: 12.0, ..Block::one_column(content) };
    (!body.trim().is_empty()).then(|| Section::of(block))
}

fn payment_details(invoice: &Invoice, book: &InvoiceBook) -> Vec<Section> {
    let details = invoice
        .accepted_payment_detail_ids
        .iter()
        .filter_map(|id| book.payment_acceptance_detail(id));
    let section = |(index, detail): (usize, &crate::book::PaymentAcceptanceDetail)| {
        let heading = if index == 0 { "Payment Acceptance" } else { "" };
        let title = format!("{}: {}", detail.kind.label(), detail.label);
        let mut content =
            texts(4.0, [(heading, LABEL), (&title, CAPTION_STRONG), (&detail.details, CAPTION)]);
        if let Some(body) = content.last_mut() {
            body.gap_before_points = 2.0;
        }
        Section::of(Block { padding_top_points: 12.0, ..Block::one_column(content) })
    };
    details.enumerate().map(section).collect()
}

fn summary(amounts: &Amounts, currency_code: &str) -> Section {
    let row = |label: &str, minor_units: i64, styles: (Style, Style)| {
        let left_points = BODY_WIDTH_POINTS - SUMMARY_WIDTH_POINTS;
        let value = format_money(minor_units, currency_code);
        Block::of(vec![
            Column {
                left_points,
                width_points: SUMMARY_LABEL_WIDTH_POINTS,
                align: Align::Left,
                overflow: Overflow::Shrink,
                texts: texts(0.0, [(label, styles.0)]),
            },
            Column {
                left_points: left_points + SUMMARY_LABEL_WIDTH_POINTS,
                width_points: SUMMARY_WIDTH_POINTS - SUMMARY_LABEL_WIDTH_POINTS,
                align: Align::Right,
                overflow: Overflow::Shrink,
                texts: texts(0.0, [(value.as_str(), styles.1)]),
            },
        ])
    };
    let mut blocks = vec![
        Block { padding_top_points: 14.0, ..row("Subtotal", amounts.subtotal, (BODY, ITEM)) },
        Block { padding_top_points: 5.0, ..row("Tax", amounts.tax, (BODY, ITEM)) },
    ];
    if amounts.paid > 0 {
        let paid = row("Amount Paid", amounts.paid, (BODY, ITEM));
        blocks.push(Block { padding_top_points: 5.0, ..paid });
    }
    if let Some(last) = blocks.last_mut() {
        let left_points = BODY_WIDTH_POINTS - SUMMARY_WIDTH_POINTS;
        last.rule = Some(Rule { gap_before_points: 9.0, left_points, shade: 0.8 });
    }
    let balance = row("Balance Due", amounts.balance, (BODY_STRONG, BODY_STRONG));
    blocks.push(Block { padding_top_points: 9.0, padding_bottom_points: 4.0, ..balance });
    Section { blocks, is_table_row: false }
}

/// Leaves out what is empty, and puts a gap between the others.
fn texts<const COUNT: usize>(gap_points: f64, parts: [(&str, Style); COUNT]) -> Vec<Text> {
    let mut texts: Vec<Text> = Vec::with_capacity(COUNT);
    for (content, style) in parts {
        let content = content.trim_end();
        if !content.trim().is_empty() {
            let gap_before_points = if texts.is_empty() { 0.0 } else { gap_points };
            texts.push(Text { content: content.to_string(), style, gap_before_points });
        }
    }
    texts
}

impl Section {
    fn of(block: Block) -> Self {
        Self { blocks: vec![block], is_table_row: false }
    }
}

impl Block {
    fn of(columns: Vec<Column>) -> Self {
        Self {
            columns,
            background: None,
            padding_top_points: 0.0,
            rule: None,
            padding_bottom_points: 0.0,
        }
    }

    fn one_column(texts: Vec<Text>) -> Self {
        Self::of(vec![Column {
            left_points: 0.0,
            width_points: BODY_WIDTH_POINTS,
            align: Align::Left,
            overflow: Overflow::Wrap,
            texts,
        }])
    }

    /// The right column takes what the left one leaves, less a gap.
    fn two_columns(left_width_points: f64, left: Vec<Text>, right: Vec<Text>) -> Self {
        const SPACING_POINTS: f64 = 20.0;
        let left_points = left_width_points + SPACING_POINTS;
        assert!(left_points < BODY_WIDTH_POINTS);
        let column = |left_points, width_points, align, texts| Column {
            left_points,
            width_points,
            align,
            overflow: Overflow::Wrap,
            texts,
        };
        Self::of(vec![
            column(0.0, left_width_points, Align::Left, left),
            column(left_points, BODY_WIDTH_POINTS - left_points, Align::Right, right),
        ])
    }
}

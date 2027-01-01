//! What a page is made of, before anyone knows where it goes.
//!
//! The sizes and the shades follow the Mac app, in `InvoiceDocumentMetrics.swift` and
//! `InvoiceDocumentTextStyle.swift`, so that invoices from both programs look alike.

use super::fonts::Weight;

pub const PAGE_WIDTH_POINTS: f64 = 612.0;
pub const PAGE_HEIGHT_POINTS: f64 = 792.0;
pub const PAGE_MARGIN_POINTS: f64 = 36.0;
pub const BODY_WIDTH_POINTS: f64 = PAGE_WIDTH_POINTS - 2.0 * PAGE_MARGIN_POINTS;
pub const PAGE_NUMBER_HEIGHT_POINTS: f64 = 22.0;
/// What is left of a page for the invoice itself.
pub const FLOW_HEIGHT_POINTS: f64 =
    PAGE_HEIGHT_POINTS - 2.0 * PAGE_MARGIN_POINTS - PAGE_NUMBER_HEIGHT_POINTS;
pub const RULE_HEIGHT_POINTS: f64 = 1.0;

const _: () = assert!(BODY_WIDTH_POINTS > 0.0);
const _: () = assert!(FLOW_HEIGHT_POINTS > INVOICE_TITLE.line_height_points);

/// Black is 0 and white is 1.
pub type Shade = f64;

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Style {
    pub weight: Weight,
    pub size_points: f64,
    pub line_height_points: f64,
    pub shade: Shade,
}

const fn style(weight: Weight, size_points: f64, line_height_points: f64, shade: Shade) -> Style {
    Style { weight, size_points, line_height_points, shade }
}

pub const BUSINESS_NAME: Style = style(Weight::Bold, 20.0, 24.0, 0.0);
pub const INVOICE_TITLE: Style = style(Weight::Bold, 28.0, 34.0, 0.0);
pub const BODY: Style = style(Weight::Regular, 13.0, 17.0, 0.35);
pub const BODY_STRONG: Style = style(Weight::Bold, 13.0, 17.0, 0.0);
pub const LABEL: Style = style(Weight::Bold, 11.0, 14.0, 0.45);
pub const CAPTION: Style = style(Weight::Regular, 11.0, 14.0, 0.35);
pub const CAPTION_STRONG: Style = style(Weight::Bold, 11.0, 14.0, 0.0);
pub const TABLE_HEADER: Style = style(Weight::Bold, 11.0, 14.0, 0.35);
pub const ITEM: Style = style(Weight::Regular, 13.0, 17.0, 0.0);
pub const PAGE_NUMBER: Style = style(Weight::Regular, 10.0, 14.0, 0.45);

/// Text in one style. It may have line breaks, and long lines are wrapped.
#[derive(Clone, Debug)]
pub struct Text {
    pub content: String,
    pub style: Style,
    pub gap_before_points: f64,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Align {
    Left,
    Center,
    Right,
}

/// What happens to text that is wider than its column.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Overflow {
    Wrap,
    /// For amounts, which must stay whole and on one line.
    Shrink,
}

/// Texts below each other. The position counts from the left margin.
#[derive(Clone, Debug)]
pub struct Column {
    pub left_points: f64,
    pub width_points: f64,
    pub align: Align,
    pub overflow: Overflow,
    pub texts: Vec<Text>,
}

/// A horizontal line across part of the body.
#[derive(Clone, Copy, Debug)]
pub struct Rule {
    pub gap_before_points: f64,
    pub left_points: f64,
    pub shade: Shade,
}

/// Columns next to each other, with a rule below them if there is one.
#[derive(Clone, Debug)]
pub struct Block {
    pub columns: Vec<Column>,
    pub background: Option<Shade>,
    pub padding_top_points: f64,
    pub rule: Option<Rule>,
    pub padding_bottom_points: f64,
}

/// Blocks that stay together on one page, if one page can hold them.
#[derive(Clone, Debug)]
pub struct Section {
    pub blocks: Vec<Block>,
    /// Sections of the table need its header above them on every page.
    pub is_table_row: bool,
}

/// Everything an invoice says, in order.
#[derive(Clone, Debug)]
pub struct Content {
    pub table_header: Block,
    pub sections: Vec<Section>,
}

impl Content {
    pub fn blocks(&self) -> impl Iterator<Item = &Block> {
        let blocks = self.sections.iter().flat_map(|section| &section.blocks);
        std::iter::once(&self.table_header).chain(blocks)
    }

    pub fn texts(&self) -> impl Iterator<Item = &Text> {
        self.blocks().flat_map(|block| &block.columns).flat_map(|column| &column.texts)
    }
}

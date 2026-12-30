//! What a command prints: text for people, and TSV, CSV or JSON for programs.

use crate::json::{self, JsonValue};

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum OutputFormat {
    Text,
    Tsv,
    Csv,
    Json,
}

impl OutputFormat {
    /// The names that the command line accepts. `plain` is another word for `text`.
    pub const NAMES: [&'static str; 5] = ["text", "plain", "tsv", "csv", "json"];

    pub fn parse(name: &str) -> Option<Self> {
        match name {
            "text" | "plain" => Some(Self::Text),
            "tsv" => Some(Self::Tsv),
            "csv" => Some(Self::Csv),
            "json" => Some(Self::Json),
            _ => None,
        }
    }

    pub fn as_str(self) -> &'static str {
        match self {
            Self::Text => "text",
            Self::Tsv => "tsv",
            Self::Csv => "csv",
            Self::Json => "json",
        }
    }
}

/// Rows under column names. Every row has a field for every column.
pub struct Table<const COLUMNS: usize> {
    names: [&'static str; COLUMNS],
    rows: Vec<[String; COLUMNS]>,
}

impl<const COLUMNS: usize> Table<COLUMNS> {
    pub fn new(names: [&'static str; COLUMNS], rows: Vec<[String; COLUMNS]>) -> Self {
        assert!(names.iter().all(|name| !name.is_empty()));
        Self { names, rows }
    }

    pub fn to_csv(&self) -> String {
        self.to_text(",", csv_field)
    }

    pub fn to_tsv(&self) -> String {
        self.to_text("\t", tsv_field)
    }

    fn to_text(&self, separator: &str, field: impl Fn(&str) -> String) -> String {
        let mut output = String::new();
        let names = self.names.map(&field);
        output.push_str(&names.join(separator));
        output.push('\n');
        for row in &self.rows {
            let fields: Vec<String> = row.iter().map(|value| field(value)).collect();
            output.push_str(&fields.join(separator));
            output.push('\n');
        }
        output
    }
}

/// A list of things: one table for programs, the same rows under friendlier names for people, and
/// JSON that can hold more than the table shows.
pub struct Listing<const COLUMNS: usize> {
    pub names: [&'static str; COLUMNS],
    pub titles: [&'static str; COLUMNS],
    pub rows: Vec<[String; COLUMNS]>,
    pub json: JsonValue,
}

impl<const COLUMNS: usize> Listing<COLUMNS> {
    pub fn render(self, format: OutputFormat) -> String {
        match format {
            OutputFormat::Json => json::stringify_pretty(&self.json),
            OutputFormat::Csv => Table::new(self.names, self.rows).to_csv(),
            OutputFormat::Tsv => Table::new(self.names, self.rows).to_tsv(),
            OutputFormat::Text => {
                let mut output = self.titles.join("\t");
                output.push('\n');
                for row in &self.rows {
                    output.push_str(&row.join("\t"));
                    output.push('\n');
                }
                output
            }
        }
    }
}

/// Named values: a table with one row for each, JSON with one entry for each, or a text of its own.
pub struct Facts<'a, const COUNT: usize> {
    pub names: [&'static str; 2],
    pub values: [(&'static str, JsonValue); COUNT],
    pub text: &'a str,
}

impl<const COUNT: usize> Facts<'_, COUNT> {
    pub fn render(self, format: OutputFormat) -> String {
        let rows = |values: &[(&'static str, JsonValue); COUNT]| {
            values.iter().map(|(name, value)| [(*name).to_string(), plain(value)]).collect()
        };
        match format {
            OutputFormat::Json => json::stringify_pretty(&json::object(self.values)),
            OutputFormat::Csv => Table::new(self.names, rows(&self.values)).to_csv(),
            OutputFormat::Tsv => Table::new(self.names, rows(&self.values)).to_tsv(),
            OutputFormat::Text => self.text.to_string(),
        }
    }
}

fn plain(value: &JsonValue) -> String {
    match value {
        JsonValue::String(text) | JsonValue::Number(text) => text.clone(),
        _ => unreachable!("a fact is text or a number"),
    }
}

fn csv_field(value: &str) -> String {
    if value.contains([',', '"', '\n', '\r']) {
        format!("\"{}\"", value.replace('"', "\"\""))
    } else {
        value.to_string()
    }
}

/// TSV has no quotes, so a field cannot hold what separates fields and rows.
fn tsv_field(value: &str) -> String {
    value.replace(['\t', '\n', '\r'], " ")
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn fields_cannot_break_a_table() {
        let row = ["a,b".to_string(), "say \"hi\"\n".to_string(), "tab\there".to_string()];
        let table = Table::new(["one", "two", "three"], vec![row]);
        assert_eq!(table.to_csv(), "one,two,three\n\"a,b\",\"say \"\"hi\"\"\n\",tab\there\n");
        assert_eq!(table.to_tsv(), "one\ttwo\tthree\na,b\tsay \"hi\" \ttab here\n");
    }

    #[test]
    fn every_name_of_a_format_is_understood() {
        for name in OutputFormat::NAMES {
            let format = OutputFormat::parse(name).expect(name);
            assert_eq!(OutputFormat::parse(format.as_str()), Some(format));
        }
        assert_eq!(OutputFormat::parse("xml"), None);
    }
}

//! JSON, read and written without recursion.
//!
//! A store is data from outside, so how deep it nests is not ours to decide. A parser that calls
//! itself for each level lets a small file of brackets use up the stack, and the program then dies
//! without a word. Here the open arrays and objects are a list on the heap with a fixed bound.
//!
//! Numbers keep their text. An amount of money then never passes through a floating point number on
//! its way from one store to the next.

use crate::limits::JSON_DEPTH_MAX;
use std::collections::{btree_map, BTreeMap};
use std::fmt::Write;
use std::slice;

pub type JsonObject = BTreeMap<String, JsonValue>;

const INDENT_COLUMNS: usize = 2;

/// Integers up to this size have an exact floating point form.
const FLOAT_INTEGER_MAX: f64 = 9_007_199_254_740_992.0;

#[derive(Clone, Debug, PartialEq)]
pub enum JsonValue {
    Null,
    Bool(bool),
    Number(String),
    String(String),
    Array(Vec<JsonValue>),
    Object(JsonObject),
}

impl JsonValue {
    /// Reads `2` and also `2.0`, as the Mac app does. Anything with a fraction is no integer.
    pub fn as_i64(&self) -> Option<i64> {
        let Self::Number(text) = self else {
            return None;
        };
        if let Ok(integer) = text.parse::<i64>() {
            return Some(integer);
        }
        let float = text.parse::<f64>().ok()?;
        let is_exact = float.fract() == 0.0 && float.abs() <= FLOAT_INTEGER_MAX;
        is_exact.then_some(float as i64)
    }

    pub fn as_f64(&self) -> Option<f64> {
        match self {
            Self::Number(text) => text.parse().ok(),
            _ => None,
        }
    }
}

/// Parses one document. The error is a sentence with the position, for a person who edits the file.
pub fn parse(text: &str) -> Result<JsonValue, String> {
    let mut parser = Parser { text, position: 0 };
    let value = parser.document()?;
    parser.skip_whitespace();
    if parser.position < text.len() {
        return Err(format!("unexpected trailing JSON at byte {}", parser.position));
    }
    assert_eq!(parser.position, text.len());
    Ok(value)
}

/// Writes a document with sorted keys and two spaces for each level, as the Mac app does.
pub fn stringify_pretty(value: &JsonValue) -> String {
    let mut output = String::new();
    let mut open: Vec<Cursor> = Vec::new();
    write_opening(value, &mut open, &mut output);

    // Each turn writes one element or closes one container, so the loop ends with the document.
    while let Some(cursor) = open.last_mut() {
        let is_first = cursor.is_first;
        cursor.is_first = false;
        if let Some((key, value)) = cursor.next() {
            output.push_str(if is_first { "\n" } else { ",\n" });
            write_indentation(open.len(), &mut output);
            if let Some(key) = key {
                write_string(key, &mut output);
                output.push_str(": ");
            }
            write_opening(value, &mut open, &mut output);
        } else {
            let closing = cursor.closing;
            open.pop();
            if !is_first {
                output.push('\n');
                write_indentation(open.len(), &mut output);
            }
            output.push(closing);
        }
    }
    output.push('\n');
    output
}

pub fn object<const COUNT: usize>(entries: [(&str, JsonValue); COUNT]) -> JsonValue {
    let object: JsonObject =
        entries.into_iter().map(|(key, value)| (key.to_string(), value)).collect();
    assert_eq!(object.len(), COUNT, "two entries share a key");
    JsonValue::Object(object)
}

pub fn array<T>(items: &[T], encode: impl Fn(&T) -> JsonValue) -> JsonValue {
    JsonValue::Array(items.iter().map(encode).collect())
}

pub fn string(value: impl Into<String>) -> JsonValue {
    JsonValue::String(value.into())
}

pub fn integer(value: i64) -> JsonValue {
    JsonValue::Number(value.to_string())
}

/// Writes whole numbers without a fraction. JSON has no form for infinity.
pub fn float(value: f64) -> JsonValue {
    assert!(value.is_finite(), "validation comes before writing");
    JsonValue::Number(value.to_string())
}

struct Parser<'a> {
    text: &'a str,
    position: usize,
}

/// An array or object whose end has not been read yet.
enum Container {
    Array(Vec<JsonValue>),
    Object { entries: JsonObject, key: String },
}

/// What stands at the start of a value: a complete one, or the opening of a container.
enum Token {
    Value(JsonValue),
    Opening(Container),
}

impl Container {
    fn closing(&self) -> u8 {
        match self {
            Self::Array(_) => b']',
            Self::Object { .. } => b'}',
        }
    }

    fn insert(&mut self, value: JsonValue) {
        match self {
            Self::Array(values) => values.push(value),
            Self::Object { entries, key } => {
                entries.insert(std::mem::take(key), value);
            }
        }
    }

    fn into_value(self) -> JsonValue {
        match self {
            Self::Array(values) => JsonValue::Array(values),
            Self::Object { entries, .. } => JsonValue::Object(entries),
        }
    }
}

impl Parser<'_> {
    fn document(&mut self) -> Result<JsonValue, String> {
        let mut open: Vec<Container> = Vec::new();
        // Each turn reads at least one byte, so there are never more turns than bytes.
        for _ in 0..=self.text.len() {
            match self.token()? {
                Token::Value(value) => {
                    if let Some(document) = self.settle(value, &mut open)? {
                        return Ok(document);
                    }
                }
                Token::Opening(container) => {
                    if open.len() as u32 >= JSON_DEPTH_MAX {
                        return Err(format!("JSON is nested more than {JSON_DEPTH_MAX} deep"));
                    }
                    open.push(container);
                    if let Some(document) = self.close_or_continue(&mut open)? {
                        return Ok(document);
                    }
                }
            }
        }
        unreachable!("every turn reads a byte or returns");
    }

    /// Puts a complete value where it belongs. Gives the document back when nothing is left open.
    fn settle(
        &mut self,
        value: JsonValue,
        open: &mut Vec<Container>,
    ) -> Result<Option<JsonValue>, String> {
        let Some(container) = open.last_mut() else {
            return Ok(Some(value));
        };
        self.insert(value, container)?;
        self.close_or_continue(open)
    }

    /// Closes every container that ends here. If the innermost one goes on, reads up to its next
    /// value. A comma before the end is allowed, as it always was: people edit this file by hand.
    fn close_or_continue(
        &mut self,
        open: &mut Vec<Container>,
    ) -> Result<Option<JsonValue>, String> {
        for _ in 0..=JSON_DEPTH_MAX {
            self.skip_whitespace();
            let container = open.last_mut().expect("called with an open container");
            if !self.consume(container.closing()) {
                if let Container::Object { key, .. } = container {
                    *key = self.string()?;
                    self.skip_whitespace();
                    self.expect(b':')?;
                }
                return Ok(None);
            }
            let value = open.pop().expect("it was there a moment ago").into_value();
            let Some(parent) = open.last_mut() else {
                return Ok(Some(value));
            };
            self.insert(value, parent)?;
        }
        unreachable!("no more than the open containers can close");
    }

    /// Adds a value to its container, up to the comma or the end that must follow it.
    fn insert(&mut self, value: JsonValue, container: &mut Container) -> Result<(), String> {
        container.insert(value);
        self.skip_whitespace();
        if self.peek() == Some(container.closing()) {
            return Ok(());
        }
        self.expect(b',')
    }

    fn token(&mut self) -> Result<Token, String> {
        self.skip_whitespace();
        let Some(byte) = self.peek() else {
            return Err("unexpected end of JSON".to_string());
        };
        match byte {
            b'n' => self.literal("null", JsonValue::Null),
            b't' => self.literal("true", JsonValue::Bool(true)),
            b'f' => self.literal("false", JsonValue::Bool(false)),
            b'"' => self.string().map(|text| Token::Value(JsonValue::String(text))),
            b'-' | b'0'..=b'9' => self.number().map(|text| Token::Value(JsonValue::Number(text))),
            b'[' => {
                self.position += 1;
                Ok(Token::Opening(Container::Array(Vec::new())))
            }
            b'{' => {
                self.position += 1;
                let entries = JsonObject::new();
                Ok(Token::Opening(Container::Object { entries, key: String::new() }))
            }
            _ => Err(format!("unexpected JSON at byte {}", self.position)),
        }
    }

    fn literal(&mut self, expected: &str, value: JsonValue) -> Result<Token, String> {
        if !self.rest().starts_with(expected) {
            return Err(format!("invalid literal at byte {}", self.position));
        }
        self.position += expected.len();
        Ok(Token::Value(value))
    }

    fn string(&mut self) -> Result<String, String> {
        self.expect(b'"')?;
        let mut output = String::new();
        for _ in 0..=self.rest().len() {
            // Copy everything up to the next byte that means something. These are all ASCII, so
            // the cut never falls inside a character.
            let rest = self.rest();
            let is_special = |byte: u8| matches!(byte, b'"' | b'\\' | 0x00..=0x1f);
            let Some(length) = rest.bytes().position(is_special) else {
                return Err("unterminated JSON string".to_string());
            };
            output.push_str(&rest[..length]);
            self.position += length;

            if self.consume(b'"') {
                return Ok(output);
            }
            if !self.consume(b'\\') {
                return Err(format!("control character in string at byte {}", self.position));
            }
            output.push(self.escape()?);
        }
        unreachable!("every turn reads a byte or returns");
    }

    fn escape(&mut self) -> Result<char, String> {
        let position = self.position;
        let Some(byte) = self.peek() else {
            return Err("unterminated escape in JSON string".to_string());
        };
        if !byte.is_ascii() {
            return Err(format!("invalid escape at byte {position}"));
        }
        self.position += 1;
        match byte {
            b'"' | b'\\' | b'/' => Ok(char::from(byte)),
            b'b' => Ok('\u{0008}'),
            b'f' => Ok('\u{000c}'),
            b'n' => Ok('\n'),
            b'r' => Ok('\r'),
            b't' => Ok('\t'),
            b'u' => self.unicode_escape(),
            _ => Err(format!("invalid escape at byte {position}")),
        }
    }

    /// Characters beyond the first 65,536, such as emoji, take two escapes. Many programs write
    /// them that way.
    fn unicode_escape(&mut self) -> Result<char, String> {
        let position = self.position;
        let invalid = || format!("invalid unicode escape at byte {position}");
        let first = self.hexadecimal().ok_or_else(invalid)?;
        if !(0xd800..=0xdbff).contains(&first) {
            // A second half that stands alone is no character, and gives `None` here.
            return char::from_u32(first).ok_or_else(invalid);
        }
        if !self.rest().starts_with("\\u") {
            return Err(invalid());
        }
        self.position += 2;
        let second = self.hexadecimal().ok_or_else(invalid)?;
        if !(0xdc00..=0xdfff).contains(&second) {
            return Err(invalid());
        }
        let code = 0x1_0000 + ((first - 0xd800) << 10) + (second - 0xdc00);
        assert!((0x1_0000..=0x10_ffff).contains(&code));
        char::from_u32(code).ok_or_else(invalid)
    }

    fn hexadecimal(&mut self) -> Option<u32> {
        let digits = self.rest().get(..4)?;
        if !digits.bytes().all(|byte| byte.is_ascii_hexdigit()) {
            return None;
        }
        let code = u32::from_str_radix(digits, 16).ok()?;
        self.position += 4;
        Some(code)
    }

    fn number(&mut self) -> Result<String, String> {
        let start = self.position;
        self.consume(b'-');
        let has_leading_zero = self.peek() == Some(b'0');
        let digits_count = if has_leading_zero {
            self.position += 1;
            1
        } else {
            self.digits()
        };
        if digits_count == 0 {
            return Err(format!("invalid number at byte {start}"));
        }
        if self.consume(b'.') && self.digits() == 0 {
            return Err(format!("invalid number fraction at byte {start}"));
        }
        if self.consume(b'e') || self.consume(b'E') {
            let has_sign = self.consume(b'+') || self.consume(b'-');
            assert!(!has_sign || self.position > start);
            if self.digits() == 0 {
                return Err(format!("invalid number exponent at byte {start}"));
            }
        }
        assert!(self.position > start);
        Ok(self.text[start..self.position].to_string())
    }

    /// Skips the digits that stand here and counts them.
    fn digits(&mut self) -> usize {
        let is_other = |byte: u8| !byte.is_ascii_digit();
        let count = self.rest().bytes().position(is_other).unwrap_or(self.rest().len());
        self.position += count;
        count
    }

    fn skip_whitespace(&mut self) {
        let is_other = |byte: u8| !matches!(byte, b' ' | b'\n' | b'\r' | b'\t');
        let count = self.rest().bytes().position(is_other).unwrap_or(self.rest().len());
        self.position += count;
    }

    fn expect(&mut self, expected: u8) -> Result<(), String> {
        if self.consume(expected) {
            return Ok(());
        }
        Err(format!("expected {:?} at byte {}", char::from(expected), self.position))
    }

    fn consume(&mut self, expected: u8) -> bool {
        assert!(expected.is_ascii(), "one byte must be one character");
        let is_here = self.peek() == Some(expected);
        if is_here {
            self.position += 1;
        }
        is_here
    }

    fn peek(&self) -> Option<u8> {
        self.text.as_bytes().get(self.position).copied()
    }

    fn rest(&self) -> &str {
        assert!(self.position <= self.text.len());
        &self.text[self.position..]
    }
}

/// A place in an array or object that is being written.
struct Cursor<'a> {
    items: Items<'a>,
    closing: char,
    is_first: bool,
}

enum Items<'a> {
    Array(slice::Iter<'a, JsonValue>),
    Object(btree_map::Iter<'a, String, JsonValue>),
}

impl<'a> Cursor<'a> {
    fn next(&mut self) -> Option<(Option<&'a str>, &'a JsonValue)> {
        match &mut self.items {
            Items::Array(items) => items.next().map(|value| (None, value)),
            Items::Object(items) => items.next().map(|(key, value)| (Some(key.as_str()), value)),
        }
    }
}

/// Writes a plain value whole. Of a container it writes the opening and leaves the rest to the
/// caller's loop.
fn write_opening<'a>(value: &'a JsonValue, open: &mut Vec<Cursor<'a>>, output: &mut String) {
    let (items, opening, closing) = match value {
        JsonValue::Null => return output.push_str("null"),
        JsonValue::Bool(true) => return output.push_str("true"),
        JsonValue::Bool(false) => return output.push_str("false"),
        JsonValue::Number(text) => return output.push_str(text),
        JsonValue::String(text) => return write_string(text, output),
        JsonValue::Array(values) => (Items::Array(values.iter()), '[', ']'),
        JsonValue::Object(entries) => (Items::Object(entries.iter()), '{', '}'),
    };
    output.push(opening);
    open.push(Cursor { items, closing, is_first: true });
    assert!(open.len() as u32 <= JSON_DEPTH_MAX, "what we write, we can read");
}

fn write_indentation(depth: usize, output: &mut String) {
    assert!(depth as u32 <= JSON_DEPTH_MAX);
    output.extend(std::iter::repeat_n(' ', depth * INDENT_COLUMNS));
}

fn write_string(text: &str, output: &mut String) {
    output.push('"');
    for character in text.chars() {
        match character {
            '"' => output.push_str("\\\""),
            '\\' => output.push_str("\\\\"),
            '\n' => output.push_str("\\n"),
            '\r' => output.push_str("\\r"),
            '\t' => output.push_str("\\t"),
            '\u{0008}' => output.push_str("\\b"),
            '\u{000c}' => output.push_str("\\f"),
            '\u{0000}'..='\u{001f}' => {
                write!(output, "\\u{:04x}", u32::from(character))
                    .expect("writing to a string cannot fail");
            }
            _ => output.push(character),
        }
    }
    output.push('"');
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn documents_survive_a_round_trip() {
        let text = concat!(
            "{\n  \"a\": [],\n  \"b\": {},\n  \"c\": [\n    1,\n    -2.50,\n    1e3,\n    [\n",
            "      null\n    ],\n    {\n      \"d\": true\n    }\n  ],\n",
            "  \"e\": \"\\\"\\\\\\n\\u0001 \u{1f600}\"\n}\n",
        );
        let value = parse(text).expect("the document is valid");
        assert_eq!(stringify_pretty(&value), text);
        assert_eq!(parse(&stringify_pretty(&value)), Ok(value));
    }

    #[test]
    fn plain_values_are_documents_too() {
        for text in ["null", "true", "false", "0", "-0", "\"\"", "[]", "{}", " [ ] "] {
            let value = parse(text).expect(text);
            assert_eq!(stringify_pretty(&value).trim_end(), text.replace(' ', ""));
        }
        assert!(parse("[1,]").is_ok(), "a comma before the end is allowed");
        assert!(parse("{\"a\":1,}").is_ok(), "a comma before the end is allowed");
    }

    #[test]
    fn invalid_documents_give_an_error() {
        let documents = [
            "",
            " ",
            "nul",
            "tru",
            "[",
            "]",
            "{",
            "}",
            "[1",
            "[1 2]",
            "[,]",
            "{\"a\"}",
            "{1:2}",
            "{\"a\" 1}",
            "{\"a\":}",
            "{\"a\":1 \"b\":2}",
            "[}",
            "{]",
            "1 2",
            "[] []",
            "01",
            "-",
            "1.",
            ".5",
            "1e",
            "1e+",
            "+1",
            "\"",
            "\"\\",
            "\"\\x\"",
            "\"\n\"",
            "\"\\u12\"",
            "\"\\u12g4\"",
            "\"\\ud800\"",
            "\"\\ud800\\n\"",
            "\"\\ud800\\u0041\"",
            "\"\\udc00\"",
            "\"\\u+123\"",
            "\"\\\u{e9}\"",
            "'a'",
            "NaN",
            "[1,,2]",
        ];
        for document in documents {
            assert!(parse(document).is_err(), "accepted {document:?}");
        }
    }

    #[test]
    fn escapes_give_characters() {
        let text = r#""\"\\\/\b\f\n\r\t\u0041\u00e9\ud83d\ude00""#;
        let expected = "\"\\/\u{8}\u{c}\n\r\tA\u{e9}\u{1f600}";
        assert_eq!(parse(text), Ok(string(expected)));
    }

    #[test]
    fn nesting_has_a_limit() {
        let depth = JSON_DEPTH_MAX as usize;
        let nested = |depth: usize| "[".repeat(depth) + &"]".repeat(depth);
        assert!(parse(&nested(depth)).is_ok());
        assert!(parse(&nested(depth + 1)).is_err());
        assert!(parse(&"[".repeat(1_000_000)).is_err());
        assert!(parse(&"{\"a\":".repeat(1_000_000)).is_err());
    }

    #[test]
    fn integers_are_exact() {
        let as_i64 = |text: &str| JsonValue::Number(text.to_string()).as_i64();
        assert_eq!(as_i64("9223372036854775807"), Some(i64::MAX));
        assert_eq!(as_i64("150000.0"), Some(150_000));
        assert_eq!(as_i64("1.5e3"), Some(1_500));
        assert_eq!(as_i64("1.5"), None);
        assert_eq!(as_i64("9223372036854775808"), None);
        assert_eq!(as_i64("1e400"), None);
    }

    /// Every prefix of a document, and the document with each byte replaced, must give a value or
    /// an error. This walks the edge between valid and invalid, where the bugs are.
    #[test]
    fn damaged_documents_never_crash_the_parser() {
        let text = r#"{"a":[1,-2.5e+3,"x\u00e9\ud83d\ude00\n"],"b":{"c":null,"d":[true,false]}}"#;
        for end in 0..text.len() {
            assert!(parse(&text[..end]).is_err(), "accepted {:?}", &text[..end]);
        }
        for index in 0..text.len() {
            for replacement in "\"\\[]{},:0-9.eutf \n\u{7f}".chars() {
                let mut damaged = text.to_string();
                damaged.replace_range(index..=index, &replacement.to_string());
                if let Ok(value) = parse(&damaged) {
                    assert_eq!(parse(&stringify_pretty(&value)), Ok(value));
                }
            }
        }
    }
}

//! Writes text as a PDF, with the fonts that every PDF reader has built in.
//!
//! The file is a list of numbered objects and a table of where each one starts. Objects 1 and 2 are
//! the catalog and the list of pages. After them, each page has two objects: the page itself and
//! what is drawn on it.

const PAGE_WIDTH_POINTS: u32 = 612;
const PAGE_HEIGHT_POINTS: u32 = 792;
const MARGIN_LEFT_POINTS: u32 = 50;
const LINE_FIRST_POINTS: u32 = 742;
const LINE_HEIGHT_POINTS: u32 = 14;
const LINES_PER_PAGE: usize = 50;
const COLUMNS_PER_LINE: usize = 88;

const TITLE_SIZE_POINTS: u32 = 16;
const TEXT_SIZE_POINTS: u32 = 10;

const PAGE_OBJECT_FIRST: usize = 3;
const OBJECTS_PER_PAGE: usize = 2;

const _: () = assert!(MARGIN_LEFT_POINTS < PAGE_WIDTH_POINTS);
const _: () = assert!(LINE_FIRST_POINTS < PAGE_HEIGHT_POINTS);
/// The last line of a full page is still on the page.
const _: () = assert!(LINE_FIRST_POINTS > LINE_HEIGHT_POINTS * (LINES_PER_PAGE as u32 - 1));

pub fn render_text_pdf(text: &str) -> Vec<u8> {
    let mut lines: Vec<String> = text.lines().flat_map(wrap_line).collect();
    if lines.is_empty() {
        lines.push(String::new());
    }
    let pages: Vec<&[String]> = lines.chunks(LINES_PER_PAGE).collect();
    assert!(!pages.is_empty(), "a document has a page");

    let page_objects: Vec<String> =
        (0..pages.len()).map(|index| format!("{} 0 R", page_object_number(index))).collect();
    let mut objects = vec![
        "<< /Type /Catalog /Pages 2 0 R >>".to_string(),
        format!(
            "<< /Type /Pages /Kids [{}] /Count {} >>",
            page_objects.join(" "),
            page_objects.len(),
        ),
    ];
    for (index, page_lines) in pages.iter().enumerate() {
        assert_eq!(objects.len() + 1, page_object_number(index), "objects are numbered in order");
        let content = page_content(page_lines);
        objects.push(page_object(page_object_number(index) + 1));
        objects.push(format!("<< /Length {} >>\nstream\n{content}endstream", content.len()));
    }
    write_document(&objects)
}

fn page_object_number(page_index: usize) -> usize {
    PAGE_OBJECT_FIRST + page_index * OBJECTS_PER_PAGE
}

fn page_object(content_object_number: usize) -> String {
    format!(
        "<< /Type /Page /Parent 2 0 R \
         /MediaBox [0 0 {PAGE_WIDTH_POINTS} {PAGE_HEIGHT_POINTS}] \
         /Resources << /Font << \
         /F1 << /Type /Font /Subtype /Type1 /BaseFont /Helvetica >> \
         /F2 << /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold >> >> >> \
         /Contents {content_object_number} 0 R >>"
    )
}

fn page_content(lines: &[String]) -> String {
    assert!(lines.len() <= LINES_PER_PAGE);
    let mut content = format!("BT\n{MARGIN_LEFT_POINTS} {LINE_FIRST_POINTS} Td\n");
    for (index, line) in lines.iter().enumerate() {
        let is_title = index == 0;
        let font = if is_title || is_heading(line) { "F2" } else { "F1" };
        let size = if is_title { TITLE_SIZE_POINTS } else { TEXT_SIZE_POINTS };
        content.push_str(&format!("/{font} {size} Tf\n"));
        if !is_title {
            content.push_str(&format!("0 -{LINE_HEIGHT_POINTS} Td\n"));
        }
        content.push_str(&format!("({}) Tj\n", escape_text(line)));
    }
    content.push_str("ET\n");
    content
}

fn is_heading(line: &str) -> bool {
    matches!(line, "Items" | "Notes" | "Terms" | "Payment Acceptance")
        || line.starts_with("Subtotal:")
        || line.starts_with("Balance:")
}

/// Cuts a line that would run off the page. An empty line stays, because it is a gap.
fn wrap_line(line: &str) -> Vec<String> {
    if line.is_empty() {
        return vec![String::new()];
    }
    let characters: Vec<char> = line.chars().collect();
    characters.chunks(COLUMNS_PER_LINE).map(|chunk| chunk.iter().collect()).collect()
}

/// Parentheses mark the end of text in a PDF. Left as they are, a client's name could end it early
/// and the rest would be read as drawing commands.
fn escape_text(text: &str) -> String {
    let mut escaped = String::with_capacity(text.len());
    for character in text.chars() {
        match character {
            '\\' => escaped.push_str("\\\\"),
            '(' => escaped.push_str("\\("),
            ')' => escaped.push_str("\\)"),
            '\t' => escaped.push_str("    "),
            character if character.is_control() => escaped.push(' '),
            character => escaped.push(character),
        }
    }
    escaped
}

fn write_document(objects: &[String]) -> Vec<u8> {
    let mut document: Vec<u8> = b"%PDF-1.4\n".to_vec();
    let mut offsets: Vec<usize> = Vec::with_capacity(objects.len());
    for (index, object) in objects.iter().enumerate() {
        offsets.push(document.len());
        document.extend_from_slice(format!("{} 0 obj\n{object}\nendobj\n", index + 1).as_bytes());
    }

    // The table also has an entry for object 0, which stands for "no object".
    let table_offset = document.len();
    let entries_count = objects.len() + 1;
    document.extend_from_slice(format!("xref\n0 {entries_count}\n").as_bytes());
    document.extend_from_slice(b"0000000000 65535 f \n");
    for offset in &offsets {
        document.extend_from_slice(format!("{offset:010} 00000 n \n").as_bytes());
    }
    let trailer = format!(
        "trailer\n<< /Size {entries_count} /Root 1 0 R >>\nstartxref\n{table_offset}\n%%EOF\n"
    );
    document.extend_from_slice(trailer.as_bytes());
    document
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_table_points_at_every_object() {
        let text = "line\n".repeat(LINES_PER_PAGE * 2 + 1);
        let document = String::from_utf8(render_text_pdf(&text)).expect("the text is ASCII");
        assert_eq!(document.matches("/Type /Page ").count(), 3);

        let (_, table) = document.split_once("xref\n0 9\n").expect("two objects and six for pages");
        let offsets = table.lines().skip(1).take(8);
        for (index, entry) in offsets.enumerate() {
            let offset: usize = entry[..10].parse().expect("ten digits");
            assert!(document[offset..].starts_with(&format!("{} 0 obj\n", index + 1)));
        }
        let start = document.lines().rev().nth(1).expect("the offset of the table");
        let start: usize = start.parse().expect("a number");
        assert!(document[start..].starts_with("xref\n"));
    }

    #[test]
    fn long_lines_wrap_and_none_is_lost() {
        let line = "x".repeat(COLUMNS_PER_LINE * 2 + 1);
        let wrapped = wrap_line(&line);
        assert_eq!(wrapped.len(), 3);
        assert_eq!(wrapped.concat(), line);
        assert_eq!(wrap_line(""), [""]);
    }

    #[test]
    fn text_cannot_break_out_of_its_parentheses() {
        assert_eq!(escape_text("a) Tj (b\\\t\u{7}"), "a\\) Tj \\(b\\\\     ");
        assert!(!render_text_pdf("").is_empty());
    }
}

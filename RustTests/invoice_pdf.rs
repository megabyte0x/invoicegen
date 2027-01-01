//! What a client gets: the PDF of an invoice, made by the real program and read back.
//!
//! Goal: every word and every amount of the invoice is on the page, whatever language it is in, and
//! a letter that cannot be drawn is an error and not a gap. Methodology: the text is taken out of
//! the PDF again by another part of pdfc, which shares no code with the part that wrote it.
//!
//! Names outside Western Europe need a font on this computer that has their letters. macOS has one.
//! On Linux, install Liberation Sans or `DejaVu` Sans.

mod support;

use pdfc_core::Document;
use std::fs;
use std::path::Path;
use support::{run_error, run_ok, temp_store, Entities};

/// The text of each page, with every run of spaces and line breaks as one space.
#[track_caller]
fn page_texts(path: &Path) -> Vec<String> {
    let bytes = fs::read(path).expect("the PDF was written");
    assert!(bytes.starts_with(b"%PDF-1.7\n"));
    let document = Document::load(&bytes).expect("the PDF can be read");
    let pages_count = u32::try_from(document.page_ids().len()).expect("a few pages");
    let text = |page| pdfc_text::extract_text(&document, page).expect("the page has text");
    (1..=pages_count)
        .map(|page| text(page).split_whitespace().collect::<Vec<_>>().join(" "))
        .collect()
}

#[track_caller]
fn assert_has(text: &str, parts: &[&str]) {
    for part in parts {
        assert!(text.contains(part), "missing {part:?} in: {text}");
    }
}

/// Makes an invoice for this client and gives the path of its PDF.
fn pdf_for_client(label: &str, name: &str, address: &str) -> std::path::PathBuf {
    let store = temp_store(label);
    let created = run_ok(&store, &format!("client add --name '{name}' --address '{address}'"));
    let client_id = support::id_from_created_line(&created, "client");
    run_ok(
        &store,
        &format!("invoice add --number A-1 --client {client_id} --issue-date 2026-01-01"),
    );
    let pdf = store.with_file_name("A-1.pdf");
    run_ok(&store, &format!("invoice render A-1 --output {}", pdf.display()));
    pdf
}

#[test]
fn an_invoice_renders_as_a_pdf() {
    let store = temp_store("pdf");
    let Entities { invoice_id, payment_detail_id, .. } = Entities::create(&store);
    run_ok(
        &store,
        "profile set --name 'Zo\u{eb} Caf\u{e9}' --address '1 Rue de l\u{2019}\u{c9}glise'",
    );
    run_ok(&store, &format!("invoice accept-payment {invoice_id} {payment_detail_id}"));
    run_ok(
        &store,
        &format!(
            "invoice add-item {invoice_id} --title 'A (b) \\ \u{201c}c\u{201d}' --quantity 2.5 \
             --unit-price 100.10 --tax-rate 10 --tax-code SAC-998313"
        ),
    );
    run_ok(&store, &format!("invoice update {invoice_id} --notes 'Merci \u{2014} 5 \u{20ac}'"));

    let directory = store.with_file_name("exports");
    fs::create_dir(&directory).expect("the temporary directory is writable");
    let pdf = directory.join("INV-TEST-0001.pdf");
    let line = format!("invoice render {invoice_id} --output {}", directory.display());
    assert_eq!(run_ok(&store, &line), format!("Wrote {}\n", pdf.display()));

    let pages = page_texts(&pdf);
    assert_eq!(pages.len(), 1);
    assert_has(
        &pages[0],
        &[
            "INVOICE",
            "INV-TEST-0001",
            "Zo\u{eb} Caf\u{e9}",
            "1 Rue de l\u{2019}\u{c9}glise",
            "BILL TO",
            "Ada Lovelace",
            "Analytical Engines LLC",
            "Project: Launch",
            "Issue Date: Jan 1, 2026",
            "Due Date: Jan 8, 2026",
            "A (b) \\ \u{201c}c\u{201d}",
            "SAC-998313",
            "2.50",
            "100.10",
            "10%",
            "275.28",
            "Balance Due",
            "Merci \u{2014} 5 \u{20ac}",
            "Net 7.",
            "Bank Details: Primary bank account",
            "Account: 123456789",
            "Routing: 987654321",
            "Page 1 of 1",
        ],
    );

    // Every reader has Helvetica, so a file for Western Europe stays small.
    let bytes = fs::read(&pdf).expect("the PDF was written");
    assert!(bytes.len() < 10_000, "{} bytes", bytes.len());
    let again = store.with_file_name("again.pdf");
    run_ok(&store, &format!("invoice render {invoice_id} --output {}", again.display()));
    assert_eq!(fs::read(&again).expect("the PDF was written"), bytes, "the same page each time");
}

#[test]
fn names_keep_their_letters() {
    let pdf = pdf_for_client(
        "pdf-letters",
        "Nguy\u{1ec5}n Th\u{1ecb} H\u{1b0}\u{1a1}ng",
        "\u{141}\u{f3}d\u{17a} \u{418}\u{432}\u{430}\u{43d} \u{391}\u{3b8}\u{3ae}\u{3bd}\u{3b1}",
    );
    let pages = page_texts(&pdf);
    assert_has(
        &pages[0],
        &[
            "Nguy\u{1ec5}n Th\u{1ecb} H\u{1b0}\u{1a1}ng",
            "\u{141}\u{f3}d\u{17a}",
            "\u{418}\u{432}\u{430}\u{43d}",
            "\u{391}\u{3b8}\u{3ae}\u{3bd}\u{3b1}",
            "Page 1 of 1",
        ],
    );
    let bytes = fs::read(&pdf).expect("the PDF was written");
    assert!(bytes.len() < 100_000, "only the glyphs in use are in it: {} bytes", bytes.len());
}

/// Hebrew letters stand from right to left on the page. Copied out, they are in reading order.
#[test]
fn text_from_right_to_left_can_be_read_back() {
    let name = "\u{5e9}\u{5dc}\u{5d5}\u{5dd} \u{5ea}\u{5d5}\u{5d3}\u{5d4}";
    let pages = page_texts(&pdf_for_client("pdf-hebrew", name, "Haifa"));
    for word in name.split(' ') {
        assert_has(&pages[0], &[word]);
    }
}

#[test]
fn letters_that_no_font_has_are_an_error() {
    let store = temp_store("pdf-missing");
    // The first is not assigned to any letter. The second is Tamil, which pdfc cannot join yet.
    for (number, letter) in [("N-1", '\u{378}'), ("N-2", '\u{b95}')] {
        run_ok(&store, &format!("invoice add --number {number} --notes 'Thanks {letter}!'"));
        let pdf = store.with_file_name("missing.pdf");
        let line = format!("invoice render {number} --output {}", pdf.display());
        let error = run_error(&store, &line);
        let code = format!("(U+{:04X})", u32::from(letter));
        assert!(error.contains(&code) && error.contains("\nhint: "), "{error}");
        assert!(!pdf.exists(), "a PDF with a gap is not written");
        let text = run_ok(&store, &format!("invoice render {number}"));
        assert!(text.contains(letter), "as text it still prints");
    }
}

#[test]
fn a_long_invoice_goes_over_several_pages() {
    let store = temp_store("pdf-pages");
    run_ok(&store, "invoice add --number L-1 --no-default-item --currency EUR");
    let words: Vec<String> = (0..400).map(|index| format!("word{index} ")).collect();
    let note = words.concat();
    run_ok(&store, &format!("invoice update L-1 --notes '{}'", note.repeat(3)));
    for index in 1..=30 {
        let line = format!("invoice add-item L-1 --title Service{index}x --unit-price {index}.01");
        run_ok(&store, &line);
    }
    let pdf = store.with_file_name("L-1.pdf");
    run_ok(&store, &format!("invoice render L-1 --output {}", pdf.display()));

    let pages = page_texts(&pdf);
    assert!(pages.len() >= 4, "{} pages", pages.len());
    let text = pages.join(" ");
    for index in 1..=30 {
        assert_eq!(text.matches(&format!("Service{index}x")).count(), 1, "{index}");
    }
    for word in &words {
        assert_eq!(format!("{text} ").matches(word).count(), 3, "{word}");
    }
    for (index, page) in pages.iter().enumerate() {
        assert_has(page, &[&format!("Page {} of {}", index + 1, pages.len())]);
        assert_eq!(page.contains("Service"), page.contains("Unit Price"), "items have a header");
    }
    assert_eq!(text.matches("EUR 465.30").count(), 2, "the subtotal and the balance");
}

/// An amount that is too wide for its column gets smaller. It is never cut.
#[test]
fn the_largest_amounts_stay_whole() {
    let store = temp_store("pdf-amounts");
    run_ok(&store, "invoice add --number M-1 --no-default-item --currency USD");
    run_ok(
        &store,
        "invoice add-item M-1 --title Most --quantity 1000000 --unit-price 1000000000 \
         --tax-rate 100",
    );
    let pdf = store.with_file_name("M-1.pdf");
    run_ok(&store, &format!("invoice render M-1 --output {}", pdf.display()));
    assert_has(
        &page_texts(&pdf)[0],
        &["1000000", "1000000000.00", "2000000000000000.00", "USD 2000000000000000.00"],
    );
}

#[test]
fn an_empty_invoice_is_still_a_page() {
    let store = temp_store("pdf-empty");
    run_ok(&store, "invoice add --number E-1 --no-default-item --currency USD");
    let pdf = store.with_file_name("E-1.pdf");
    run_ok(&store, &format!("invoice render E-1 --output {}", pdf.display()));
    let pages = page_texts(&pdf);
    assert_eq!(pages.len(), 1);
    assert_has(&pages[0], &["E-1", "Unassigned client", "Description", "USD 0.00"]);
}

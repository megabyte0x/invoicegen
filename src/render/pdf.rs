//! Draws pages that are laid out, and writes them as a PDF with pdfc.

use super::block::{Style, PAGE_HEIGHT_POINTS, PAGE_MARGIN_POINTS, PAGE_WIDTH_POINTS};
use super::fonts::{glyph, shape, Face, Fonts, Run, Weight};
use super::layout::{Mark, Page, Piece};
use pdfc::build::{Builder, Error, Font as PageFont, TextLayout};
use pdfc::font::{Font, GlyphId, SubsetOptions};
use pdfc::shape::VisualRun;
use std::collections::{BTreeMap, BTreeSet};

/// How far the letters of Helvetica reach above and below the line they stand on, as a part of
/// their size. Text stands in the middle of its line height with them.
const ASCENT: f64 = 0.718;
const DESCENT: f64 = 0.207;

/// How many runs pdfc takes in one call.
const SHAPED_RUNS_MAX: usize = 256;

/// What the file says about itself. PDF readers show the title in the window and in search results.
pub struct Properties<'a> {
    pub title: &'a str,
    pub author: &'a str,
}

/// The glyphs of one font that went into the file.
///
/// A PDF can turn a glyph back into one character only. Some fonts draw two characters with one
/// glyph, and then the second one gets a subset of its own, so that copied text stays right.
#[derive(Default)]
struct Subsets {
    subsets: Vec<(BTreeSet<char>, PageFont)>,
}

/// Text that follows the rules of its font is drawn last, all lines with the same look at once,
/// because each call puts another font into the page and a page can have only 32.
#[derive(Default)]
struct ShapedText {
    text: String,
    runs: Vec<VisualRun>,
}

/// Font, size and shade. The numbers are kept as bits, which can be compared and sorted.
type Look = (Weight, usize, u64, u64);

pub fn write_pdf(pages: &[Page], fonts: &Fonts, properties: &Properties) -> Result<Vec<u8>, Error> {
    assert!(!pages.is_empty(), "a document has a page");
    let mut builder = Builder::new();
    builder.info("Title", properties.title)?;
    builder.info("Author", properties.author)?;
    builder.info("Creator", "InvoiceGen")?;
    let subsets = embed_fonts(&mut builder, pages, fonts)?;
    for page in pages {
        let page_index = builder.add_page(PAGE_WIDTH_POINTS, PAGE_HEIGHT_POINTS)?;
        let mut shaped: BTreeMap<Look, ShapedText> = BTreeMap::new();
        for piece in page {
            draw_piece(&mut builder, page_index, piece, fonts, &subsets, &mut shaped)?;
        }
        draw_shaped(&mut builder, page_index, fonts, &shaped)?;
    }
    let document = builder.save()?;
    assert!(document.starts_with(b"%PDF-"));
    Ok(document)
}

fn lines(page: &Page) -> impl Iterator<Item = (&str, Style)> {
    page.iter().filter_map(|piece| match &piece.mark {
        Mark::Line { text, style } => Some((text.as_str(), *style)),
        Mark::Rectangle { .. } => None,
    })
}

type SubsetsByFace = BTreeMap<(Weight, usize), Subsets>;

/// Puts the glyphs that the pages use into the file, and no others.
fn embed_fonts(
    builder: &mut Builder,
    pages: &[Page],
    fonts: &Fonts,
) -> Result<SubsetsByFace, Error> {
    let mut used: BTreeMap<(Weight, usize), BTreeSet<char>> = BTreeMap::new();
    for (text, Style { weight, size_points, .. }) in pages.iter().flat_map(lines) {
        for run in fonts.runs(text, weight, size_points) {
            if !run.is_shaped {
                used.entry((weight, run.face_index)).or_default().extend(run.text.chars());
            }
        }
    }
    let mut embedded = SubsetsByFace::new();
    for ((weight, face_index), characters) in used {
        let subsets = match &fonts.faces(weight)[face_index] {
            Face::Helvetica(font) => vec![(characters, PageFont::from(*font))],
            Face::Installed(font) => embed_font(builder, font, characters)?,
        };
        embedded.insert((weight, face_index), Subsets { subsets });
    }
    Ok(embedded)
}

fn embed_font(
    builder: &mut Builder,
    font: &Font,
    characters: BTreeSet<char>,
) -> Result<Vec<(BTreeSet<char>, PageFont)>, Error> {
    let mut groups: Vec<BTreeMap<GlyphId, char>> = Vec::new();
    for character in characters {
        let glyph = glyph(font, character).expect("the font was chosen for this character");
        let group = groups.iter_mut().find(|group| !group.contains_key(&glyph));
        if let Some(group) = group {
            group.insert(glyph, character);
        } else {
            groups.push(BTreeMap::from([(glyph, character)]));
        }
    }
    let mut subsets = Vec::with_capacity(groups.len());
    for group in groups {
        // pdfc takes fonts of up to 16 MB and the first font of a collection. Cutting the font down
        // here first makes any font one of those.
        let glyphs: Vec<GlyphId> = group.keys().copied().collect();
        let options = SubsetOptions { cff_in_opentype: true, ..SubsetOptions::default() };
        let subset = font.subset_static(&glyphs, &options);
        let subset = subset.map_err(|_| Error::Unsupported("font program"))?;
        let characters: BTreeSet<char> = group.into_values().collect();
        let repertoire: String = characters.iter().collect();
        subsets.push((characters, builder.embed_font(&subset.data, &repertoire)?));
    }
    Ok(subsets)
}

fn draw_piece(
    builder: &mut Builder,
    page_index: usize,
    piece: &Piece,
    fonts: &Fonts,
    subsets: &SubsetsByFace,
    shaped: &mut BTreeMap<Look, ShapedText>,
) -> Result<(), Error> {
    let left_points = PAGE_MARGIN_POINTS + piece.left_points;
    // A PDF counts from the bottom of the page.
    let top_points = PAGE_HEIGHT_POINTS - PAGE_MARGIN_POINTS - piece.top_points;
    let (text, style) = match &piece.mark {
        Mark::Rectangle { width_points, shade } => {
            let bottom_points = top_points - piece.height_points;
            let rectangle = [left_points, bottom_points, *width_points, piece.height_points];
            return builder.rectangle(page_index, rectangle, [*shade; 3], true);
        }
        Mark::Line { text, style } => (text, *style),
    };

    let Style { weight, size_points, line_height_points, shade } = style;
    let letters_points = (ASCENT + DESCENT) * size_points;
    let baseline_points =
        top_points - (line_height_points - letters_points) / 2.0 - ASCENT * size_points;
    let mut run_left_points = left_points;
    for run in fonts.runs(text, weight, size_points) {
        let origin = [run_left_points, baseline_points];
        run_left_points += run.width_points;
        if run.is_shaped {
            let look = (weight, run.face_index, size_points.to_bits(), shade.to_bits());
            let face = &fonts.faces(weight)[run.face_index];
            shaped.entry(look).or_default().add(face, &run, origin, size_points)?;
        } else {
            let subsets = &subsets[&(weight, run.face_index)];
            subsets.draw(builder, page_index, run.text, style, origin)?;
        }
    }
    Ok(())
}

impl Subsets {
    fn draw(
        &self,
        builder: &mut Builder,
        page_index: usize,
        text: &str,
        style: Style,
        [mut left_points, baseline_points]: [f64; 2],
    ) -> Result<(), Error> {
        let mut rest = text;
        while let Some(first) = rest.chars().next() {
            let (characters, font) = self
                .subsets
                .iter()
                .find(|(characters, _)| characters.contains(&first))
                .expect("every character that is used was embedded");
            let end = rest.find(|character| !characters.contains(&character));
            let (part, after) = rest.split_at(end.unwrap_or(rest.len()));
            assert!(after.len() < rest.len(), "each round draws something");
            let origin = [round(left_points), round(baseline_points)];
            let Style { size_points, shade, .. } = style;
            builder.text(page_index, font, round(size_points), origin, [shade; 3], part)?;
            left_points += font.width(part, size_points)?;
            rest = after;
        }
        Ok(())
    }
}

impl ShapedText {
    fn add(
        &mut self,
        face: &Face,
        run: &Run,
        [left_points, baseline_points]: [f64; 2],
        size_points: f64,
    ) -> Result<(), Error> {
        let Face::Installed(font) = face else {
            unreachable!("Helvetica has none of these letters");
        };
        let line = shape(font, run.text).map_err(|_| Error::Unsupported("order of its letters"))?;
        let units_per_point = f64::from(font.units_per_em()) / size_points;
        let start = self.text.len();
        for mut visual in line.runs {
            visual.range = visual.range.start + start..visual.range.end + start;
            visual.origin += (left_points * units_per_point).round() as i64;
            for glyph in &mut visual.run.glyphs {
                glyph.cluster = glyph.cluster.start + start..glyph.cluster.end + start;
                glyph.y += (baseline_points * units_per_point).round() as i64;
            }
            self.runs.push(visual);
        }
        self.text.push_str(&line.text);
        // Lines with a break between them are not taken for one word that jumps.
        self.text.push('\n');
        Ok(())
    }
}

fn draw_shaped(
    builder: &mut Builder,
    page_index: usize,
    fonts: &Fonts,
    shaped: &BTreeMap<Look, ShapedText>,
) -> Result<(), Error> {
    for ((weight, face_index, size_bits, shade_bits), ShapedText { text, runs }) in shaped {
        let Face::Installed(font) = &fonts.faces(*weight)[*face_index] else {
            unreachable!("Helvetica has none of these letters");
        };
        let size_points = f64::from_bits(*size_bits);
        let color = [f64::from_bits(*shade_bits); 3];
        for runs in runs.chunks(SHAPED_RUNS_MAX) {
            let layout = TextLayout::from_runs(text, runs);
            builder.draw_layout(page_index, font, layout, [0.0, 0.0], size_points, color)?;
        }
    }
    Ok(())
}

/// A thousandth of a point is finer than any printer, and keeps long numbers out of the file.
fn round(points: f64) -> f64 {
    (points * 1_000.0).round() / 1_000.0
}

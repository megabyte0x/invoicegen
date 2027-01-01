//! Chooses fonts for the letters of a document, and measures text with them.
//!
//! Helvetica needs no font file, because every PDF reader has it. It knows the letters of Western
//! Europe. When a document has any other letter, its text is drawn with the fonts of this computer,
//! and the glyphs that it uses go into the file.

use super::font_files::font_files;
use super::letters::{has_wide_signs, is_joiner, is_right_to_left, is_shaped, is_unsupported};
use pdfc::build::{Font as PageFont, StandardFont};
use pdfc::font::{Font, GlyphId, Limits, OutlineFormat};
use pdfc::shape::{shape_bidi, Direction, Error as ShapeError, Run as GlyphRun, VisualRun};
use std::collections::BTreeSet;
use std::fs;
use std::path::Path;

/// The largest fonts hold the whole of Chinese, Japanese and Korean in several weights.
const FILE_SIZE_BYTES_MAX: u64 = 128 * 1_024 * 1_024;
/// pdfc reads the rules for joining letters only from fonts up to this size.
const SHAPED_SIZE_BYTES_MAX: usize = 16 * 1_024 * 1_024;

#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord)]
pub enum Weight {
    Regular,
    Bold,
}

impl Weight {
    pub const ALL: [Self; 2] = [Self::Regular, Self::Bold];

    fn helvetica(self) -> StandardFont {
        match self {
            Self::Regular => StandardFont::Helvetica,
            Self::Bold => StandardFont::HelveticaBold,
        }
    }
}

/// The characters of a document, by the weight that they are drawn in.
#[derive(Default)]
pub struct Characters {
    regular: BTreeSet<char>,
    bold: BTreeSet<char>,
}

impl Characters {
    pub fn add(&mut self, text: &str, weight: Weight) {
        match weight {
            Weight::Regular => self.regular.extend(text.chars()),
            Weight::Bold => self.bold.extend(text.chars()),
        }
    }

    fn of(&self, weight: Weight) -> &BTreeSet<char> {
        match weight {
            Weight::Regular => &self.regular,
            Weight::Bold => &self.bold,
        }
    }
}

pub enum Face {
    Helvetica(StandardFont),
    Installed(Box<Font<'static>>),
}

/// Part of a line that one font draws.
pub struct Run<'a> {
    pub face_index: usize,
    pub text: &'a str,
    pub width_points: f64,
    pub is_shaped: bool,
}

/// The fonts of a document. For each character the first font that has it is used.
pub struct Fonts {
    regular: Vec<Face>,
    bold: Vec<Face>,
}

impl Fonts {
    /// Gives back the characters that no font here can draw when there are any.
    pub fn choose(characters: &Characters) -> Result<Self, BTreeSet<char>> {
        let is_plain = Weight::ALL.iter().all(|weight| {
            let helvetica = Face::Helvetica(weight.helvetica());
            characters.of(*weight).iter().all(|character| helvetica.has(*character))
        });
        let mut missing = BTreeSet::new();
        let mut faces_for = |weight: Weight| {
            if is_plain {
                return vec![Face::Helvetica(weight.helvetica())];
            }
            let (faces, remaining) = choose_faces(characters.of(weight), weight);
            missing.extend(remaining);
            faces
        };
        let fonts = Self { regular: faces_for(Weight::Regular), bold: faces_for(Weight::Bold) };
        if missing.is_empty() {
            Ok(fonts)
        } else {
            Err(missing)
        }
    }

    pub fn faces(&self, weight: Weight) -> &[Face] {
        match weight {
            Weight::Regular => &self.regular,
            Weight::Bold => &self.bold,
        }
    }

    pub fn width_points(&self, text: &str, weight: Weight, size_points: f64) -> f64 {
        self.runs(text, weight, size_points).iter().map(|run| run.width_points).sum()
    }

    /// Cuts a line into parts that one font can draw, from left to right.
    pub fn runs<'a>(&self, text: &'a str, weight: Weight, size_points: f64) -> Vec<Run<'a>> {
        assert!(size_points > 0.0);
        let faces = self.faces(weight);
        let run = |face_index: usize, text: &'a str| {
            let is_shaped = text.chars().any(is_shaped);
            let width_points = faces[face_index].width_points(text, size_points, is_shaped);
            Run { face_index, text, width_points, is_shaped }
        };
        // Text from right to left is put in order as one piece, so it has one font if possible.
        if text.chars().any(is_right_to_left) {
            let has_all = |face: &Face| text.chars().all(|character| face.has(character));
            if let Some(face_index) = faces.iter().position(has_all) {
                return vec![run(face_index, text)];
            }
        }

        let mut runs: Vec<Run> = Vec::new();
        let mut start = 0;
        let mut current: Option<usize> = None;
        for (offset, character) in text.char_indices() {
            // A space or an accent belongs to the letters before it.
            let follows = !character.is_alphanumeric();
            let stays = current.filter(|index| follows && faces[*index].has(character));
            let face_index = stays
                .or_else(|| faces.iter().position(|face| face.has(character)))
                .expect("the fonts were chosen for these characters");
            if let Some(previous) = current.filter(|index| *index != face_index) {
                runs.push(run(previous, &text[start..offset]));
                start = offset;
            }
            current = Some(face_index);
        }
        if let Some(face_index) = current {
            runs.push(run(face_index, &text[start..]));
        }
        assert_eq!(runs.iter().map(|run| run.text.len()).sum::<usize>(), text.len());
        runs
    }
}

/// Takes fonts from the best to the worst until every character has one.
fn choose_faces(characters: &BTreeSet<char>, weight: Weight) -> (Vec<Face>, BTreeSet<char>) {
    let mut faces: Vec<Face> = Vec::new();
    let mut remaining = characters.clone();
    if !remaining.iter().any(|character| is_unsupported(*character)) {
        for path in font_files(weight) {
            if remaining.is_empty() {
                break;
            }
            let Some(font) = read_font(&path) else {
                continue;
            };
            let face = Face::Installed(Box::new(font));
            let count_before = remaining.len();
            remaining.retain(|character| !face.has(*character));
            if remaining.len() < count_before {
                faces.push(face);
            }
        }
    }
    let helvetica = Face::Helvetica(weight.helvetica());
    remaining.retain(|character| !helvetica.has(*character));
    faces.push(helvetica);
    (faces, remaining)
}

/// Fonts come from many places, and one that cannot be read must not stop an invoice.
fn read_font(path: &Path) -> Option<Font<'static>> {
    let size_bytes = fs::metadata(path).ok()?.len();
    if size_bytes > FILE_SIZE_BYTES_MAX {
        return None;
    }
    let data = fs::read(path).ok()?;
    let font = Font::parse(&data, Limits::default()).ok()?;
    (font.outline_format() != OutlineFormat::None).then(|| font.into_owned())
}

impl Face {
    fn has(&self, character: char) -> bool {
        if is_unsupported(character) {
            return false;
        }
        match self {
            Self::Helvetica(font) => {
                let mut buffer = [0; 4];
                font.encode_checked(character.encode_utf8(&mut buffer)).is_some()
            }
            Self::Installed(font) => {
                if is_shaped(character) && font.data().len() > SHAPED_SIZE_BYTES_MAX {
                    return false;
                }
                is_joiner(character) || glyph(font, character).is_some()
            }
        }
    }

    fn width_points(&self, text: &str, size_points: f64, is_shaped: bool) -> f64 {
        let width = match self {
            Self::Helvetica(font) => {
                let width = PageFont::from(*font).width(text, size_points);
                width.expect("the font was chosen for these characters")
            }
            Self::Installed(font) if is_shaped => {
                // Drawing the same text gives the error, with the number of the invoice.
                let runs = shape(font, text).map_or(Vec::new(), |line| line.runs);
                let units: i64 = runs.iter().map(|run| run.run.advance).sum();
                units as f64 * size_points / f64::from(font.units_per_em())
            }
            Self::Installed(font) => {
                let units: f64 = text
                    .chars()
                    .filter_map(|character| glyph(font, character))
                    .map(|glyph| f64::from(font.pdf_width(glyph)))
                    .sum();
                units * size_points / 1_000.0
            }
        };
        assert!(width.is_finite() && width >= 0.0);
        width
    }
}

/// A font can list a character and have nothing to draw for it, as color fonts do for emoji.
pub fn glyph(font: &Font, character: char) -> Option<GlyphId> {
    let glyph = font.glyph_for_char(character).filter(|glyph| glyph.0 != 0)?;
    let is_drawn = font.glyph_bbox(glyph).is_ok_and(|outline| outline.is_some());
    (is_drawn || character.is_whitespace()).then_some(glyph)
}

/// A line with its glyphs in their places. They point into `text`.
pub struct ShapedLine {
    pub text: String,
    pub runs: Vec<VisualRun>,
}

/// Follows the font's own rules for a script, which is where the letters of Arabic get joined.
pub fn shape(font: &Font, text: &str) -> Result<ShapedLine, ShapeError> {
    // A font without a glyph for a joiner has no rule that looks at it either.
    let has_glyph = |character: &char| !is_joiner(*character) || glyph(font, *character).is_some();
    let text: String = text.chars().filter(has_glyph).collect();
    let mut runs = shape_bidi(font, &text, Direction::Auto, &[])?;
    let mut added_units = 0;
    for run in &mut runs {
        run.origin += added_units;
        if text[run.range.clone()].chars().any(has_wide_signs) {
            added_units += widen(font, &mut run.run);
        }
    }
    Ok(ShapedLine { text, runs })
}

/// Gives vowel signs their width back. pdfc 0.2.0 takes it from every sign that the font lists as a
/// mark, and then the next letter of a word in Hindi stands on top of the sign.
///
/// A mark that the font attached to another glyph is already in its place and stays there.
fn widen(font: &Font, run: &mut GlyphRun) -> i64 {
    let mut added_units = 0;
    let mut added_before_cluster_units = 0;
    let mut cluster_start = usize::MAX;
    for glyph in &mut run.glyphs {
        if glyph.cluster.start != cluster_start {
            cluster_start = glyph.cluster.start;
            added_before_cluster_units = added_units;
        }
        let is_attached = glyph.x_offset != 0 || glyph.y_offset != 0;
        glyph.x += if is_attached { added_before_cluster_units } else { added_units };
        if glyph.x_advance == 0 && !is_attached {
            let width_units = font.advance_width(glyph.glyph).unwrap_or(0);
            glyph.x_advance = i32::from(width_units);
            added_units += i64::from(width_units);
        }
    }
    run.advance += added_units;
    added_units
}

//! Finds the fonts that are installed on this computer.

use super::fonts::Weight;
use std::env;
use std::ffi::OsStr;
use std::fs;
use std::path::{Path, PathBuf};

/// A computer with every language installed has about a thousand.
const FILES_COUNT_MAX: usize = 8_192;
const DIRECTORIES_COUNT_MAX: usize = 4_096;

/// Folders of fonts on macOS and on the Linux systems. Most computers have a few of them.
const DIRECTORIES: [&str; 6] = [
    "/System/Library/Fonts",
    "/Library/Fonts",
    "/usr/share/fonts",
    "/usr/local/share/fonts",
    "/run/current-system/sw/share/X11/fonts",
    "/usr/share/X11/fonts",
];
const DIRECTORIES_IN_HOME: [&str; 3] = ["Library/Fonts", ".local/share/fonts", ".fonts"];

/// Plain fonts that look like Helvetica and know many languages, best first. Any other font is
/// used only for letters that none of these has.
const PREFERRED_REGULAR: [&str; 10] = [
    "Arial",
    "LiberationSans-Regular",
    "Arimo-Regular",
    "NotoSans-Regular",
    "DejaVuSans",
    "FreeSans",
    "Hiragino Sans GB",
    "NotoSansCJK-Regular",
    "AppleSDGothicNeo",
    "Arial Unicode",
];
const PREFERRED_BOLD: [&str; 7] = [
    "Arial Bold",
    "LiberationSans-Bold",
    "Arimo-Bold",
    "NotoSans-Bold",
    "DejaVuSans-Bold",
    "FreeSansBold",
    "NotoSansCJK-Bold",
];

const STYLES_UNUSUAL: [&str; 8] =
    ["italic", "oblique", "mono", "condensed", "narrow", "light", "thin", "black"];

/// Lists font files, the most suitable first. The order depends on names only, so the same computer
/// always draws the same page.
pub fn font_files(weight: Weight) -> Vec<PathBuf> {
    let mut pending: Vec<PathBuf> = DIRECTORIES.iter().map(PathBuf::from).collect();
    if let Some(home) = env::var_os("HOME").filter(|home| !home.is_empty()) {
        pending.extend(DIRECTORIES_IN_HOME.iter().map(|name| Path::new(&home).join(name)));
    }
    let mut files = walk(pending);
    files.sort_by_cached_key(|path| {
        let stem = path.file_stem().and_then(OsStr::to_str).unwrap_or("");
        (suitability(stem, weight), path.clone())
    });
    files
}

/// Lower is better.
fn suitability(stem: &str, weight: Weight) -> (usize, usize) {
    let rank = |names: &[&str]| names.iter().position(|name| *name == stem);
    let preferred = match weight {
        Weight::Regular => rank(&PREFERRED_REGULAR),
        Weight::Bold => rank(&PREFERRED_BOLD)
            .or_else(|| rank(&PREFERRED_REGULAR).map(|index| PREFERRED_BOLD.len() + index)),
    };
    let stem = stem.to_lowercase();
    let is_other_weight = stem.contains("bold") != (weight == Weight::Bold);
    let unusual_count = STYLES_UNUSUAL.iter().filter(|style| stem.contains(**style)).count();
    (preferred.unwrap_or(usize::MAX), unusual_count * 2 + usize::from(is_other_weight))
}

/// A folder that is missing or that this person may not open has no fonts for us.
fn walk(mut pending: Vec<PathBuf>) -> Vec<PathBuf> {
    let mut files: Vec<PathBuf> = Vec::new();
    for _ in 0..DIRECTORIES_COUNT_MAX {
        let Some(directory) = pending.pop() else {
            break;
        };
        let Ok(entries) = fs::read_dir(&directory) else {
            continue;
        };
        for entry in entries.flatten() {
            let path = entry.path();
            if entry.file_type().is_ok_and(|kind| kind.is_dir()) {
                pending.push(path);
            } else if is_font(&path) && files.len() < FILES_COUNT_MAX {
                files.push(path);
            }
        }
    }
    files
}

fn is_font(path: &Path) -> bool {
    let extension = path.extension().and_then(OsStr::to_str).unwrap_or("").to_lowercase();
    // These draw a character that they do not know as a box with a number or a name in it.
    let stem = path.file_stem().and_then(OsStr::to_str).unwrap_or("").to_lowercase();
    let draws_boxes = stem.starts_with("lastresort") || stem.starts_with("unifont");
    matches!(extension.as_str(), "ttf" | "otf" | "ttc") && !draws_boxes
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn plain_fonts_come_first() {
        let order = |weight| {
            let mut stems = vec![
                "Zapfino",
                "Arial Unicode",
                "Arial Bold",
                "Kohinoor-Bold",
                "Arial",
                "Kohinoor-BoldItalic",
            ];
            stems.sort_by_key(|stem| suitability(stem, weight));
            stems
        };
        assert_eq!(order(Weight::Regular)[..3], ["Arial", "Arial Unicode", "Zapfino"]);
        assert_eq!(order(Weight::Bold)[..3], ["Arial Bold", "Arial", "Arial Unicode"]);
        assert_eq!(order(Weight::Bold)[3..], ["Kohinoor-Bold", "Zapfino", "Kohinoor-BoldItalic"]);
    }

    #[test]
    fn only_fonts_are_listed() {
        for (path, is_wanted) in [
            ("/fonts/Arial.ttf", true),
            ("/fonts/Kohinoor.TTC", true),
            ("/fonts/LastResort.otf", false),
            ("/fonts/unifont_jp.otf", false),
            ("/fonts/fonts.dir", false),
            ("/fonts/c0648bt_.pfb", false),
        ] {
            assert_eq!(is_font(Path::new(path)), is_wanted, "{path}");
        }
        assert!(walk(vec![PathBuf::from("/this/folder/does/not/exist")]).is_empty());
    }
}

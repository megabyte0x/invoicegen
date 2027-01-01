//! Gives everything its place: lines are wrapped, blocks are stacked, and a page that is full is
//! followed by another.

use super::block::{
    Align, Block, Column, Content, Overflow, Section, Shade, Style, Text, BODY_WIDTH_POINTS,
    FLOW_HEIGHT_POINTS, PAGE_NUMBER, PAGE_NUMBER_HEIGHT_POINTS, RULE_HEIGHT_POINTS,
};
use super::fonts::Fonts;
use super::letters::can_end_line_after;

/// Widths are sums of rounded numbers, so a line that fits exactly may look a hair too wide.
const WIDTH_TOLERANCE_POINTS: f64 = 0.01;

/// Something to draw. Positions count from the top left corner of the body.
#[derive(Clone, Debug)]
pub struct Piece {
    pub left_points: f64,
    pub top_points: f64,
    pub height_points: f64,
    pub mark: Mark,
}

#[derive(Clone, Debug)]
pub enum Mark {
    Line { text: String, style: Style },
    Rectangle { width_points: f64, shade: Shade },
}

pub type Page = Vec<Piece>;

/// Pieces that were laid out together, with the height that they take.
struct Group {
    pieces: Vec<Piece>,
    height_points: f64,
}

pub fn lay_out(content: &Content, fonts: &Fonts) -> Vec<Page> {
    let header = lay_out_blocks(std::slice::from_ref(&content.table_header), fonts);
    let has_rows = content.sections.iter().any(|section| section.is_table_row);
    let mut flow = Flow::default();
    for (index, section) in content.sections.iter().enumerate() {
        // An invoice without items still shows the table, below the addresses.
        if index == 2 && !has_rows {
            flow.place_header(&header);
        }
        let Section { blocks, is_table_row } = section;
        flow.append(lay_out_blocks(blocks, fonts), is_table_row.then_some(&header));
    }

    let mut pages = flow.finish();
    let pages_count = pages.len();
    assert!(pages_count > 0, "a document has a page");
    for (index, page) in pages.iter_mut().enumerate() {
        let text = format!("Page {} of {pages_count}", index + 1);
        let width_points = fonts.width_points(&text, PAGE_NUMBER.weight, PAGE_NUMBER.size_points);
        page.push(Piece {
            left_points: BODY_WIDTH_POINTS - width_points,
            top_points: FLOW_HEIGHT_POINTS + PAGE_NUMBER_HEIGHT_POINTS
                - PAGE_NUMBER.line_height_points,
            height_points: PAGE_NUMBER.line_height_points,
            mark: Mark::Line { text, style: PAGE_NUMBER },
        });
    }
    pages
}

/// Places groups from top to bottom and starts a page when the next one does not fit.
#[derive(Default)]
struct Flow {
    pages_finished: Vec<Page>,
    page: Page,
    used_points: f64,
    has_header: bool,
}

impl Flow {
    fn available_points(&self) -> f64 {
        FLOW_HEIGHT_POINTS - self.used_points
    }

    fn start_page(&mut self) {
        assert!(!self.page.is_empty(), "no page is left blank");
        self.pages_finished.push(std::mem::take(&mut self.page));
        self.used_points = 0.0;
        self.has_header = false;
    }

    fn place(&mut self, pieces: Vec<Piece>, height_points: f64) {
        assert!(height_points <= self.available_points(), "nothing is placed below the page");
        for mut piece in pieces {
            piece.top_points += self.used_points;
            self.page.push(piece);
        }
        self.used_points += height_points;
    }

    fn place_header(&mut self, header: &Group) {
        if header.height_points > self.available_points() {
            self.start_page();
        }
        self.place(header.pieces.clone(), header.height_points);
        self.has_header = true;
    }

    /// Keeps a group together where one page can hold it, and cuts it only where none can.
    fn append(&mut self, mut group: Group, header: Option<&Group>) {
        // Each round places a piece or starts a page, and never starts two in a row.
        let rounds_max = 2 * group.pieces.len() + 2;
        for _ in 0..rounds_max {
            let header_needed = header.filter(|_| !self.has_header);
            let header_points = header_needed.map_or(0.0, |header| header.height_points);
            let height_points = group.height_points + header_points;
            let line_points = header_points + group.height_first();
            let fits = height_points <= self.available_points();
            let fits_elsewhere = height_points <= FLOW_HEIGHT_POINTS;
            if !fits && (fits_elsewhere || line_points > self.available_points()) {
                self.start_page();
                continue;
            }
            if let Some(header) = header_needed {
                self.place_header(header);
            }
            if fits {
                self.place(group.pieces, group.height_points);
                return;
            }
            let (pieces, rest) = group.cut(self.available_points());
            self.place(pieces, self.available_points());
            self.start_page();
            group = rest;
        }
        unreachable!("one line always fits on an empty page");
    }

    fn finish(mut self) -> Vec<Page> {
        if !self.page.is_empty() {
            self.start_page();
        }
        self.pages_finished
    }
}

impl Group {
    /// The height that a page needs to take anything of this group at all.
    fn height_first(&self) -> f64 {
        let bottoms = self.pieces.iter().map(|piece| piece.top_points + piece.height_points);
        bottoms.fold(self.height_points, f64::min)
    }

    /// Everything from the first piece that does not fit goes to the next page, in both columns.
    fn cut(self, height_points: f64) -> (Vec<Piece>, Group) {
        let cut_points = self
            .pieces
            .iter()
            .filter(|piece| piece.top_points + piece.height_points > height_points)
            .map(|piece| piece.top_points)
            .fold(self.height_points, f64::min);
        assert!(cut_points > 0.0, "the first piece fits");
        let (above, mut below): (Vec<Piece>, Vec<Piece>) =
            self.pieces.into_iter().partition(|piece| piece.top_points < cut_points);
        for piece in &mut below {
            piece.top_points -= cut_points;
        }
        (above, Group { pieces: below, height_points: self.height_points - cut_points })
    }
}

fn lay_out_blocks(blocks: &[Block], fonts: &Fonts) -> Group {
    let mut group = Group { pieces: Vec::new(), height_points: 0.0 };
    for block in blocks {
        let top_points = group.height_points;
        let content_top_points = top_points + block.padding_top_points;
        let mut pieces: Vec<Piece> = Vec::new();
        let mut bottom_points = content_top_points;
        for column in &block.columns {
            let column_bottom_points =
                lay_out_column(column, content_top_points, fonts, &mut pieces);
            bottom_points = bottom_points.max(column_bottom_points);
        }
        if let Some(rule) = block.rule {
            let rule_top_points = bottom_points + rule.gap_before_points;
            pieces.push(Piece {
                left_points: rule.left_points,
                top_points: rule_top_points,
                height_points: RULE_HEIGHT_POINTS,
                mark: Mark::Rectangle {
                    width_points: BODY_WIDTH_POINTS - rule.left_points,
                    shade: rule.shade,
                },
            });
            bottom_points = rule_top_points + RULE_HEIGHT_POINTS;
        }
        if let Some(shade) = block.background {
            // What is drawn first lies below.
            group.pieces.push(Piece {
                left_points: 0.0,
                top_points,
                height_points: bottom_points - top_points,
                mark: Mark::Rectangle { width_points: BODY_WIDTH_POINTS, shade },
            });
        }
        group.pieces.append(&mut pieces);
        group.height_points = bottom_points + block.padding_bottom_points;
    }
    group
}

/// Gives back where the column ends.
fn lay_out_column(column: &Column, top_points: f64, fonts: &Fonts, pieces: &mut Vec<Piece>) -> f64 {
    let mut line_top_points = top_points;
    for text in &column.texts {
        line_top_points += text.gap_before_points;
        let (lines, style) = fit(text, column, fonts);
        for line in lines {
            let width_points = fonts.width_points(&line, style.weight, style.size_points);
            let free_points = (column.width_points - width_points).max(0.0);
            let indent_points = match column.align {
                Align::Left => 0.0,
                Align::Center => free_points / 2.0,
                Align::Right => free_points,
            };
            // An empty line takes room and has nothing to draw.
            if !line.is_empty() {
                pieces.push(Piece {
                    left_points: column.left_points + indent_points,
                    top_points: line_top_points,
                    height_points: style.line_height_points,
                    mark: Mark::Line { text: line, style },
                });
            }
            line_top_points += style.line_height_points;
        }
    }
    line_top_points
}

fn fit(text: &Text, column: &Column, fonts: &Fonts) -> (Vec<String>, Style) {
    let Text { content, style, .. } = text;
    match column.overflow {
        Overflow::Wrap => {
            let lines = content.split('\n');
            (
                lines.flat_map(|line| wrap(line, *style, column.width_points, fonts)).collect(),
                *style,
            )
        }
        Overflow::Shrink => {
            let width_points = fonts.width_points(content, style.weight, style.size_points);
            let scale = (column.width_points / width_points.max(1.0)).min(1.0);
            let style = Style { size_points: style.size_points * scale, ..*style };
            (vec![content.clone()], style)
        }
    }
}

/// Breaks a line between words. A word that is wider than the column is broken where it must be.
fn wrap(line: &str, style: Style, width_points: f64, fonts: &Fonts) -> Vec<String> {
    let width = |text: &str| fonts.width_points(text, style.weight, style.size_points);
    let width_max_points = width_points + WIDTH_TOLERANCE_POINTS;
    let mut lines: Vec<String> = Vec::new();
    let mut current = String::new();
    let mut current_points = 0.0;
    for word in words(line) {
        // The space after a word may hang over the edge, because nobody sees it.
        if current_points + width(word.trim_end_matches(' ')) > width_max_points {
            if !current.trim().is_empty() {
                lines.push(std::mem::take(&mut current));
                current_points = 0.0;
            }
            if width(word.trim_end_matches(' ')) > width_max_points {
                for character in word.chars() {
                    let character_points = width(character.encode_utf8(&mut [0; 4]));
                    if current_points + character_points > width_max_points && !current.is_empty() {
                        lines.push(std::mem::take(&mut current));
                        current_points = 0.0;
                    }
                    current.push(character);
                    current_points += character_points;
                }
                continue;
            }
        }
        current.push_str(word);
        current_points += width(word);
    }
    lines.push(current);
    for line in &mut lines {
        line.truncate(line.trim_end_matches(' ').len());
    }
    lines
}

/// Cuts a line after every gap between words, so that the parts add up to the line.
fn words(line: &str) -> Vec<&str> {
    let mut words: Vec<&str> = Vec::new();
    let mut start = 0;
    let mut previous: Option<char> = None;
    for (offset, character) in line.char_indices() {
        let can_break = previous.is_some_and(|previous| {
            (previous == ' ' && character != ' ')
                || (can_end_line_after(previous) && character.is_alphanumeric())
        });
        if can_break {
            words.push(&line[start..offset]);
            start = offset;
        }
        previous = Some(character);
    }
    words.push(&line[start..]);
    assert_eq!(words.iter().map(|word| word.len()).sum::<usize>(), line.len());
    words
}

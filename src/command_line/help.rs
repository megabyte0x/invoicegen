//! Explains a command in words.

use super::{CommandSpec, PROGRAM};

const HELP_ABOUT: &str = "Print this message or the help of the given subcommand(s)";
const COLUMN_GAP: usize = 2;

/// Explains the last command of the path that leads to it.
pub fn render_help(path: &[&'static CommandSpec]) -> String {
    let command = *path.last().expect("a path has at least the program");
    let mut sections = vec![command.about.to_string(), usage(path)];

    let mut commands: Vec<(String, String)> = Vec::new();
    for subcommand in command.subcommands {
        commands.push((subcommand.name.to_string(), subcommand.about.to_string()));
    }
    if command.is_group() {
        commands.push(("help".to_string(), HELP_ABOUT.to_string()));
    }
    let mut arguments: Vec<(String, String)> = Vec::new();
    for positional in command.positionals {
        let help = with_choices(positional.help, positional.value.choices);
        arguments.push((format!("<{}>", positional.value.name), help));
    }
    let mut options: Vec<(String, String)> = Vec::new();
    for option in command.options_all() {
        let choices = option.value.as_ref().map_or(&[][..], |value| value.choices);
        // Room for the short form that only the last two have.
        options.push((format!("    {}", option.usage()), with_choices(option.help, choices)));
    }
    options.push(("-h, --help".to_string(), "Print help".to_string()));
    if path.len() == 1 {
        options.push(("-V, --version".to_string(), "Print version".to_string()));
    }

    for (title, rows) in [("Commands", commands), ("Arguments", arguments), ("Options", options)] {
        if !rows.is_empty() {
            sections.push(format!("{title}:\n{}", columns(&rows)));
        }
    }
    if !command.examples.is_empty() {
        let lines: Vec<String> =
            command.examples.iter().map(|example| format!("  {PROGRAM} {example}")).collect();
        sections.push(format!("Examples:\n{}", lines.join("\n")));
    }
    sections.join("\n\n") + "\n"
}

fn usage(path: &[&'static CommandSpec]) -> String {
    let command = path.last().expect("a path has at least the program");
    let mut words = vec![format!("Usage: {PROGRAM}")];
    words.extend(path.iter().skip(1).map(|command| command.name.to_string()));
    words.push("[OPTIONS]".to_string());
    if command.is_group() {
        words.push("[COMMAND]".to_string());
    }
    let positionals = command.positionals.iter();
    words.extend(positionals.map(|positional| format!("<{}>", positional.value.name)));
    words.join(" ")
}

fn with_choices(help: &str, choices: &[&str]) -> String {
    if choices.is_empty() {
        return help.to_string();
    }
    format!("{help} [possible values: {}]", choices.join(", "))
}

/// Lines up the second column.
fn columns(rows: &[(String, String)]) -> String {
    assert!(!rows.is_empty());
    let width = rows.iter().map(|(name, _)| name.chars().count()).max().unwrap_or(0) + COLUMN_GAP;
    let lines: Vec<String> =
        rows.iter().map(|(name, help)| format!("  {name:width$}{help}")).collect();
    lines.join("\n")
}

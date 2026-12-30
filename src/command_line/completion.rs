//! Scripts that complete commands and options in a shell.
//!
//! The three shells share one idea: walk over the words typed so far to find the command, then
//! offer what the table has for it.

use super::table::FORMAT;
use super::{CommandSpec, OptionSpec, PROGRAM, ROOT};

/// npm and Homebrew install the tool under this name too.
const PROGRAM_SHORT: &str = "invoicegen";

const HELP_ABOUT: &str = "Print help";

/// One command, with the words that lead to it: empty for the program itself, then `client`, then
/// `client list`.
struct Entry {
    path: String,
    command: &'static CommandSpec,
}

pub fn completion_script(shell: &str) -> String {
    let entries = entries();
    let script = match shell {
        "bash" => bash(&entries),
        "zsh" => zsh(&entries),
        "fish" => fish(&entries),
        _ => unreachable!("the parser accepts no other shell"),
    };
    assert!(script.ends_with('\n'));
    script
}

fn entries() -> Vec<Entry> {
    let mut entries = vec![Entry { path: String::new(), command: &ROOT }];
    for group in ROOT.subcommands {
        entries.push(Entry { path: group.name.to_string(), command: group });
        for command in group.subcommands {
            entries.push(Entry { path: format!("{} {}", group.name, command.name), command });
        }
    }
    assert!(entries.iter().all(|entry| !entry.path.starts_with(' ')));
    entries
}

fn bash(entries: &[Entry]) -> String {
    let mut words = String::new();
    let mut values = String::new();
    for Entry { path, command } in entries {
        let mut offered: Vec<String> =
            command.subcommands.iter().map(|subcommand| subcommand.name.to_string()).collect();
        for positional in command.positionals {
            offered.extend(positional.value.choices.iter().map(ToString::to_string));
        }
        offered.extend(command.options_all().map(|option| format!("--{}", option.name)));
        offered.push("--help".to_string());
        words.push_str(&format!("        \"{path}\") offered=\"{}\" ;;\n", offered.join(" ")));

        for option in command.options_all() {
            let Some(value) = &option.value else {
                continue;
            };
            let action = if value.is_path() {
                "COMPREPLY=($(compgen -f -- \"$current\"))".to_string()
            } else {
                format!("COMPREPLY=($(compgen -W \"{}\" -- \"$current\"))", value.choices.join(" "))
            };
            let pattern = format!("\"{path} --{}\"", option.name);
            values.push_str(&format!("        {pattern}) {action}; return ;;\n"));
        }
    }
    format!(
        r#"# Completes {PROGRAM} in bash.
_invoicegen_rs() {{
    local current="${{COMP_WORDS[COMP_CWORD]}}"
    local previous="${{COMP_WORDS[COMP_CWORD - 1]}}"
    local command="" offered="" word index
    COMPREPLY=()
    for ((index = 1; index < COMP_CWORD; index++)); do
        word="${{COMP_WORDS[index]}}"
        case "$command:$word" in
{}
            {}) index=$((index + 1)) ;;
        esac
    done
    case "$command $previous" in
{values}    esac
    case "$command" in
{words}    esac
    COMPREPLY=($(compgen -W "$offered" -- "$current"))
}}
complete -o default -F _invoicegen_rs {PROGRAM} {PROGRAM_SHORT}
"#,
        command_steps(entries, 12),
        options_with_values(),
    )
}

fn zsh(entries: &[Entry]) -> String {
    let mut offers = String::new();
    let mut values = String::new();
    for Entry { path, command } in entries {
        let mut lines: Vec<String> = Vec::new();
        for subcommand in command.subcommands {
            lines.push(format!("commands+=('{}:{}')", subcommand.name, subcommand.about));
        }
        for positional in command.positionals {
            for choice in positional.value.choices {
                lines.push(format!("commands+=('{choice}')"));
            }
            if positional.value.is_path() {
                lines.push("files=1".to_string());
            }
        }
        for option in command.options_all() {
            lines.push(format!("options+=('--{}:{}')", option.name, option.help));
        }
        let body = lines.join("\n            ");
        offers.push_str(&format!("        \"{path}\")\n            {body}\n            ;;\n"));

        for option in command.options_all() {
            let Some(value) = &option.value else {
                continue;
            };
            let action = if value.is_path() {
                "_files".to_string()
            } else if value.choices.is_empty() {
                format!("_message '{}'", value.name)
            } else {
                format!("compadd -- {}", value.choices.join(" "))
            };
            let pattern = format!("\"{path} --{}\"", option.name);
            values.push_str(&format!("        {pattern}) {action}; return ;;\n"));
        }
    }
    format!(
        r#"#compdef {PROGRAM} {PROGRAM_SHORT}
# Completes {PROGRAM} in zsh.
_invoicegen-rs() {{
    local command="" previous="${{words[CURRENT - 1]}}" word index files=0
    local -a commands options
    for ((index = 2; index < CURRENT; index++)); do
        word="${{words[index]}}"
        case "$command:$word" in
{}
            {}) index=$((index + 1)) ;;
        esac
    done
    case "$command $previous" in
{values}    esac
    case "$command" in
{offers}    esac
    options+=('--help:{HELP_ABOUT}')
    if [[ "$PREFIX" != -* ]]; then
        (( $#commands )) && _describe 'command' commands
        (( files )) && _files
    fi
    _describe 'option' options
}}

if [ "$funcstack[1]" = "_invoicegen-rs" ]; then
    _invoicegen-rs "$@"
else
    compdef _invoicegen-rs {PROGRAM} {PROGRAM_SHORT}
fi
"#,
        command_steps(entries, 12),
        options_with_values(),
    )
}

fn fish(entries: &[Entry]) -> String {
    // In quotes, or the shell takes the pattern for the name of a file.
    let options = options_with_values().replace('|', "' '");
    let mut lines = String::new();
    for Entry { path, command } in entries {
        let complete = format!("invoicegen_rs_complete \"{path}\"");
        for subcommand in command.subcommands {
            let (name, about) = (subcommand.name, subcommand.about);
            lines.push_str(&format!("{complete} --arguments {name} --description '{about}'\n"));
        }
        for positional in command.positionals {
            let choices = positional.value.choices.join(" ");
            if positional.value.is_path() {
                lines.push_str(&format!("{complete} --force-files\n"));
            } else if !choices.is_empty() {
                lines.push_str(&format!("{complete} --arguments '{choices}'\n"));
            }
        }
        for option in command.options_all() {
            lines.push_str(&format!("{complete} {}\n", fish_option(option)));
        }
        let help = format!("--long-option help --short-option h --description '{HELP_ABOUT}'");
        lines.push_str(&format!("{complete} {help}\n"));
    }
    format!(
        r#"# Completes {PROGRAM} in fish.
function __invoicegen_rs_command
    # Prints the command that the words before the cursor lead to.
    # The long form of these options has changed between versions, the short form has not.
    set --local words (commandline -opc)
    set --erase words[1]
    set --local command ""
    set --local skip 0
    for word in $words
        if test $skip -eq 1
            set skip 0
            continue
        end
        switch "$command:$word"
{}
            case '{}'
                set skip 1
        end
    end
    echo $command
end

function __invoicegen_rs_at
    test (__invoicegen_rs_command) = "$argv[1]"
end

function invoicegen_rs_complete
    for program in {PROGRAM} {PROGRAM_SHORT}
        complete --command $program --condition "__invoicegen_rs_at '$argv[1]'" $argv[2..-1]
    end
end

complete --command {PROGRAM} --no-files
complete --command {PROGRAM_SHORT} --no-files
{lines}functions --erase invoicegen_rs_complete
"#,
        fish_command_steps(entries),
        options,
    )
}

fn fish_option(option: &OptionSpec) -> String {
    let argument = match &option.value {
        None => String::new(),
        Some(value) if value.is_path() => " --require-parameter --force-files".to_string(),
        Some(value) if value.choices.is_empty() => " --exclusive".to_string(),
        Some(value) => format!(" --exclusive --arguments '{}'", value.choices.join(" ")),
    };
    format!("--long-option {}{argument} --description '{}'", option.name, option.help)
}

/// Cases that take the walk from one command to the next: `client:list` leads to `client list`.
fn command_steps(entries: &[Entry], indentation: usize) -> String {
    let steps = entries.iter().skip(1).map(|Entry { path, .. }| {
        format!("{:indentation$}\"{}\") command=\"{path}\" ;;", "", step(path))
    });
    steps.collect::<Vec<String>>().join("\n")
}

fn fish_command_steps(entries: &[Entry]) -> String {
    let steps = entries.iter().skip(1).map(|Entry { path, .. }| {
        format!("            case \"{}\"\n                set command \"{path}\"", step(path))
    });
    steps.collect::<Vec<String>>().join("\n")
}

fn step(path: &str) -> String {
    match path.split_once(' ') {
        Some((group, name)) => format!("{group}:{name}"),
        None => format!(":{path}"),
    }
}

/// Options that can stand between the program and its command, and take a value. The walk skips
/// the value, because a file may be called `client`.
fn options_with_values() -> String {
    let options = ROOT.options.iter().chain([&FORMAT]);
    let patterns: Vec<String> = options.map(|option| format!("*:--{}", option.name)).collect();
    patterns.join("|")
}

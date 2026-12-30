//! The command line: which commands exist, how arguments become one of them, and how the tool
//! explains itself.
//!
//! One table describes every command. The parser, the help and the shell completions all read it,
//! so they cannot disagree.

mod completion;
mod help;
mod parse;
mod table;

pub use completion::completion_script;
pub use parse::{parse, Arguments, Invocation};
pub use table::ROOT;

pub const PROGRAM: &str = "invoicegen-rs";

pub struct CommandSpec {
    pub name: &'static str,
    pub about: &'static str,
    pub examples: &'static [&'static str],
    pub options: &'static [OptionSpec],
    pub positionals: &'static [PositionalSpec],
    pub subcommands: &'static [CommandSpec],
}

#[derive(Clone, Copy)]
pub struct OptionSpec {
    /// Without the two dashes.
    pub name: &'static str,
    /// What the option takes. A flag takes nothing.
    pub value: Option<ValueSpec>,
    pub help: &'static str,
    pub is_repeatable: bool,
}

pub struct PositionalSpec {
    pub value: ValueSpec,
    pub help: &'static str,
}

#[derive(Clone, Copy)]
pub struct ValueSpec {
    pub name: &'static str,
    /// Empty when any value goes.
    pub choices: &'static [&'static str],
}

impl CommandSpec {
    pub fn subcommand(&'static self, name: &str) -> Option<&'static Self> {
        self.subcommands.iter().find(|command| command.name == name)
    }

    /// Every command takes `--format`, so that it can stand anywhere.
    pub fn option(&'static self, name: &str) -> Option<&'static OptionSpec> {
        self.options_all().find(|option| option.name == name)
    }

    pub fn options_all(&'static self) -> impl Iterator<Item = &'static OptionSpec> {
        self.options.iter().chain(std::iter::once(&table::FORMAT))
    }

    pub fn is_group(&self) -> bool {
        !self.subcommands.is_empty()
    }
}

impl OptionSpec {
    /// The option as the help and the errors show it: `--status <STATUS>`.
    pub fn usage(&self) -> String {
        match &self.value {
            Some(value) => format!("--{} <{}>", self.name, value.name),
            None => format!("--{}", self.name),
        }
    }
}

impl ValueSpec {
    pub fn accepts(&self, value: &str) -> bool {
        self.choices.is_empty() || self.choices.contains(&value)
    }

    pub fn is_path(&self) -> bool {
        matches!(self.name, "PATH" | "path")
    }
}

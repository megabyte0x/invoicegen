//! What went wrong, in a form that both a person and a script can use.

use std::fmt;
use std::path::Path;

/// The first line of every error. Scripts match on these words, so they never change.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum ErrorCode {
    CommandFailed,
    DestructiveActionRequiresForce,
    InvalidArguments,
    InvalidStore,
    InvalidValue,
    IoError,
    MissingArgument,
    MissingValue,
    NotFound,
    UnknownCommand,
    ValidationFailed,
}

impl ErrorCode {
    fn as_str(self) -> &'static str {
        match self {
            Self::CommandFailed => "command_failed",
            Self::DestructiveActionRequiresForce => "destructive_action_requires_force",
            Self::InvalidArguments => "invalid_arguments",
            Self::InvalidStore => "invalid_store",
            Self::InvalidValue => "invalid_value",
            Self::IoError => "io_error",
            Self::MissingArgument => "missing_argument",
            Self::MissingValue => "missing_value",
            Self::NotFound => "not_found",
            Self::UnknownCommand => "unknown_command",
            Self::ValidationFailed => "validation_failed",
        }
    }
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct CliError {
    code: ErrorCode,
    message: String,
    hint: Option<&'static str>,
}

impl CliError {
    pub(crate) fn new(code: ErrorCode, message: impl Into<String>) -> Self {
        let message = message.into();
        assert!(!message.is_empty(), "an error says what is wrong");
        Self { code, message, hint: None }
    }

    pub(crate) fn with_hint(self, hint: &'static str) -> Self {
        assert!(!hint.is_empty());
        assert!(self.hint.is_none(), "an error has one hint");
        Self { hint: Some(hint), ..self }
    }

    pub(crate) fn not_found(what: &str, id: &str) -> Self {
        assert!(!what.is_empty());
        Self::new(ErrorCode::NotFound, format!("{what} not found: {id}"))
    }

    pub(crate) fn invalid_value(message: impl Into<String>) -> Self {
        Self::new(ErrorCode::InvalidValue, message)
    }

    /// A file operation that the system refused. The path is in the message, because "permission
    /// denied" alone does not tell anyone where to look.
    pub(crate) fn io(action: &str, path: &Path, error: &std::io::Error) -> Self {
        assert!(!action.is_empty());
        Self::new(ErrorCode::IoError, format!("failed to {action} {}: {error}", path.display()))
    }

    #[must_use]
    pub fn code(&self) -> ErrorCode {
        self.code
    }
}

impl fmt::Display for CliError {
    fn fmt(&self, formatter: &mut fmt::Formatter) -> fmt::Result {
        write!(formatter, "error: {}\nmessage: {}\n", self.code.as_str(), self.message)?;
        if let Some(hint) = self.hint {
            writeln!(formatter, "hint: {hint}")?;
        }
        Ok(())
    }
}

impl std::error::Error for CliError {}

//! The defaults that a person sets once, in a small JSON file.

use crate::error::{CliError, ErrorCode};
use crate::json::{self, JsonValue};
use crate::limits::CONFIG_SIZE_BYTES_MAX;
use crate::output::OutputFormat;
use crate::store::files;
use crate::store::location::Environment;
use std::path::{Path, PathBuf};

const CONFIG_FILE_NAME: &str = "config.json";

#[derive(Clone, Debug, Default, PartialEq)]
pub struct CliConfig {
    pub store_path: Option<PathBuf>,
    pub output_format: Option<OutputFormat>,
}

impl CliConfig {
    /// A config that does not exist is one where nothing is set.
    pub fn load(path: &Path) -> Result<Self, CliError> {
        if !files::exists(path)? {
            return Ok(Self::default());
        }
        let text = files::read_text(path, CONFIG_SIZE_BYTES_MAX, ErrorCode::InvalidValue)?;
        json::parse(&text).and_then(|value| Self::decode(&value)).map_err(|reason| {
            CliError::new(
                ErrorCode::InvalidValue,
                format!("cannot read the config at {}: {reason}", path.display()),
            )
        })
    }

    pub fn save(&self, path: &Path) -> Result<(), CliError> {
        let text = json::stringify_pretty(&self.encode()?);
        files::create_directory_of(path)?;
        files::replace(path, text.as_bytes())
    }

    fn decode(value: &JsonValue) -> Result<Self, String> {
        let JsonValue::Object(entries) = value else {
            return Err("config root must be a JSON object".to_string());
        };
        let text = |key: &str| match entries.get(key) {
            None | Some(JsonValue::Null) => Ok(None),
            Some(JsonValue::String(text)) => Ok(Some(text.as_str())),
            Some(_) => Err(format!("{key} must be text")),
        };
        let store_path = text("storePath")?.filter(|path| !path.is_empty()).map(PathBuf::from);
        let output_format = match text("defaultOutput")? {
            Some(name) => Some(
                OutputFormat::parse(name)
                    .ok_or_else(|| format!("unsupported output format: {name}"))?,
            ),
            None => None,
        };
        Ok(Self { store_path, output_format })
    }

    fn encode(&self) -> Result<JsonValue, CliError> {
        let mut entries = json::JsonObject::new();
        if let Some(store_path) = &self.store_path {
            // JSON holds only Unicode. Writing a changed path would point at another store.
            let Some(text) = store_path.to_str() else {
                return Err(CliError::invalid_value("the store path is not valid Unicode"));
            };
            entries.insert("storePath".to_string(), json::string(text));
        }
        if let Some(output_format) = self.output_format {
            entries.insert("defaultOutput".to_string(), json::string(output_format.as_str()));
        }
        Ok(JsonValue::Object(entries))
    }
}

pub fn default_config_path(platform: &str, environment: &Environment) -> PathBuf {
    assert!(!platform.is_empty());
    if let Some(path) = environment.value_filled("INVOICEGEN_CONFIG") {
        return PathBuf::from(path);
    }
    let directory = match platform {
        "macos" => environment
            .home_or_here()
            .join("Library")
            .join("Application Support")
            .join("InvoiceGen"),
        "windows" => environment
            .windows_data_directory()
            .unwrap_or_else(|| PathBuf::from("."))
            .join("InvoiceGen"),
        _ => environment
            .value("XDG_CONFIG_HOME")
            .map_or_else(|| environment.home_or_here().join(".config"), PathBuf::from)
            .join("invoicegen"),
    };
    directory.join(CONFIG_FILE_NAME)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_config_follows_each_platform() {
        let variables =
            [("HOME", "/home/ada"), ("APPDATA", "/data"), ("XDG_CONFIG_HOME", "/config")];
        let environment = Environment::new(&variables);
        let path = |platform: &str| default_config_path(platform, &environment);
        assert_eq!(path("linux"), Path::new("/config/invoicegen/config.json"));
        assert_eq!(path("windows"), Path::new("/data/InvoiceGen/config.json"));
        assert_eq!(
            path("macos"),
            Path::new("/home/ada/Library/Application Support/InvoiceGen/config.json"),
        );
        let environment = Environment::new(&variables[..1]);
        let path = default_config_path("linux", &environment);
        assert_eq!(path, Path::new("/home/ada/.config/invoicegen/config.json"));
    }
}

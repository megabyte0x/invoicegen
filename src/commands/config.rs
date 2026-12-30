use super::Context;
use crate::error::{CliError, ErrorCode};
use crate::json;
use crate::output::{Facts, OutputFormat};
use std::path::PathBuf;

pub fn path(context: &Context) -> String {
    format!("{}\n", context.config_path.display())
}

pub fn show(context: &Context) -> String {
    let config_path = context.config_path.display().to_string();
    let store_path = context
        .config
        .store_path
        .as_ref()
        .map_or_else(String::new, |path| path.display().to_string());
    let output_format = context.config.output_format.unwrap_or(OutputFormat::Text).as_str();
    let store_label = if store_path.is_empty() { "default" } else { &store_path };
    let text =
        format!("Config: {config_path}\nStore: {store_label}\nDefault Output: {output_format}\n");
    Facts {
        names: ["setting", "value"],
        values: [
            ("configPath", json::string(config_path)),
            ("storePath", json::string(&store_path)),
            ("defaultOutput", json::string(output_format)),
        ],
        text: &text,
    }
    .render(context.format)
}

pub fn set(context: &Context) -> Result<String, CliError> {
    let arguments = &context.arguments;
    let mut config = context.config.clone();
    if let Some(store_path) = arguments.option("store") {
        config.store_path = Some(PathBuf::from(store_path));
    }
    let output_format = match (arguments.option("default-output"), arguments.option("output")) {
        (Some(_), Some(_)) => {
            return Err(CliError::new(
                ErrorCode::InvalidArguments,
                "--default-output and --output mean the same and cannot be used together",
            ));
        }
        (Some(name), None) | (None, Some(name)) => Some(name),
        (None, None) => None,
    };
    if let Some(name) = output_format {
        let format = OutputFormat::parse(name).expect("the parser accepts only known formats");
        config.output_format = Some(format);
    }
    config.save(&context.config_path)?;
    Ok(format!("Updated config at {}\n", context.config_path.display()))
}

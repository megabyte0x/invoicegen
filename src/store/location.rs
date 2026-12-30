//! Where the store is when nobody says otherwise. The Mac app looks in the same places.

use std::path::PathBuf;

const STORE_FILE_NAME: &str = "store.json";
const OVERRIDE_VARIABLE: &str = "INVOICEGEN_APP_STORE";

/// A list of names and values, so that a test can give another one than this process has.
pub struct Environment<'a> {
    variables: &'a [(&'a str, &'a str)],
}

#[must_use]
pub fn default_store_path_for_environment(platform: &str, environment: &[(&str, &str)]) -> PathBuf {
    default_store_path(platform, &Environment::new(environment))
}

pub fn default_store_path(platform: &str, environment: &Environment) -> PathBuf {
    assert!(!platform.is_empty());
    if let Some(path) = environment.value_filled(OVERRIDE_VARIABLE) {
        return environment.expand_tilde(path);
    }
    let directory = match platform {
        "macos" => environment
            .value("HOME")
            .map(|home| PathBuf::from(home).join("Documents").join("InvoiceGen")),
        "windows" => environment.windows_data_directory().map(|path| path.join("InvoiceGen")),
        _ => None,
    };
    directory.unwrap_or_else(|| xdg_data_directory(environment)).join(STORE_FILE_NAME)
}

/// Versions before the store moved to Documents kept it in Application Support.
pub fn legacy_store_path(platform: &str, environment: &Environment) -> Option<PathBuf> {
    if platform != "macos" || environment.value_filled(OVERRIDE_VARIABLE).is_some() {
        return None;
    }
    let home = environment.value("HOME")?;
    let library = PathBuf::from(home).join("Library").join("Application Support");
    Some(library.join("InvoiceGen").join(STORE_FILE_NAME))
}

fn xdg_data_directory(environment: &Environment) -> PathBuf {
    let data = match environment.value_filled("XDG_DATA_HOME") {
        Some(path) => environment.expand_tilde(path),
        None => environment.home_or_here().join(".local").join("share"),
    };
    data.join("invoicegen-app")
}

impl<'a> Environment<'a> {
    pub fn new(variables: &'a [(&'a str, &'a str)]) -> Self {
        Self { variables }
    }

    pub fn value(&self, name: &str) -> Option<&'a str> {
        assert!(!name.is_empty());
        self.variables.iter().find(|(candidate, _)| *candidate == name).map(|(_, value)| *value)
    }

    /// An empty variable counts as one that is not set.
    pub fn value_filled(&self, name: &str) -> Option<&'a str> {
        self.value(name).filter(|value| !value.is_empty())
    }

    pub fn home_or_here(&self) -> PathBuf {
        PathBuf::from(self.value("HOME").unwrap_or("."))
    }

    pub fn windows_data_directory(&self) -> Option<PathBuf> {
        ["APPDATA", "LOCALAPPDATA", "USERPROFILE", "HOME"]
            .iter()
            .find_map(|name| self.value(name))
            .map(PathBuf::from)
    }

    fn expand_tilde(&self, path: &str) -> PathBuf {
        let Some(home) = self.value("HOME") else {
            return PathBuf::from(path);
        };
        match path.strip_prefix("~/") {
            Some(rest) => PathBuf::from(home).join(rest),
            None if path == "~" => PathBuf::from(home),
            None => PathBuf::from(path),
        }
    }
}

//! The few file operations where the difference between "not there" and "cannot tell", or between
//! "replaced" and "half replaced", decides whether someone keeps their invoices.

use crate::error::{CliError, ErrorCode};
use std::fs::{self, File};
use std::io::{ErrorKind, Read, Write};
use std::path::{Path, PathBuf};

/// `Path::exists` answers false for a file that it is not allowed to look at and for a link to a
/// disk that is not connected. The store would then look empty and the next save would replace it.
/// Here only a file that is certainly not there gives false.
pub fn exists(path: &Path) -> Result<bool, CliError> {
    match fs::symlink_metadata(path) {
        Ok(_) => Ok(true),
        Err(error) => match error.kind() {
            ErrorKind::NotFound | ErrorKind::NotADirectory => Ok(false),
            _ => Err(CliError::io("read", path, &error)),
        },
    }
}

/// Reads a text file, but never more than `size_bytes_max` of it. A file can grow after someone
/// has asked for its size, and a pipe has none, so the limit is on the reading itself.
///
/// `code` is the error for a file that can be read and holds something else.
pub fn read_text(path: &Path, size_bytes_max: u64, code: ErrorCode) -> Result<String, CliError> {
    assert!(size_bytes_max > 0);
    let failure = |error: std::io::Error| CliError::io("read", path, &error);
    let file = File::open(path).map_err(failure)?;
    let mut bytes: Vec<u8> = Vec::new();
    file.take(size_bytes_max + 1).read_to_end(&mut bytes).map_err(failure)?;
    if bytes.len() as u64 > size_bytes_max {
        return Err(CliError::new(
            code,
            format!(
                "{} has more than {size_bytes_max} bytes, so this is probably another file",
                path.display()
            ),
        ));
    }
    String::from_utf8(bytes)
        .map_err(|_| CliError::new(code, format!("{} is not UTF-8 text", path.display())))
}

/// Puts new contents in place of a file in a single step.
///
/// The contents go to a file next to the target first and reach the disk before that file takes
/// the target's name. If the power fails halfway, the old file is still whole.
pub fn replace(path: &Path, contents: &[u8]) -> Result<(), CliError> {
    let target = resolve_links(path)?;
    let temporary = with_suffix(&target, "tmp");
    let result = write_and_sync(&temporary, contents, &target)
        .map_err(|error| CliError::io("write", &temporary, &error))
        .and_then(|()| {
            fs::rename(&temporary, &target).map_err(|error| CliError::io("write", path, &error))
        });
    if result.is_err() {
        // The first error is the one to report. The leftover is harmless, and the next save
        // writes over it.
        let _ = fs::remove_file(&temporary);
        return result;
    }
    sync_directory(&target);
    Ok(())
}

/// Puts a copy of one file in the place of another in a single step. The old copy stays until the
/// new one is complete.
pub fn replace_with_copy(path: &Path, source: &Path) -> Result<(), CliError> {
    let contents = fs::read(source).map_err(|error| CliError::io("read", source, &error))?;
    replace(path, &contents)
}

pub fn create_directory_of(path: &Path) -> Result<(), CliError> {
    let Some(directory) = path.parent() else {
        return Err(CliError::new(
            ErrorCode::CommandFailed,
            format!("store path has no parent: {}", path.display()),
        ));
    };
    fs::create_dir_all(directory).map_err(|error| CliError::io("create", directory, &error))
}

/// Adds to the whole file name, so that `store.json` gives `store.json.bak`.
pub fn with_suffix(path: &Path, suffix: &str) -> PathBuf {
    assert!(!suffix.is_empty());
    let mut file_name = path.file_name().unwrap_or("store.json".as_ref()).to_os_string();
    file_name.push(".");
    file_name.push(suffix);
    path.with_file_name(file_name)
}

/// Some people keep the store in a synchronized folder and leave a link in its place. Renaming a
/// file over the link would cut that connection, so the file behind the link is replaced.
fn resolve_links(path: &Path) -> Result<PathBuf, CliError> {
    let is_link = fs::symlink_metadata(path).is_ok_and(|metadata| metadata.is_symlink());
    if !is_link {
        return Ok(path.to_path_buf());
    }
    fs::canonicalize(path).map_err(|error| CliError::io("follow the link", path, &error))
}

fn write_and_sync(temporary: &Path, contents: &[u8], target: &Path) -> std::io::Result<()> {
    let mut file = File::create(temporary)?;
    // Someone may have made the store readable to themselves alone.
    if let Ok(metadata) = fs::metadata(target) {
        file.set_permissions(metadata.permissions())?;
    }
    file.write_all(contents)?;
    file.sync_all()
}

/// Makes the new name last through a power failure as well. The new contents are in place already,
/// and some file systems refuse this call, so a refusal is not a failure to save.
fn sync_directory(path: &Path) {
    if let Some(Ok(directory)) = path.parent().map(File::open) {
        let _ = directory.sync_all();
    }
}

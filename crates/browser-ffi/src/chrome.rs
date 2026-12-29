//! Extensions from Chrome's store. The rules are in the `crx` crate; this reads and writes the files.

use std::{fs, path::Path, time::UNIX_EPOCH};

#[derive(Debug, uniffi::Error)]
pub enum PackageError {
    /// What arrived is not an extension. The store sends nothing for those it no longer offers.
    NotAPackage,
    /// It is not signed by the extension that was asked for.
    Untrusted,
    /// It tries to write outside its folder, or takes far too much room.
    Unsafe,
    Disk {
        why: String,
    },
}

impl std::fmt::Display for PackageError {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        write!(f, "{self:?}")
    }
}

impl From<crx::Error> for PackageError {
    fn from(error: crx::Error) -> Self {
        match error {
            crx::Error::NotAPackage => Self::NotAPackage,
            crx::Error::Signature | crx::Error::WrongExtension => Self::Untrusted,
            crx::Error::Unsafe | crx::Error::TooBig => Self::Unsafe,
            crx::Error::Disk(error) => Self::Disk { why: error.to_string() },
        }
    }
}

impl From<std::io::Error> for PackageError {
    fn from(error: std::io::Error) -> Self {
        crx::Error::Disk(error).into()
    }
}

/// The version of Chrome that the store is told it talks to. It moves on by itself, so that it never looks old.
#[uniffi::export]
pub fn chrome_version() -> String {
    let now = UNIX_EPOCH.elapsed().map_or(0, |since| since.as_secs());
    crx::chrome_version(now)
}

/// The id in the address of an extension's page in the store.
#[uniffi::export]
pub fn chrome_id_in(address: &str) -> Option<String> {
    crx::id_in(address).map(str::to_owned)
}

#[uniffi::export]
pub fn chrome_package_address(id: &str) -> Option<String> {
    crx::is_id(id).then(|| crx::download_address(id, &chrome_version()))
}

#[uniffi::export]
pub fn chrome_update_address(id: &str, version: &str) -> Option<String> {
    crx::is_id(id).then(|| crx::update_address(id, version, &chrome_version()))
}

/// The version on offer, if it is later than the one here.
#[uniffi::export]
pub fn chrome_update_in(answer: &str, installed: &str) -> Option<String> {
    crx::update_in(answer).filter(|offered| crx::is_newer(offered, installed))
}

/// Checks the package in this file and unpacks it into a folder that is not there yet. Returns the permissions it asks
/// for that will not be there.
#[uniffi::export]
pub fn chrome_unpack(package: &str, id: &str, folder: &str) -> Result<Vec<String>, PackageError> {
    let bytes = fs::read(package)?;
    let folder = Path::new(folder);
    let unpacked = crx::unpack(crx::open(&bytes, id)?, folder);
    if unpacked.is_err() {
        let _ = fs::remove_dir_all(folder);
    }
    unpacked?;
    let manifest = fs::read_to_string(folder.join("manifest.json")).map_err(|_| PackageError::NotAPackage)?;
    Ok(crx::missing(&manifest))
}

/// The ZIP inside the package, after the same checks.
#[uniffi::export]
pub fn chrome_zip(package: &str, id: &str, to: &str) -> Result<(), PackageError> {
    let bytes = fs::read(package)?;
    Ok(fs::write(to, crx::open(&bytes, id)?)?)
}

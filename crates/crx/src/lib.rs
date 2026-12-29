//! Chrome's extension packages (CRX3): a ZIP behind a signed header. The id of an extension is a hash of the key that
//! signed it, so a package shows by itself that it is the one that was asked for.

use std::{
    fs,
    io::{self, Cursor, Read},
    path::Path,
};

use p256::ecdsa::signature::hazmat::PrehashVerifier;
use rsa::pkcs8::DecodePublicKey;
use sha2::{Digest, Sha256};

mod manifest;
pub use manifest::{is_newer, missing};

/// Where Chrome's extensions are offered.
pub const STORE: &str = "chromewebstore.google.com";

/// What an extension may take on disk, so that a package cannot fill it.
const MAX_UNPACKED: u64 = 512 << 20;
const MAX_FILES: usize = 20_000;

#[derive(Debug)]
pub enum Error {
    NotAPackage,
    /// It was changed after it was signed, or nobody signed it.
    Signature,
    /// It is a good package of another extension.
    WrongExtension,
    /// Something in it would be written outside its folder.
    Unsafe,
    TooBig,
    Disk(io::Error),
}

impl From<io::Error> for Error {
    fn from(error: io::Error) -> Self {
        Self::Disk(error)
    }
}

/// The major version of Chrome that stands for this moment, in seconds since 1970: 160 at the end of 2026, and one more
/// every four weeks, which is no faster than Chrome itself.
pub fn chrome_version(now: u64) -> String {
    const THEN: u64 = 1_798_502_400;
    format!("{}.0.0.0", 160 + now.saturating_sub(THEN) / (28 * 24 * 60 * 60))
}

/// An id is 32 letters from a to p.
pub fn is_id(id: &str) -> bool {
    id.len() == 32 && id.bytes().all(|b| (b'a'..=b'p').contains(&b))
}

/// The id in the address of an extension's page in the store, new or old.
pub fn id_in(address: &str) -> Option<&str> {
    let rest = address.strip_prefix("https://")?;
    let rest = rest
        .strip_prefix("chromewebstore.google.com/detail/")
        .or_else(|| rest.strip_prefix("chrome.google.com/webstore/detail/"))?;
    let path = rest.split(['?', '#']).next()?;
    path.trim_end_matches('/').rsplit('/').next().filter(|last| is_id(last))
}

/// Where the newest version of one is handed out. `chrome` is the version of Chrome that asks.
pub fn download_address(id: &str, chrome: &str) -> String {
    format!(
        "https://clients2.google.com/service/update2/crx?response=redirect&prodversion={chrome}&acceptformat=crx3&x=id%3D{id}%26uc"
    )
}

/// Where to ask whether there is a newer version than this one.
pub fn update_address(id: &str, version: &str, chrome: &str) -> String {
    let version: String = version.chars().filter(|c| c.is_ascii_digit() || *c == '.').collect();
    format!(
        "https://clients2.google.com/service/update2/crx?response=updatecheck&prodversion={chrome}&acceptformat=crx3&x=id%3D{id}%26v%3D{version}%26uc"
    )
}

/// The version that the update service offers, if there is a newer one.
pub fn update_in(answer: &str) -> Option<String> {
    let start = answer.find("<updatecheck ")?;
    let tag = &answer[start..start + answer[start..].find('>')?];
    let value = |name: &str| {
        let from = tag.find(&format!(" {name}=\""))? + name.len() + 3;
        Some(&tag[from..from + tag[from..].find('"')?])
    };
    (value("status")? == "ok").then(|| value("version").map(str::to_owned))?
}

/// Checks that the package is signed by the extension with this id, and returns the ZIP in it.
pub fn open<'a>(package: &'a [u8], id: &str) -> Result<&'a [u8], Error> {
    let rest = package.strip_prefix(b"Cr24").ok_or(Error::NotAPackage)?;
    let number = |bytes: &[u8]| bytes.first_chunk().map(|n| u32::from_le_bytes(*n)).ok_or(Error::NotAPackage);
    if number(rest)? != 3 {
        return Err(Error::NotAPackage);
    }
    let length = number(&rest[4..])? as usize;
    let (header, zip) = rest[8..].split_at_checked(length).ok_or(Error::NotAPackage)?;

    let header = fields(header)?;
    let signed = header.iter().find(|f| f.0 == 10000).ok_or(Error::NotAPackage)?.1;
    let owner = fields(signed)?.into_iter().find(|f| f.0 == 1).ok_or(Error::NotAPackage)?.1;
    if id_of(owner) != id {
        return Err(Error::WrongExtension);
    }

    let digest = Sha256::new()
        .chain_update(b"CRX3 SignedData\0")
        .chain_update((signed.len() as u32).to_le_bytes())
        .chain_update(signed)
        .chain_update(zip)
        .finalize();

    let mut by_owner = false;
    for (kind, proof) in header.iter().filter(|f| f.0 == 2 || f.0 == 3) {
        let proof = fields(proof)?;
        let part = |number| proof.iter().find(|f| f.0 == number).map(|f| f.1).ok_or(Error::Signature);
        let (key, signature) = (part(1)?, part(2)?);
        let good = if *kind == 2 {
            rsa::PublicKey::from_public_key_der(key).ok().is_some_and(|key| {
                let key = rsa::pkcs1v15::VerifyingKey::<Sha256>::new(key);
                rsa::pkcs1v15::Signature::try_from(signature)
                    .is_ok_and(|signature| key.verify_prehash(&digest, &signature).is_ok())
            })
        } else {
            p256::ecdsa::VerifyingKey::from_public_key_der(key).ok().is_some_and(|key| {
                p256::ecdsa::Signature::from_der(signature)
                    .is_ok_and(|signature| key.verify_prehash(&digest, &signature).is_ok())
            })
        };
        if !good {
            return Err(Error::Signature);
        }
        by_owner |= Sha256::digest(key)[..16] == *owner;
    }
    if by_owner { Ok(zip) } else { Err(Error::Signature) }
}

/// The id that stands for this hash of a key: each half of a byte as a letter from a to p.
fn id_of(hash: &[u8]) -> String {
    hash.iter().flat_map(|b| [b >> 4, b & 15]).map(|n| char::from(b'a' + n)).collect()
}

/// The fields of a protobuf message that hold bytes, which is all that the header of a package is read for.
fn fields(mut data: &[u8]) -> Result<Vec<(u64, &[u8])>, Error> {
    fn number(data: &mut &[u8]) -> Result<u64, Error> {
        let mut value = 0;
        for shift in (0..64).step_by(7) {
            let (byte, rest) = data.split_first().ok_or(Error::NotAPackage)?;
            *data = rest;
            value |= u64::from(byte & 0x7f) << shift;
            if byte & 0x80 == 0 {
                return Ok(value);
            }
        }
        Err(Error::NotAPackage)
    }
    fn skip<'a>(data: &mut &'a [u8], length: u64) -> Result<&'a [u8], Error> {
        let (part, rest) =
            usize::try_from(length).ok().and_then(|length| data.split_at_checked(length)).ok_or(Error::NotAPackage)?;
        *data = rest;
        Ok(part)
    }
    let mut found = Vec::new();
    while !data.is_empty() {
        let tag = number(&mut data)?;
        match tag & 7 {
            0 => _ = number(&mut data)?,
            1 => _ = skip(&mut data, 8)?,
            2 => {
                let length = number(&mut data)?;
                found.push((tag >> 3, skip(&mut data, length)?));
            }
            5 => _ = skip(&mut data, 4)?,
            _ => return Err(Error::NotAPackage),
        }
    }
    Ok(found)
}

/// Unpacks into a folder. Nothing gets out of it.
pub fn unpack(zip: &[u8], folder: &Path) -> Result<(), Error> {
    let mut archive = zip::ZipArchive::new(Cursor::new(zip)).map_err(|_| Error::NotAPackage)?;
    if archive.len() > MAX_FILES {
        return Err(Error::TooBig);
    }
    fs::create_dir_all(folder)?;
    let mut room = MAX_UNPACKED;
    for i in 0..archive.len() {
        let mut file = archive.by_index(i).map_err(|_| Error::NotAPackage)?;
        let place = folder.join(file.enclosed_name().ok_or(Error::Unsafe)?);
        if file.is_symlink() {
            return Err(Error::Unsafe);
        }
        if file.is_dir() {
            fs::create_dir_all(&place)?;
            continue;
        }
        fs::create_dir_all(place.parent().unwrap_or(folder))?;
        // What a ZIP says about sizes need not be true, so what comes out is counted.
        let written = io::copy(&mut (&mut file).take(room + 1), &mut fs::File::create(&place)?)?;
        room = room.checked_sub(written).ok_or(Error::TooBig)?;
    }
    Ok(())
}

#[cfg(test)]
mod tests;

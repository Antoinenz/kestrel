use super::*;
use p256::{
    ecdsa::{SigningKey, signature::hazmat::PrehashSigner},
    pkcs8::EncodePublicKey,
};
use std::io::Write;

/// Signed with an RSA key, made once. See the id below.
const RSA: &[u8] = include_bytes!("../tests/rsa.crx");
const RSA_ID: &str = "iaoajidnbmjaaajopdefebcheogijckc";

fn field(number: u64, data: &[u8]) -> Vec<u8> {
    let varint = |mut n: u64| {
        let mut out = Vec::new();
        loop {
            out.push((n & 127) as u8 | if n > 127 { 128 } else { 0 });
            n >>= 7;
            if n == 0 {
                return out;
            }
        }
    };
    [varint(number << 3 | 2), varint(data.len() as u64), data.to_vec()].concat()
}

fn zipped(files: &[(&str, &str)]) -> Vec<u8> {
    let mut zip = zip::ZipWriter::new(Cursor::new(Vec::new()));
    let stored = zip::write::SimpleFileOptions::default().compression_method(zip::CompressionMethod::Stored);
    for (name, content) in files {
        zip.start_file(*name, stored).unwrap();
        zip.write_all(content.as_bytes()).unwrap();
    }
    zip.finish().unwrap().into_inner()
}

/// A package and its id, signed with an ECDSA key of its own.
fn signed(zip: &[u8], secret: u8) -> (Vec<u8>, String) {
    let key = SigningKey::from_slice(&[secret; 32]).unwrap();
    let public = key.verifying_key().to_public_key_der().unwrap();
    let hash = Sha256::digest(public.as_bytes());
    let data = field(1, &hash[..16]);
    let digest = Sha256::new()
        .chain_update(b"CRX3 SignedData\0")
        .chain_update((data.len() as u32).to_le_bytes())
        .chain_update(&data)
        .chain_update(zip)
        .finalize();
    let signature: p256::ecdsa::Signature = key.sign_prehash(&digest).unwrap();
    let proof = [field(1, public.as_bytes()), field(2, signature.to_der().as_bytes())].concat();
    let header = [field(3, &proof), field(10000, &data)].concat();
    let package = [
        b"Cr24".to_vec(),
        3u32.to_le_bytes().to_vec(),
        (header.len() as u32).to_le_bytes().to_vec(),
        header,
        zip.to_vec(),
    ];
    (package.concat(), id_of(&hash[..16]))
}

#[test]
fn a_package_shows_that_it_is_the_one_asked_for() {
    let zip = zipped(&[("manifest.json", "{}")]);
    let (package, id) = signed(&zip, 7);
    assert!(is_id(&id));
    assert_eq!(open(&package, &id).unwrap(), zip);
    assert_eq!(open(RSA, RSA_ID).unwrap()[..2], *b"PK");

    // Another extension's, however good.
    let (other, other_id) = signed(&zip, 8);
    assert!(matches!(open(&other, &id), Err(Error::WrongExtension)));
    assert!(matches!(open(RSA, &other_id), Err(Error::WrongExtension)));

    // Changed after it was signed.
    for mut changed in [package.clone(), RSA.to_vec()] {
        let id = if changed.len() == RSA.len() { RSA_ID } else { &id };
        let last = changed.len() - 30;
        changed[last] ^= 1;
        assert!(matches!(open(&changed, id), Err(Error::Signature)));
    }

    // Signed by someone else under this one's name.
    let stolen = {
        let (thief, _) = signed(&zip, 8);
        let honest = fields(&package[12..package.len() - zip.len()]).unwrap()[1].1.to_vec();
        let proof = fields(&thief[12..thief.len() - zip.len()]).unwrap()[0].1.to_vec();
        let header = [field(3, &proof), field(10000, &honest)].concat();
        [&package[..8], &(header.len() as u32).to_le_bytes(), &header, &zip].concat()
    };
    assert!(matches!(open(&stolen, &id), Err(Error::Signature)));

    for broken in [&b""[..], b"Cr24", &package[..20], b"PK\x03\x04 a plain ZIP"] {
        assert!(matches!(open(broken, &id), Err(Error::NotAPackage)));
    }
}

#[test]
fn nothing_gets_out_of_the_folder() {
    let root = std::env::temp_dir().join(format!("crx-test-{}", std::process::id()));
    let folder = root.join("here");
    unpack(&zipped(&[("manifest.json", "{}"), ("pages/popup.html", "hi")]), &folder).unwrap();
    assert_eq!(fs::read_to_string(folder.join("pages/popup.html")).unwrap(), "hi");

    assert!(matches!(unpack(&zipped(&[("../escaped", "x")]), &folder), Err(Error::Unsafe)));
    assert!(!root.join("escaped").exists());
    // A name from the root of the disk lands inside all the same.
    unpack(&zipped(&[("/from-the-root", "x")]), &folder).unwrap();
    assert!(folder.join("from-the-root").exists());
    fs::remove_dir_all(root).unwrap();
}

#[test]
fn addresses_of_the_store() {
    let id = "eimadpbcbfnmbkopoojfekhnkhdbieeh";
    for address in [
        "https://chromewebstore.google.com/detail/dark-reader/eimadpbcbfnmbkopoojfekhnkhdbieeh",
        "https://chromewebstore.google.com/detail/eimadpbcbfnmbkopoojfekhnkhdbieeh?hl=en",
        "https://chrome.google.com/webstore/detail/dark-reader/eimadpbcbfnmbkopoojfekhnkhdbieeh/",
    ] {
        assert_eq!(id_in(address), Some(id), "{address}");
    }
    for address in [
        "https://chromewebstore.google.com/category/extensions",
        "https://example.com/detail/eimadpbcbfnmbkopoojfekhnkhdbieeh",
        "http://chromewebstore.google.com/detail/eimadpbcbfnmbkopoojfekhnkhdbieeh",
        "https://chromewebstore.google.com/detail/dark-reader/EIMADPBCBFNMBKOPOOJFEKHNKHDBIEEH",
    ] {
        assert_eq!(id_in(address), None, "{address}");
    }
    assert!(download_address(id, "160.0").contains("x=id%3Deimadpbcbfnmbkopoojfekhnkhdbieeh%26uc"));
    assert!(update_address(id, "4.9.1&x=other", "160.0").ends_with("%26v%3D4.9.1%26uc"));
}

#[test]
fn what_the_update_service_answers() {
    let newer = r#"<gupdate><app appid="x" status="ok"><updatecheck codebase="https://a/b.crx" status="ok" version="4.9.138"/></app></gupdate>"#;
    let same =
        r#"<gupdate><app appid="x" status="ok"><updatecheck _esbAllowlist="true" status="noupdate"/></app></gupdate>"#;
    let unknown = r#"<gupdate><app appid="x" status="error-unknownApplication"/></gupdate>"#;
    assert_eq!(update_in(newer).as_deref(), Some("4.9.138"));
    assert_eq!((update_in(same), update_in(unknown), update_in("")), (None, None, None));
    assert!(is_newer("4.9.138", "4.9.9") && is_newer("2", "1.9.9.9") && !is_newer("1.0", "1.0.0.0"));
}

#[test]
fn chrome_grows_older_with_the_calendar() {
    assert_eq!(chrome_version(0), "160.0.0.0");
    assert_eq!(chrome_version(1_798_502_400 + 8 * 7 * 24 * 60 * 60), "162.0.0.0");
}

#[test]
fn what_will_not_be_there() {
    let manifest = r#"{
        // Chrome allows these.
        "name": "A // that is no comment", /* nor "this" */
        "permissions": ["storage", "sidePanel", "offscreen", "tabs", "https://example.com/*", "<all_urls>", "sidePanel"]
    }"#;
    assert_eq!(missing(manifest), ["offscreen", "sidePanel"]);
    assert_eq!(missing(r#"{"permissions": []}"#), Vec::<String>::new());
    assert_eq!(missing("not a manifest"), Vec::<String>::new());
}

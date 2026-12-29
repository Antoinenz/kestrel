//! What a manifest says, as far as WebKit does not tell it itself.

use std::cmp::Ordering;

/// Permissions of Chrome that WebKit has, or that make no difference without it.
const KNOWN: &[&str] = &[
    "activeTab",
    "alarms",
    "background",
    "clipboardRead",
    "clipboardWrite",
    "contextMenus",
    "cookies",
    "declarativeNetRequest",
    "declarativeNetRequestFeedback",
    "declarativeNetRequestWithHostAccess",
    "favicon",
    "menus",
    "nativeMessaging",
    "scripting",
    "storage",
    "tabs",
    "unlimitedStorage",
    "webNavigation",
    "webRequest",
];

/// The names of the permissions that will not be there, as the manifest has them. Addresses of pages are left out: older
/// manifests list those among the permissions.
pub fn missing(manifest: &str) -> Vec<String> {
    let Ok(manifest) = serde_json::from_str::<serde_json::Value>(&without_comments(manifest)) else {
        return Vec::new();
    };
    let asked = manifest.get("permissions").and_then(|p| p.as_array()).into_iter().flatten();
    let mut missing: Vec<String> = asked
        .filter_map(|p| p.as_str())
        .filter(|p| !p.contains("://") && *p != "<all_urls>" && !KNOWN.contains(p))
        .map(str::to_owned)
        .collect();
    missing.sort();
    missing.dedup();
    missing
}

/// Chrome lets manifests have comments, which JSON does not.
fn without_comments(text: &str) -> String {
    let mut out = String::with_capacity(text.len());
    let mut chars = text.trim_start_matches('\u{feff}').chars().peekable();
    let mut in_string = false;
    while let Some(c) = chars.next() {
        if in_string {
            out.push(c);
            match c {
                '\\' => out.extend(chars.next()),
                '"' => in_string = false,
                _ => {}
            }
        } else if c == '/' && chars.peek() == Some(&'/') {
            while chars.next_if(|c| *c != '\n').is_some() {}
        } else if c == '/' && chars.peek() == Some(&'*') {
            chars.next();
            let mut star = false;
            for c in chars.by_ref() {
                if star && c == '/' {
                    break;
                }
                star = c == '*';
            }
        } else {
            in_string = c == '"';
            out.push(c);
        }
    }
    out
}

/// Whether a version is later than another. Chrome's are up to four numbers with dots between them.
pub fn is_newer(version: &str, than: &str) -> bool {
    let parts = |v: &str| {
        let mut parts: Vec<u64> = v.split('.').map(|n| n.parse().unwrap_or(0)).collect();
        parts.resize(parts.len().max(4), 0);
        parts
    };
    parts(version).cmp(&parts(than)) == Ordering::Greater
}

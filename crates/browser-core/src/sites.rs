//! The sites on the page of a new tab: what each is called, and which of them the user keeps in place.

use crate::text::fold;
use std::collections::HashMap;

/// One that the user has put there or changed. It stays, however often it is visited.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Kept {
    /// Counted from 0. The sites that are visited the most fill the places between.
    pub place: u32,
    pub url: String,
    /// The user's own name for it. Empty for the site's.
    pub title: String,
}

const LONGEST: usize = 40;

/// A name that a page gives its site, in one line. Nothing if it is no name.
pub fn clean(name: &str) -> Option<String> {
    let name = name.split_whitespace().collect::<Vec<_>>().join(" ");
    let fits = name.chars().count() <= LONGEST && name.chars().any(char::is_alphabetic) && !name.contains("://");
    fits.then_some(name)
}

/// What a site is called that has not said it itself. The titles of its pages, one for each path, often end in its name.
/// Otherwise the name is made from the host, which comes without `www.`.
pub fn guess(host: &str, titles: &[&str]) -> String {
    let made = Host::new(host);
    let titles: Vec<Vec<&str>> = titles.iter().map(|t| parts(t)).filter(|p| !p.is_empty()).collect();
    let shared = || {
        let mut ends: HashMap<&str, usize> = HashMap::new();
        for end in titles.iter().filter_map(|t| t.last()) {
            *ends.entry(end).or_default() += 1;
        }
        let (end, count) = ends.into_iter().max_by(|a, b| a.1.cmp(&b.1).then(b.0.cmp(a.0)))?;
        // Not the address of whoever is signed in.
        (count > 1 && count * 2 >= titles.len() && !end.contains('@')).then(|| clean(end))?
    };
    // The host as the site itself writes it, such as GitHub.
    let written = || {
        let label = plain(&made.as_ref()?.label);
        titles.iter().flatten().find(|part| plain(part) == label).and_then(|part| clean(part))
    };
    let is_part = made.as_ref().is_some_and(|h| h.part.is_some());
    let said = if is_part { shared().or_else(written) } else { written().or_else(shared) };
    said.unwrap_or_else(|| made.map_or_else(|| host.to_owned(), |h| h.name()))
}

/// `mail.proton.me` is the part `mail` of `proton`.
struct Host {
    label: String,
    part: Option<String>,
}

impl Host {
    /// Nothing for numbers, for names without a dot, and for those with a port, which are clearer as they are.
    fn new(host: &str) -> Option<Self> {
        if host.contains(':') || host.bytes().all(|b| b.is_ascii_digit() || b == b'.') {
            return None;
        }
        let count = psl::domain_str(host)?.split('.').count();
        let mut labels = host.rsplit('.').skip(count.checked_sub(1)?).map(str::to_owned);
        let label = labels.next().filter(|l| count > 1 && !l.starts_with("xn--"))?;
        // A language, or one that says nothing.
        let part =
            labels.next().filter(|p| p.chars().count() > 2 && !["app", "web", "www", "mobile"].contains(&p.as_str()));
        Some(Self { label, part })
    }

    fn name(&self) -> String {
        [Some(&self.label), self.part.as_ref()].into_iter().flatten().map(|l| capital(l)).collect::<Vec<_>>().join(" ")
    }
}

/// `noel-leeming` is Noel Leeming, and `rnz` is RNZ, because nobody could say it as a word.
fn capital(label: &str) -> String {
    let word = |word: &str| {
        if word.len() <= 4 && !word.contains(['a', 'e', 'i', 'o', 'u', 'y']) {
            return word.to_uppercase();
        }
        let mut letters = word.chars();
        letters.next().map_or_else(String::new, |first| first.to_uppercase().chain(letters).collect())
    };
    label.split('-').filter(|w| !w.is_empty()).map(word).collect::<Vec<_>>().join(" ")
}

fn plain(text: &str) -> String {
    fold(text).chars().filter(|c| c.is_alphanumeric()).collect()
}

/// `(3) Red kite - YouTube` is about a red kite, on YouTube.
fn parts(title: &str) -> Vec<&str> {
    let mut title = title.trim();
    if let Some((count, rest)) = title.strip_prefix('(').and_then(|t| t.split_once(')'))
        && count.chars().all(|c| c.is_ascii_digit() || c == '+')
    {
        title = rest.trim();
    }
    let mut parts = vec![title];
    for between in [" - ", " – ", " — ", " | ", " · ", " • ", ": "] {
        parts = parts.into_iter().flat_map(|p| p.split(between)).collect();
    }
    parts.into_iter().map(str::trim).filter(|p| !p.is_empty()).collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_host_makes_a_name() {
        for (host, name) in [
            ("tiktok.com", "Tiktok"),
            ("mail.proton.me", "Proton Mail"),
            ("en.wikipedia.org", "Wikipedia"),
            ("rnz.co.nz", "RNZ"),
            ("noel-leeming.co.nz", "Noel Leeming"),
            ("kokako.lan", "Kokako"),
            ("x.com", "X"),
            ("xn--mori-qsa.nz", "xn--mori-qsa.nz"),
            ("nas", "nas"),
            ("localhost:5173", "localhost:5173"),
            ("192.168.1.1", "192.168.1.1"),
            ("[::1]", "[::1]"),
            ("co.nz", "co.nz"),
            ("", ""),
        ] {
            assert_eq!(guess(host, &[]), name, "{host}");
        }
    }

    #[test]
    fn titles_know_better() {
        assert_eq!(guess("tiktok.com", &["TikTok - Make Your Day"]), "TikTok");
        assert_eq!(guess("github.com", &["a/b: Kites", "Pull requests · c/d · GitHub", "a/b: Hawks"]), "GitHub");
        assert_eq!(guess("youtube.com", &["(15) YouTube", "(2) Kea - YouTube"]), "YouTube");
        assert_eq!(guess("photos.example.org", &["Photos - Immich", "Albums - Immich", "Login"]), "Immich");
        assert_eq!(guess("news.ycombinator.com", &["Hacker News", "Kites | Hacker News"]), "Hacker News");
        assert_eq!(guess("mail.google.com", &["Inbox (3) - me@a.nz - Gmail", "Sent - me@a.nz - Gmail"]), "Gmail");
        assert_eq!(guess("a.nz", &["One - me@a.nz", "Two - me@a.nz"]), "A", "never who is signed in");
        assert_eq!(guess("mail.proton.me", &["A single page"]), "Proton Mail", "one page says little");
    }

    #[test]
    fn a_name_is_short_and_has_letters() {
        assert_eq!(clean(" Hacker\n  News ").as_deref(), Some("Hacker News"));
        for bad in ["", " ", "404", "https://a.nz", &"long ".repeat(9)] {
            assert_eq!(clean(bad), None);
        }
    }
}

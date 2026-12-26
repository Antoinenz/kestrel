//! What the user has chosen for single sites: permissions, zoom and sound. The app gives the choices their names.

use crate::{Core, now};
use browser_core::store::SiteChoice;
use std::{
    collections::BTreeMap,
    sync::{Mutex, MutexGuard, PoisonError},
};

/// By site and name.
type Map = BTreeMap<(String, String), String>;
pub(crate) type Choices = Mutex<Map>;

pub(crate) fn from(stored: Vec<SiteChoice>) -> Choices {
    Mutex::new(stored.into_iter().map(|c| ((c.site, c.name), c.value)).collect())
}

#[uniffi::export]
impl Core {
    /// Nothing if the site is like all others in this.
    pub fn site_choice(&self, site: &str, name: &str) -> Option<String> {
        self.choices().get(&(site.to_owned(), name.to_owned())).cloned()
    }

    /// Stays until it is taken back, with no value. In private windows, until the last one is closed.
    pub fn choose_for_site(&self, site: &str, name: &str, value: Option<String>) {
        let key = (site.to_owned(), name.to_owned());
        match &value {
            Some(value) => self.choices().insert(key.clone(), value.clone()),
            None => self.choices().remove(&key),
        };
        let now = now();
        self.write(move |store, profile| store.choose(profile, &key.0, &key.1, value.as_deref(), now));
    }

    /// Every site for which this was chosen.
    pub fn sites_with(&self, name: &str, value: &str) -> Vec<String> {
        self.choices()
            .iter()
            .filter(|((_, n), v)| n == name && *v == value)
            .map(|((site, _), _)| site.clone())
            .collect()
    }

    /// Those that were made at this time or later. Seconds since 1970.
    pub fn forget_site_choices_since(&self, start: i64) {
        let Some((disk, profile)) = &self.kept else { return self.choices().clear() };
        let profile = *profile;
        // Only the file knows when each was made.
        let left =
            disk.ask(move |store| store.forget_choices(profile, start).and_then(|()| store.site_choices(profile)));
        if let Some(Ok(left)) = left {
            *self.choices() = left.into_iter().map(|c| ((c.site, c.name), c.value)).collect();
        }
    }
}

impl Core {
    fn choices(&self) -> MutexGuard<'_, Map> {
        self.choices.lock().unwrap_or_else(PoisonError::into_inner)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_choice_is_for_one_site_and_can_be_taken_back() {
        let core = Core::new();
        core.choose_for_site("a.nz", "sound", Some("block".into()));
        core.choose_for_site("b.nz", "sound", Some("block".into()));
        core.choose_for_site("b.nz", "zoom", Some("2".into()));
        assert_eq!(core.sites_with("sound", "block"), ["a.nz", "b.nz"]);
        assert_eq!((core.site_choice("b.nz", "zoom").as_deref(), core.site_choice("a.nz", "zoom")), (Some("2"), None));
        core.choose_for_site("a.nz", "sound", None);
        assert_eq!(core.sites_with("sound", "block"), ["b.nz"]);
        core.forget_site_choices_since(0);
        assert!(core.site_choice("b.nz", "zoom").is_none());
    }
}

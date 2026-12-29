# 05 - Extensions and content blocking

## Requirements (from the user)

Only two extensions are depended on:

1. **Proton Pass** - password *and passkey* manager.
2. **uBlock Origin Lite** - ad/tracker blocking.

Everything else is optional. This keeps the extension surface small and testable.

## Mechanism: `WKWebExtension`

`WKWebExtension`, `WKWebExtensionContext`, `WKWebExtensionController` and its delegate are public API from **macOS 15.4** (confirmed in Apple docs). They are the Safari Web Extension runtime exposed to third-party apps. WebKit `main` implements declarativeNetRequest, scripting (including `world: "MAIN"`), storage, alarms, webNavigation, action popups, nativeMessaging and non-persistent backgrounds. `webRequest` is observation-only (`"blocking"` is dropped). Limits: 100 static rulesets, 50 enabled, 30,000 dynamic + session rules. (All from WebKit `main`, not shipping macOS; see [11](11-research-findings.md).)

**DuckDuckGo's macOS app already ships an extension host** (~75 Swift files, Apache-2.0, `SharedPackages/WebExtensions`), gated by a remote allow-list that does not include Proton Pass or uBOL. Kestrel vendors/ports that code rather than writing a host from zero (see [12](12-implementation-plan.md)).

Integration work for the host app:
- Create a `WKWebExtensionController`, set it on the web view configuration; load extensions from a directory or ZIP.
- Implement `WKWebExtensionTab` / `WKWebExtensionWindow` for our tab/window model.
- Delegate methods: open tabs/windows, action popup (`NSPopover`), badge updates, three permission prompts, native messaging.
- Surface extension toolbar buttons and popups in our UI.

## Proton Pass

Proton Pass is GPL-3.0 with a first-class MV3 Safari build (v1.44.0 reviewed). Its Safari manifest requests only permissions WebKit supports. **It handles passkeys itself**: a MAIN-world `webauthn.js` at document start wraps `navigator.credentials.create/get` and bridges to the extension. **No Apple passkey entitlement is needed for Proton Pass.**

Native messages in the Safari build: Kestrel must answer `readFromClipboard` and `writeToClipboard` (`NSPasteboard`) and `fetchRelatedOrigins` (`URLSession`, reply `{body,status,finalUrl}`); it can reply empty to `credentials`, `refreshCredentials` and `environment`.

Spike 1 showed that it runs in our own app from the installed `.appex` and that its login page can reach it, if `uniqueIdentifier` is set to `me.proton.pass.catalyst.safari-extension (2SB5Z68H26)` ([results](spike-results.md)). Signing in, filling and passkeys worked in the owner's hands-on test. Still **unknown until tested**: passkeys on cross-origin sites (extension fetches are tagged `Sec-Fetch-Site: cross-site`). Build the Safari target from source (`BUILD_TARGET=safari pnpm run build:extension`); the Chrome zip is the wrong build.

Fallbacks if it does not work: web vault in a pinned tab (poor); Apple Passwords / system AutoFill (system passkeys need the restricted public-key-credential entitlement; system AutoFill in macOS WKWebView is unreliable); native integration later.

## Content blocking: uBlock Origin Lite first

**uBlock Origin Lite is the primary blocker.** It is GPL-3.0, entirely declarative (DNR), and has had an official Safari build since August 2025. Its Safari manifest asks only for supported permissions. Kestrel's permission delegate must grant host access for "Complete" mode. Its Safari manifest may require a macOS floor above 15.4 (to be tested). Do not run Kestrel's own rule lists alongside it unless double-blocking is acceptable.

**Fallback only if uBOL fails Spike 1: `WKContentRuleList`.** WebKit `main` caps a list at 150,000 rules (historically 50,000; shipping limit unconfirmed), so use multiple lists. No scriptlets, procedural cosmetics or response filtering. The main converter, AdGuard SafariConverterLib, is GPL-3.0, which is fine now that Kestrel is GPL-3.0 too. Alternatives: Brave adblock-rust (MPL-2.0), TrackerRadarKit code (Apache-2.0; its data is CC BY-NC-SA).

## Extension architecture notes

Built since 2026-12-26, in `apps/mac/App/Extensions.swift`. It was small enough to write from scratch, so nothing was ported from DuckDuckGo.

- Extensions are **per profile**: each has its own controller and storage. Private windows use only those the user allows there, one by one (Settings > Extensions). They are the same ones, with the same storage: the private web views get the controller of the profile they were opened from, and `hasAccessToPrivateData` says which of them may see them.
- Extensions made for Safari are found in the installed apps. Others can be added from a folder or ZIP. Nothing runs before the user has seen what it may do and turned it on. Later requests for more are asked too.
- The first page waits for extensions, but never longer than a second. Rules that are still being prepared start to work later: about 8 seconds after uBlock Origin Lite is turned on for the first time.
- Toolbar buttons are changed in place, because a popup closes when its button is replaced.
- One that hangs can be restarted: right-click its button, or Settings > Extensions. It is unloaded, read again and loaded under the same name and address, so what it has saved stays (`--check-kept` tests that on disk). Pages that are open get it back when they are reloaded.

Still open: uBOL prepares its rules again on every start ([Spike 5](spike-results.md)), and native messages are answered for Proton Pass only.

## Chrome extensions

Built on 2026-12-29. **Many run, not all**, and the app says so before adding one. The format is the same as Safari's, and `chrome.*` exists in WebKit. Ones that were unpacked by hand already worked well.

### Adding from the Chrome Web Store

The store's own "Add to Chrome" button works (`apps/mac/App/ChromeStore.swift`):

- On `chromewebstore.google.com` only, the browser calls itself Chrome (the request and `navigator`), and the page gets the parts of `chrome.webstorePrivate` and `chrome.management` that the button uses. No other site sees any of this. The page's strip that says to switch to Chrome is hidden.
- Pressing the button opens a sheet (`StoreQuestion.swift`): name, version, what it may do, what it uses that is missing here, and that Chrome extensions aren't officially supported. **Add Anyway**, **Save as ZIP** (to the downloads folder, without adding it) or Cancel.
- The package is a signed ZIP (`.crx`). `crates/crx` checks that it is signed by the extension that was asked for, and unpacks it without letting anything out of its folder. Its files live in `Extensions/<profile>.store/<id>/<version>`.
- Newer versions are looked for 90 seconds after the app starts and every 6 hours. One that asks for no more is taken in. One that asks for more waits until the user allows it, in Settings > Extensions.
- Removing it, in the store or in Settings, deletes its files and data. Private windows can't add one.

`--check-store` runs all of this against a store and packages of its own. It was also tried once against the real store on 2026-12-29: Dark Reader was added with its button and darkened pages.

Google's [terms for the store](https://ssl.gstatic.com/chrome/webstore/intl/en/gallery_tos.html) say its contents are for use with Chrome and are to be reached through Google's own interface. Google can make this stop working whenever it likes. Adding from a folder or ZIP does not depend on it.

### What can't work

Measured on macOS 27 with an extension that asks for everything:

| | |
| --- | --- |
| WebKit has | action, alarms, commands, contextMenus, cookies, declarativeNetRequest, i18n, permissions, runtime, scripting, storage, tabs, webNavigation, webRequest (only looking, not blocking), windows |
| Missing, could be added by us | bookmarks, browsingData, downloads, history, identity, idle, management, notifications, offscreen, omnibox, search, sessions, sidePanel, system, tabGroups, topSites, tts, userScripts |
| Missing, and hard or impossible | debugger, blocking webRequest (so no full uBlock Origin), proxy, tabCapture, pageCapture, privacy, gcm, declarativeContent, fontSettings, power |

To fill the gaps, a small script in front of the extension's own could add the missing parts of `chrome.*` and pass them on to the app. Start with what popular extensions need most: offscreen, notifications, sidePanel, downloads.

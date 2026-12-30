# Proposed settings and features

Ideas waiting for a decision, from December 2026. Choose by number (for example "all stars, plus F31, not S12"). Rows marked *built* were made in the meantime.

## How to read

- ★ = recommended.
- **Has it:** Sa Safari, Ch Chrome, He Helium, Fx Firefox, Arc, Vi Vivaldi, Br Brave, Or Orion, Zen. "new" = I know of no browser that has it built in. Sources for what I looked up are at the end; other entries are from general knowledge and were not checked one by one.
- **Effort:** S about a day or less, M a few days, L weeks. My estimates, not measured.
- **API:** `yes` public API. `private` only through private WebKit calls (Kestrel already uses a few; they can break with a macOS update). `no` not possible. `yes 27` needs macOS 27 (Kestrel supports 15.4 and up, so hide it on older ones).
- **(plan)** = already in docs 04, 06 or 13 but not built. Listed so you can move it up or down.
- Left out: what already exists, and what was asked for separately (compact bar, hidden bars, square corners, screenshot tool, site panel, tab hover picture, restore last session, extensions in private windows, start page changes).

## If you want a short first batch

- **Settings:** S3, S12, S16, S19, S23, S24, S33, S38, S43, S47, S50, S62, S77.
- **Features:** F1 (command palette), F6 (Peek), F35 (retry a dead localhost), F53 (command line), F55 (MCP server), F59 (user scripts), F76 (reader), F77 (translation).

---

# Part 1: Settings

New tabs for the settings window: **Tabs, Websites, Downloads, Keyboard, Advanced**.

## General

| # | ★ | Setting | Has it | Effort | API |
|---|---|---|---|---|---|
| S1 | | When it opens: last session, a new tab, or pages you choose | Sa Ch Fx Vi | S | yes |
| S2 | | New tabs show: the new tab page, an empty page, or your own address | Sa Vi | S | yes |
| S3 | ★ | Links from other apps open in: the window in front, a new window, or a chosen profile (plan, doc 04) | Sa Arc Vi | S | yes |
| S4 | ★ | Closing the last tab: close the window, or leave an empty tab | Fx Vi | S | yes |
| S5 | | Ask before closing a window with more than N tabs | Fx Vi | S | yes |
| S6 | ★ | While typing in pages: spelling, grammar, autocorrect, smart quotes and dashes, each on or off | Sa Ch Fx | S | yes |
| S7 | | Writing Tools and inline predictions in pages, on or off | Sa | S | yes |
| S8 | | Update channel: stable or beta | Ch He Vi | S | yes |

## Appearance

| # | ★ | Setting | Has it | Effort | API |
|---|---|---|---|---|---|
| S9 | | Spacing: normal or spacious (plan, doc 13) | He | S | yes |
| S10 | | Tint the toolbar with the page's colour | Sa Arc Or | S | yes |
| S11 | | A colour for each profile's window, so they can't be mixed up | Arc Zen Vi | M | yes |
| S12 | ★ | Zoom: a default for all sites | Ch Fx Sa | S | yes |
| S13 | | *Built:* zoom is remembered for each site | | | |
| S14 | | Zoom text only | Sa Fx | S | private |
| S15 | | Default fonts and sizes for pages | Ch Fx | M | private |
| S16 | ★ | Smallest text size on any page | Sa Fx | S | yes |
| S17 | | Pages that support it: follow the browser, always light, or always dark | Vi | S | yes |
| S18 | | New tab page: which parts to show and how many of each | Sa Vi | S | yes |
| S19 | ★ | *Built:* bookmarks bar, shown or hidden. Still open: only on new tabs | all | S | yes |
| S20 | | Choose and reorder toolbar buttons (downloads, share, reader, and so on) | He Vi Or | M | yes |
| S21 | | Loading line: on or off (plan, doc 13) | He | S | yes |
| S22 | | Scrollbar beside the page: slim or as macOS draws it | new | S | yes |

## Tabs

| # | ★ | Setting | Has it | Effort | API |
|---|---|---|---|---|---|
| S23 | ★ | New tabs open at the end, or next to the current one (plan) | He Fx Vi | S | yes |
| S24 | ★ | Ctrl+Tab goes by position, or by most recently used (plan) | He Fx Vi Arc | S | yes |
| S25 | ★ | After closing a tab, go to: the one that opened it, right, left, or last used | Vi Fx | S | yes |
| S26 | | A new tab from a link: stays in the background, or comes to the front | Sa Vi Fx | S | yes |
| S27 | | Sites that ask for a new window: a tab (as now), or a small window when the site asks for one | Sa Fx | S | yes |
| S28 | ★ | Sleeping: never, only when memory is short (as now), or after N minutes (plan) | Ch Or He | M | yes |
| S29 | ★ | Sites never put to sleep, and never slowed in the background (music, chat) | Ch Or Zen | S | yes |
| S30 | ★ | Close unused tabs after a day, week or month, with a list to get them back | Sa Arc | M | yes |
| S31 | | Pinned tabs: links to other sites open outside the pin (plan) | He Zen | M | yes |
| S32 | | Vertical tabs on the right (plan) | He Vi Fx Br | S | yes |
| S33 | ★ | Keep a smallest tab width and scroll, instead of shrinking tabs to nothing | Fx He Or | M | yes |
| S34 | | Scroll over the tab strip to switch tabs | Vi Zen | S | yes |
| S35 | | Close button on every tab, only the current one, or on hover | Vi Or | S | yes |
| S94 | ★ | ⌘W on a pinned tab: close it, or leave it and go to another tab | Sa | S | yes |

## Search and address field

| # | ★ | Setting | Has it | Effort | API |
|---|---|---|---|---|---|
| S36 | | A different search engine for private windows | Sa Fx | S | yes |
| S37 | | Turn `!bangs` off, or choose the sign that starts one | new | S | yes |
| S38 | ★ | Your own keywords: `gh kestrel` searches GitHub, `loc 3000` opens localhost:3000 | Ch Fx Vi | M | yes |
| S39 | | Keep `http://` in the short address, so plain and encrypted are told apart (dev servers) | Fx | S | yes |
| S40 | | Suggestions: history, bookmarks, open tabs, completion, each on its own | He Ch Fx | S | yes |
| S41 | ★ | Sums and unit conversions answered in the field | Sa Ch Fx | M | yes |
| S42 | | Copy addresses readable (`é`) or encoded (`%C3%A9`) | Fx | S | yes |

## Privacy and security

| # | ★ | Setting | Has it | Effort | API |
|---|---|---|---|---|---|
| S43 | ★ | Send Global Privacy Control ("do not sell or share my data") | He Br Fx | S | **yes 27** |
| S44 | ★ | HTTPS: as asked, try HTTPS first, warn before plain HTTP, or HTTPS only | Sa Ch Fx Br | S | yes (15.2+) |
| S45 | ★ | Hardened mode (no JavaScript JIT): for chosen sites, private windows or everything | Ch (similar) | S | yes (26.4+) |
| S46 | | Lockdown Mode for chosen sites | Sa | S | yes |
| S47 | ★ | Strip tracking parts from addresses (`utm_`, `fbclid`) when opening and copying | Br Fx Or Sa | M | yes |
| S48 | ★ | Delete cookies and history on quit, per profile, with sites to keep (plan) | He Br Fx Ch | M | yes |
| S49 | | Forget a site when its last tab closes | Br | M | yes |
| S50 | ★ | Keep history for a week, a month, a year, or forever | Sa Fx | S | yes |
| S51 | | Warn about fraudulent sites (on now; make it a choice) | Sa Ch Fx | S | yes |
| S52 | | Block all cookies (all or nothing) | Sa Ch Br | S | yes |
| S53 | | Cross-site tracking prevention off, per profile, when it breaks a work tool | Sa Or | S | private |
| S54 | ★ | Lock private windows, or a profile, with Touch ID | Ch Br (mobile) | M | yes |
| S55 | | Show lookalike international domain names in their raw form | Fx | S | yes |
| S56 | | DNS over HTTPS | Ch Fx Br He | – | **no** (use a macOS DNS profile or a proxy) |

## Websites (one page: a default for each, and the list of sites that differ)

This is the settings-window side of the site panel.

| # | ★ | Setting | Has it | Effort | API |
|---|---|---|---|---|---|
| S57 | ★ | The page itself: all sites with their own settings, reset one or all | Sa Ch Or | M | yes |
| S58 | | *Built:* autoplay for each site, in the site panel | | | |
| S59 | | *Built:* JavaScript off for a site, in the site panel | | | |
| S60 | | *Built:* pop-ups for each site, in the site panel | | | |
| S61 | ★ | User agent: Safari, Chrome, Firefox or your own | Or Sa Vi | S | yes |
| S62 | ★ | Stop sites blocking copy, paste and right-click | Or He Fx | M | yes (injected script) |
| S63 | | Compatibility mode: one switch for blockers, protections and tweaks off for this site | Or | M | partly, needs private |
| S64 | | Downloads from a site: ask, allow, block | Sa Ch | S | yes |
| S65 | ★ | Links that open other apps: ask, always, never (today it asks every time) | Ch Or | S | yes |
| S66 | | Web fonts off, or images off | Or Ch Br | S | yes |
| S67 | | Send no referrer | Fx Br | S | yes 27 |

## Extensions

| # | ★ | Setting | Has it | Effort | API |
|---|---|---|---|---|---|
| S68 | ★ | Site access per extension: when clicked, chosen sites, all sites | Sa Ch Or | M | yes |
| S69 | ★ | Change extension keyboard shortcuts | Ch Fx | M | yes |
| S70 | | Drag extension buttons into your order | Ch He | S | yes |

## Downloads

| # | ★ | Setting | Has it | Effort | API |
|---|---|---|---|---|---|
| S71 | ★ | Ask where to save each file | Sa Ch Fx | S | yes |
| S72 | | Open "safe" files when done (off by default) | Sa | S | yes |
| S73 | | Clear the list: by hand, after a day, on quit | Sa | S | yes |
| S74 | | A folder per profile, or by kind of file | new | S | yes |
| S75 | | Notify when a download finishes | Ch Fx | S | yes |
| S76 | | Keep the Mac awake while downloading | new | S | yes |

## Keyboard and pointer

| # | ★ | Setting | Has it | Effort | API |
|---|---|---|---|---|---|
| S77 | ★ | Change any shortcut, including Ctrl+T for new tab (plan) | He Vi Arc Zen | M | yes |
| S78 | | Tab key also moves through links | Sa Or | S | yes |
| S79 | ★ | Which shortcuts a site may take over, and which always belong to the browser | Vi (partly) | M | yes |
| S80 | | Backspace goes back | Fx | S | private |
| S81 | | Swipe to go back and forward: on or off | Vi | S | yes |
| S82 | | Force click previews a link: on or off | Sa | S | yes |
| S83 | | Middle-click autoscroll | Fx He | M | yes (injected script) |
| S84 | | Caret browsing (move through page text with arrows) | Ch Fx | S | private |

## Advanced and developer

| # | ★ | Setting | Has it | Effort | API |
|---|---|---|---|---|---|
| S85 | ★ | Show developer tools: a Develop menu and the developer switches | Sa | S | yes |
| S86 | ★ | WebKit feature flags, searchable, with "reset all" (601 on this Mac) | Sa Ch | M | private |
| S87 | ★ | Proxy per profile (SOCKS5 or HTTP), with domains to include or leave out | Fx Vi (other ways) | M | yes |
| S88 | | 120 Hz page animation on ProMotion screens (WebKit holds it near 60) | Sa (flag) | S | private |
| S89 | | Let Safari's Develop menu inspect Kestrel's pages: on or off (on now) | Sa | S | yes |
| S90 | | Turn off CORS checks for chosen local origins, with a red mark in the toolbar | new (extensions do it) | M | private |
| S91 | | Let local `file://` pages read local files | Sa | S | private |
| S92 | ★ | Export and import all settings as a readable file | Vi (sync) | M | yes |
| S93 | | An `about:config`-style list of every setting, searchable, showing what you changed | Fx | M | yes |

---

# Part 2: Features

## Navigation and tabs

| # | ★ | Feature | Has it | Effort | API |
|---|---|---|---|---|---|
| F1 | ★ | Command palette (⌘K): every command, tab, bookmark, history entry and setting in one list | Arc Vi Zen | M | yes |
| F2 | ★ | Ctrl+Tab switcher with page pictures (you already keep them) | Arc Vi Or | M | yes |
| F3 | ★ | Rename a tab | Or Vi Zen Arc | S | yes |
| F4 | | Name a window; reopen it later by name | Or | M | yes |
| F5 | ★ | Saved sessions: keep these tabs as "work", open them again | Vi | M | yes |
| F6 | ★ | Peek: open a link in a panel over the page; Esc drops it, one key keeps it as a tab | Arc Zen Or | M | yes |
| F7 | | Small throwaway window for links from other apps | Arc | M | yes |
| F8 | ★ | Link rules: which profile or window a link opens in, by domain or by the app it came from | Arc | M | yes |
| F9 | ★ | Back on a tab opened from a link closes it and returns to the opener | He | S | yes |
| F10 | ★ | Reopen the window you just closed, with one key (next to restore last session) | Sa Ch Fx | S | yes |
| F11 | ★ | Copy all tab links, or as Markdown; paste several links to open them all | Arc (partly) | S | yes |
| F12 | | Snooze a tab until tonight or next week | new | M | yes |
| F13 | | Tree tabs: children nest under the tab that opened them | Or Fx (ext) Zen (folders) | L | yes |
| F14 | | Side panel with a pinned site (chat, docs, music) | Vi Zen Br Or | M | yes |
| F15 | | Float a window on top of other apps | Or | S | yes |
| F16 | | Reload this tab every N seconds | Vi | S | yes |
| F17 | | Tell me when this page (or part of it) changes | Sa Vi (feeds) | M | yes |
| F18 | | Read later list, saved for offline | Sa | M | yes |
| F19 | | Tags and keywords on bookmarks | Fx Vi | M | yes |
| F20 | ★ | Export bookmarks and history (today only import) | all | S | yes |
| F21 | ★ | Open a link or move a tab to another profile (move is in plan) | Ch He Vi | S | yes |
| F22 | | A site as its own app in the Dock, sharing its profile's sign-ins | Sa Ch Br | L | yes, but hard: a separate app can't share the sign-ins |
| F23 | | Tabs open on your other devices; send a tab to one (needs sync) | Sa Ch Fx | M | yes |

## History and memory

| # | ★ | Feature | Has it | Effort | API |
|---|---|---|---|---|---|
| F24 | ★ | Search the text of pages you have read, kept only on this Mac | new | M | yes |
| F25 | | Visual history: page pictures on a timeline | new | M | yes |
| F26 | | Find across all open tabs (sleeping ones from saved text, with F24) | new | M | yes |
| F27 | | "How did I get here?": the chain of links that led to this page | new | M | yes |
| F28 | | Keep a saved copy of a page, and compare it with the live one later | new | M | yes |

## Keyboard

| # | ★ | Feature | Has it | Effort | API |
|---|---|---|---|---|---|
| F29 | ★ | Link hints: press a key, type two letters, click any link | Vi (spatial), Vimium | M | yes |
| F30 | | Optional Vim keys for scrolling, tabs and history | Vimium, qutebrowser | M | yes |
| F31 | | Command chains: several commands on one key | Vi | M | yes |
| F32 | ★ | A system-wide key that opens Kestrel's address field over any app | new | M | yes |
| F33 | | Mouse gestures | Vi Or Fx | M | yes |
| F34 | | A shortcut sheet: hold ⌘ and see what the keys do | new | S | yes |

## Developer tools

| # | ★ | Feature | Has it | Effort | API |
|---|---|---|---|---|---|
| F35 | ★ | A localhost page that is down retries and loads when the server is up | new | S | yes |
| F36 | ★ | New tab lists the dev servers now listening on this Mac | new | M | yes |
| F37 | ★ | Reload when files in a chosen folder change | ext | S | yes |
| F38 | ★ | One command: wipe this site (cookies, storage, service workers, cache) and reload | Ch (devtools) | S | yes |
| F39 | ★ | Open this page on your phone: QR code with localhost swapped for the LAN or Tailscale address | new | S | yes |
| F40 | ★ | Screen sizes: resize the page to phone and tablet sizes with their user agent | Sa Ch | M | yes (no real touch) |
| F41 | | The same page at several sizes side by side | Polypane (new in browsers) | L | yes |
| F42 | ★ | JSON shown formatted and foldable; also Markdown and CSV | Fx (JSON) | M | yes |
| F43 | ★ | Status and headers of the page in the site panel; "copy as cURL" | Ch (devtools) | S | yes, main document only |
| F44 | ★ | Count of JavaScript errors next to the address; click for the inspector | Or | M | yes for script errors; full console is private |
| F45 | ★ | Keys that open the inspector straight at Console, or pick an element | Sa Ch Fx | S | private |
| F46 | ★ | Client certificates (mTLS): choose one when a server asks. Not handled now, so such sites most likely fail (not tested) | Sa Ch Fx | M | yes |
| F47 | ★ | Host overrides per profile: send `api.example.com` to another address, without editing `/etc/hosts` | new | M | yes (small built-in proxy) |
| F48 | | Slow network, per tab or profile | Ch Fx | M | yes (same proxy) |
| F49 | ★ | "Open in Chrome / Safari / Firefox" | Sa | S | yes |
| F50 | | Pick a colour from the screen; preview a page's social card and meta tags | Vi (partly) | S | yes |
| F51 | | Edit the text of a page | Or | S | yes |
| F52 | | React, Vue and similar panels inside Web Inspector | Sa Ch Fx | ? | unknown: nothing public for it, test first |

Already in Web Inspector, so not worth rebuilding: network list with HAR export, local overrides of responses, storage and cookie editing, timelines, grid overlays.

## Automation, scripting, agents

| # | ★ | Feature | Has it | Effort | API |
|---|---|---|---|---|---|
| F53 | ★ | Command line tool: open, list and close tabs, run JS, screenshot, PDF, JSON output | Ch (flags only) | M | yes |
| F54 | ★ | AppleScript support, so Raycast, Alfred and scripts can list and switch tabs | Sa Ch Vi Or | M | yes |
| F55 | ★ | Built-in MCP server for agents: tabs, page text, click, type, screenshot, errors. Off by default, visible while in use | Sa 27 | L | yes mostly; console and network are partial |
| F56 | ★ | A separate agent profile with no sign-ins, as the default for F55 | new | S | yes |
| F57 | | Shortcuts app actions | Sa Or | M | yes |
| F58 | | `kestrel://` links to open a URL in a chosen profile | new | S | yes |
| F59 | ★ | User scripts and user styles, built in, per site. Never synced or run without asking | Arc Or (ext) Vi (UI) | L | yes |
| F60 | ★ | Your own menu items that run a command with the page or link (`yt-dlp %url`) | new | M | yes |
| F61 | ★ | Copy page or selection as Markdown (good for agents and notes) | new (ext) | M | yes |
| F62 | | Run a script when something happens (download done, page bookmarked) | new | M | yes |
| F63 | | A project file (`.kestrel.toml`): profile, tabs, screen sizes, host overrides; `kestrel open .` | new | M | yes |
| F64 | | WebDriver, so test tools can drive Kestrel | Sa Ch Fx | L | private, fragile |

## Privacy and network

| # | ★ | Feature | Has it | Effort | API |
|---|---|---|---|---|---|
| F65 | ★ | Throwaway tab: fresh cookies, gone on close (log in as a second user) | Fx (containers) | S | yes |
| F66 | | Containers: separate sign-ins per tab in one window (plan) | Fx Or He | M | yes |
| F67 | ★ | Redirect rules (old.reddit, AMP to original, YouTube to another front end) | Br Or (ext) | M | yes |
| F68 | | Your own block list: domains and page parts, without an extension | Br Vi | M | yes |
| F69 | ★ | "Hide this element", remembered per site | Sa Br Or | M | yes |
| F70 | | Privacy report: what was blocked and who tried to track | Sa Br Or | M | private; counts from extensions unknown |
| F71 | | A network log for the whole browser, to see what phones home | new | M | private |
| F72 | ★ | Page failed: open it from the Internet Archive | Or Br | S | yes |
| F73 | | One-click proxy or VPN switch in the toolbar (with S87) | ext | S | yes |

## Pages and media

| # | ★ | Feature | Has it | Effort | API |
|---|---|---|---|---|---|
| F74 | ★ | Save page as one long PDF with real text (the screenshot tool gives pictures) | Or (export) | S | yes |
| F75 | ★ | QR code for the current page | Ch He Vi | S | yes |
| F76 | ★ | Reader mode, with your own font, width and colours (Readability.js; Safari's is not available) | Sa Fx Or Vi Br | M | yes |
| F77 | ★ | Translate the page on this Mac, nothing sent anywhere | Sa Ch He Fx | M | yes (Apple Translation; simplest on macOS 26+) |
| F78 | ★ | Video keys: speed, skip, on any site | ext | S | yes |
| F79 | ★ | Picture in picture on one key, and by itself when you leave a playing tab | Arc Or Vi Br Zen | M | private |
| F80 | | Small player in the toolbar for whichever tab makes sound | Arc Vi Ch Zen | M | yes |
| F81 | | Force dark on pages with no dark mode | Vi Br (flag) | M | yes, looks rough on some sites |
| F82 | | Read the page or selection aloud | Sa Ch | S | yes |
| F83 | | PDF viewer of your own: annotate, fill, sign | Fx Sa (Preview) | L | yes |
| F90 | ★ | Mark up a screenshot before saving: arrows, boxes, text, blur | Fx (partly) | M | yes |
| F91 | | Record a tab or an area as a video or GIF | new | M | yes |
| F84 | | Summarise a page with Apple's on-device model | Sa Arc Br | M | yes (26+) |

## Performance and battery

| # | ★ | Feature | Has it | Effort | API |
|---|---|---|---|---|---|
| F85 | ★ | Task page: memory and CPU per tab, sort, sleep or kill (plan) | Ch He Vi Br | M | private |
| F86 | ★ | Say when a hidden tab has been eating CPU for minutes | new | S | private |
| F87 | | Battery mode: sleep sooner, no autoplay, lower frame rate | Or Ch | M | partly private |
| F88 | | Freeze a tab: stop its scripts, keep the page | Ch (auto) | M | private |
| F89 | | Start loading the top suggestion before you press Return (costs some privacy; off by default) | Sa Ch | M | yes |

---

# What WebKit makes impossible or fragile

- **Rewriting or mocking requests inside the app: no.** An app can't take over `http` or `https` (registering a handler throws). Content rules can block, hide and force HTTPS; redirect and header changes need a private switch.
- **Console and network capture: no public API.** Injected scripts see script errors, `fetch` and `XHR`, not images or workers. A private delegate sees requests, not their contents. Web Inspector sees everything.
- **Playwright, Puppeteer, Chrome DevTools protocol: no.** WebDriver only through private classes.
- **Full uBlock Origin and several Chrome extension APIs: no** (doc 05).
- **Web Push, Apple Pay, Widevine: no** (doc 06). DNS over HTTPS per app: no.
- **Private only:** per-site autoplay, picture in picture without a click, default fonts, feature flags, CORS off.
- **Clicks and keys made by page scripts are not "real".** Some sites ignore them. F55 would need to send real events to the view.
- **CPU and memory are per process,** and one site's pages may share one.

# Sources

- WebKit headers in the macOS 27 SDK on this Mac (`WKWebpagePreferences.h`, `WKPreferences.h`, `WKWebView.h`, `WKUIDelegate.h`, `WKWebsiteDataStore.h`, `WKHTTPCookieStore.h`, `WKWebViewConfiguration.h`); `ProxyConfiguration` in Network.framework.
- "private" was checked with a read-only script asking macOS 27.0.1 whether the calls exist. That they exist does not show they behave as hoped; each needs a test.
- [WebKit features in Safari 27.0](https://webkit.org/blog/18325/webkit-features-for-safari-27-0/), [Safari MCP server](https://webkit.org/blog/18136/introducing-the-safari-mcp-server-for-web-developers/), [Web Inspector local overrides](https://webkit.org/web-inspector/local-overrides/)
- Safari: [Tabs](https://support.apple.com/guide/safari/ibrw1045/mac), [General](https://support.apple.com/guide/safari/ibrw1072/mac), [Websites](https://support.apple.com/guide/safari/websites-ibrwe2159f50/mac), [settings overview](https://support.apple.com/guide/safari/ibrwcd8bc28e/mac)
- Helium: [feature patches](https://github.com/imputnet/helium/tree/main/patches/helium)
- Firefox: [firefox.js](https://github.com/mozilla-firefox/firefox/blob/main/browser/app/profile/firefox.js), [StaticPrefList.yaml](https://github.com/mozilla-firefox/firefox/blob/main/modules/libpref/init/StaticPrefList.yaml)
- Chrome: [performance settings](https://support.google.com/chrome/answer/12929150)
- Orion: [website settings](https://help.kagi.com/orion/features/website-settings.html), [features](https://blog.kagi.com/orion-features), [release notes](https://orionbrowser.com/updates/orion-release-notes.html), [focus mode](https://help.kagi.com/orion/features/focus-mode.html)
- Vivaldi: [tab features](https://help.vivaldi.com/desktop/tabs/tab-features/), [command chains](https://help.vivaldi.com/desktop/shortcuts/command-chains/), [periodic reload](https://vivaldi.com/blog/periodic-tab-reload-vivaldi-browser-snapshot-2056-19/)
- Arc: [auto-archive](https://resources.arc.net/hc/en-us/articles/19228855311127), [Boosts](https://resources.arc.net/hc/en-us/articles/26681118599191-How-do-you-disable-Boosts), [Boosts security incident](https://arc.net/blog/CVE-2024-45489-incident-response) (why F59 should never sync scripts on its own)
- Brave: [Forgetful Browsing](https://brave.com/privacy-updates/25-forgetful-browsing/)
- Zen: [config flags](https://docs.zen-browser.app/guides/about-config-flags)

# 13 - Helium as the model

[Helium](https://helium.computer) is the main reference for how Kestrel looks and behaves (owner, 2026-12-25: "copy a LOT", "love almost all of the features", plus "a few of my own"). Most of its features are wanted; the order below is about what comes first, not what is left out. This lists what Helium has and what Kestrel does with it. Read from its site and the patches in [imputnet/helium](https://github.com/imputnet/helium) on 2026-12-25.

**What can be reused.** Helium is GPL-3.0, like Kestrel, so its code, sizes and wording may be borrowed with credit. In practice it is a set of patches to Chromium's C++ interface, so behaviour and measurements carry over and code mostly does not. Its name, logo and the assets in `helium-nonfree-assets` are not ours to use. `helium-services` is AGPL-3.0.

**When:** 1 = daily-driver shell, 2 = extensions and polish, 3 = later ([roadmap](06-scope-and-roadmap.md)).

## Layout and look

| Helium | Kestrel | When |
| --- | --- | --- |
| **Classic**: tab strip above the toolbar | The first layout | 1 |
| **Compact**: tabs inside the toolbar, one row in total | Done 2026-12-27 ("Show Tabs in the Toolbar", [below](#one-row-and-no-bars)) | 1 |
| **Dynamic**: like Classic, but the tab strip is gone while there is one tab | Same | 1, after Classic |
| **Vertical**: tabs at the side, left or right, can be collapsed, can open on hover | Done 2026-12-26, on the side where reading starts. Drag its edge to change the width, or make it so narrow that only the icons are left. Not yet: the other side, and opening on hover | 3 |
| **Frameless mode**: the interface hides and slides in at the edges; toolbar or sidebar can be pinned | Done 2026-12-27 ("Hide Tabs and Toolbar", ⌥⌘T, [below](#one-row-and-no-bars)), and in full screen (⇧⌃⌘F). Not yet: pinning only one of the bars | 3 |
| Small, even spacing: 28 pt address bar, 3 pt base padding, with a "Spacious" option of 32 and 4 | Start from these sizes ([measured](#measured-from-the-pictures)) | 1 |
| Centred address bar, short address (site name only), load progress bar, each optional | Same. The progress bar is done 2026-12-26, as a thin line along the top of the page; not optional yet | 2 |
| **Bookmarks bar** | Done 2026-12-31 (`BookmarksBar.swift`): below the toolbar, the bookmarks and folders that are in no folder, the rest in a menu at the end. ⇧⌘B shows or hides it, and ⌥⌘B opens all bookmarks. Not yet: dragging onto it or to reorder | 2 |
| Choose which buttons the toolbar shows | Done: star, extensions, profile, and each extension by itself | 2 |
| Empty new tab page | Differs, done 2026-12-26: frequently visited sites, bookmarks and closed tabs, native ([02](02-instant-new-tab.md#the-new-tab-page)). Settings > Appearance makes it empty again | 1 |
| Colour themes | Follow the system first | 3 |

## Tabs

| Helium | Kestrel | When |
| --- | --- | --- |
| Drag a tab out into its own window, and between windows | Done 2026-12-27 ([below](#tabs-between-windows)) | 1 |
| Ctrl+Tab in most-recently-used order, optional | Same | 1 |
| Open new tabs next to the current one, optional | Same | 1 |
| Hibernate a tab, or all others, from its menu | "Sleep Tab" and "Sleep Other Tabs", with our snapshots on return ([03](03-tab-sleep-and-snapshots.md)) | 1 |
| Restored tabs load only when opened | Same; they start as sleeping tabs | 1 |
| Copy URL from the tab menu and with a shortcut; close tabs to the left; mute | Done 2026-12-26. Muting a site is kept, as is all that is chosen for a site. A speaker in the tab shows sound, and a click mutes it (WebKit's private `_setPageMuted:`; without it there is none of this) | 1 |
| Move a tab to a new window | Done 2026-12-26, with its web view, so nothing is loaded again and sound goes on | 1 |
| Pinned tabs that are the same in every window, survive closing, and remember their home address; links to other sites open outside the pin | Same | 2 |
| Tabs slide when they open, close and move | Done 2026-12-26, without ever holding up a key press ([02](02-instant-new-tab.md)). A ring turns in a tab while its page loads | 1 |
| Pointing at a tab shows its name and address, and its memory | Done 2026-12-26 (`TabCard.swift`): how the page looks above its name, its site without the rest of the address, whether it sleeps, loads or plays sound, and its memory. The picture is as it was left, or painted for the card if the tab is loaded and nobody has seen it (a sleeping one is never woken for that). The processor is only mentioned when the page kept at least 15% of a core busy in two measurements in a row, 5 seconds each (`Meter.swift`). The first one takes 0.45 s, the next ones none. Pages of one site often share a process, and then the numbers are for all of them, which the card says | 1 |
| Site settings at the start of the address field | Done 2026-12-27 (`SitePanel.swift`, `SiteChoices.swift`): the connection and its certificate, permissions, zoom, sound, what the page uses and which hosts it was loaded from. Choices are kept per profile and site (host and port) in the core; private windows keep none. Only what WebKit leaves to an app is offered: no notifications, and location from macOS 27 | 1 |
| Tab groups | Already an idea. Safari's become bookmark folders until then | 3 |
| Split view: two pages side by side, shown as two half-width tabs | Wanted, low priority. Tear-off covers it until then | after 3 |

## Right clicks

Done 2026-12-26, after the owner's pictures of Helium. Menus are made when they open. `--check-buttons`, `--check-tabs` and `--check-sound` look at them.

| Where | What |
| --- | --- |
| Back, forward | The 15 nearest pages and the full history. Also for holding the button 0.35 s. A click never waits for that |
| Reload | Reload, without the cache, or after deleting this site's copies (`OpenProfile.deleteCopies`; never cookies or storage) |
| A tab | As in Helium, without split view and groups. At the side, "left" and "right" become "above" and "below" |
| An empty place in the strip | New tab, reopen, bookmark all, tabs at the side, settings. No window names and no task manager |
| The address field | Cut, copy, paste, Paste and Go or Paste and Search, delete, select all, and Always Show Full Addresses. Our own menu, because macOS puts Siri, a search in Safari and spelling into its own. The clipboard is read when the menu opens, and not even then if macOS would ask the user |
| The puzzle piece | A line for each extension that runs, with a pin and a gear in it (`ExtensionRow`). The menu stays open while pinning |
| An extension's button | What the extension adds, options, remove from the toolbar, restart, turn off |
| The profile button | The profiles with their pictures and what is open in each ([04](04-profiles.md)) |
| The page | Back, reload, bookmark, save, print, source, inspect, and what extensions add (WebKit does that). Everything else is in a submenu |

macOS 27 leaves pictures out of menus unless an app asks for them. `NSMenuItem.show` asks, for pictures that tell things apart: icons of sites, extensions and profiles. Plain symbols are left to macOS.

The source of a page opens in a tab of its own under a `view-source:` address (`PageSource.swift`). The text is what WebKit still has, kept in memory with the tab, so the site is not asked again and such tabs do not come back after quitting.

## Downloads

Done 2026-12-27 (`Downloads.swift`, `DownloadsPanel.swift`, `--check-downloads`). The button is there while there is something on the list. A ring around its arrow fills as files arrive (part of it goes round while the size is unknown), an arrow drops into it when a download starts, and the arrow takes the accent colour when one has arrived that the list has not been opened for. The list hangs on the button, or on the menu's if there is no room, and is also under Downloads in the menu.

- Each line has the file's icon and name, how far it is, how fast and how long it will take, or its size and the site it came from. A click opens it, it can be dragged out, and a right click has open, show in Finder, copy download link, open the page it came from, move to trash and remove.
- A right click on a picture has Save Image, and Save Image As to choose the name, folder and format. WebKit starts these downloads itself, because only the frame that shows a picture may be able to read it.
- A download that gets no answer is given up: after 10 seconds if the page holds the file, after 5 minutes if a server does.
- What is cancelled or breaks off is deleted, because a part of a file looks like all of it. It can be tried again while the tab it came from is open.
- The list is what arrived since the app was opened. It is not kept.
- Progress is looked at twice a second, and only while something is running.

## Screenshots

Not from Helium; asked for by the owner. Done 2026-12-27 (`Screenshot*.swift`, `--check-screenshot`). One command, under Save and Share, in the File menu and on ⇧⌘S. What is taken is chosen on the page: the visible part, the full page, an element, or an area. While an area is chosen, videos and animations stand still and the page scrolls under the box, so it can be larger than the window. PNG files go to the downloads folder.

- **Sharpness.** `takeSnapshot` draws the page again at any size: 4 pixels per point up to 64 megapixels, 3 up to 100, then 2. Beyond 300 megapixels the end of the page is left out, and the notice says so.
- **Long pages.** WebKit only draws what is in view, so the page is scrolled and put together. Making the view as tall as the page was tried: `100vh` became the height of the whole page, and a page of 61,000 points took 2.4 GB. Sticky parts go to their natural place meanwhile, and fixed ones are shown once. All of that is put back.
- **Memory.** The pixels are in a deleted file that is mapped into memory. A page of 28,000 points took 14 s, and the app never more than 37 MB.
- **What differs from the screen.** Perspective (3D) is drawn flat. An element inside a frame of another site can't be chosen by itself, only the frame. When a web app scrolls a part of itself, the full page is that part.

## Address bar and search

| Helium | Kestrel | When |
| --- | --- | --- |
| 13,000+ `!bangs` resolved on the device, so `!w kestrel` goes straight to Wikipedia | Same, in the Rust core (`bangs.rs`), tried in the spike's address bar: 13,629 triggers from [Kagi's open list](https://github.com/kagisearch/bangs) (MIT), refreshed by hand with `scripts/refresh-bangs.sh`. A bang we do not know goes to DuckDuckGo, which knows its own | 1 |
| Few, clean suggestions; history, bookmarks and search suggestions can each be turned off | Done, with history and bookmarks as one choice. Sites that are visited often complete themselves in the field, and tabs that are open are offered too, as in Safari | 1 |
| The list is one piece with the address bar | Done 2026-12-26: it begins behind the field, in the same colour | 1 |
| The address is short, and only the site is bright. The first click selects it as it is, a click into it shows all of it | Done 2026-12-26 (`address.rs`, `AddressField`). Copying the short one copies the whole address. Settings > Appearance shows whole addresses always | 1 |
| A choice of search engines | Done 2026-12-26 (`search.rs`): DuckDuckGo, Google, Bing, Brave, Ecosia, Kagi, Qwant, Startpage, or an address with `%s` | 1 |
| Search suggestions off in private windows | Same | 1 |

## Privacy

| Helium | Kestrel | When |
| --- | --- | --- |
| No requests at first launch, no telemetry, nothing without consent | Same, as a rule for every feature | 1 |
| uBlock Origin built in with its own filters | uBlock Origin Lite. The full version cannot run on WebKit ([05](05-extensions-and-blocking.md)). Whether it can be included or is offered at first launch is a licensing and packaging question | 2 |
| Third-party cookies blocked | WebKit already does this; check what `WKWebView` does by default | 1 |
| Global Privacy Control | Test whether it can be sent from `WKWebView` | 2 |
| Noise against fingerprinting | WebKit has its own protections. Adding noise from page scripts is weak and detectable, so not planned | not planned |
| Clear data on exit | Same, per profile | 2 |
| Containers: separate logins per tab | Profiles come first. A tab with its own data store is possible later | 3 |

## The rest

| Helium | Kestrel | When |
| --- | --- | --- |
| Custom keyboard shortcuts | Same. The new tab shortcut is a setting from the start | 2 |
| All Chrome extensions | Those made for Safari, done 2026-12-26. Chrome's from its store, done 2026-12-29: many run, not all ([05](05-extensions-and-blocking.md#chrome-extensions)) | 2 |
| Import from other browsers, with a first-launch setup | Done 2026-12-26 for bookmarks with their folders and history, without the first-launch setup: Chrome, Helium, Arc, Brave, Edge, Vivaldi, Opera, Chromium, Firefox, Zen, Safari, and bookmark files. From Safari also open tabs, tab groups, the icons of sites and cookies ([below](#from-safari)) | 2 |
| No password manager | Same: Proton Pass | n/a |
| Automatic updates (Sparkle) | Done, with a small updater of our own ([14](14-releases.md)) | 1 |
| Widevine on request | WebKit uses Apple's FairPlay instead; Spike 7 tests which services play | n/a |

## From Safari

The owner's own browser until now, so more comes over than from the others (`safari.rs`, `ImportWindow.swift`).

- macOS lets an app read Safari's files only with **Full Disk Access**, and only from the next start of the app on. The import window says so and opens the right page of System Settings.
- **Open tabs** arrive asleep, so hundreds cost nothing. **Tab groups** become bookmark folders under "Tab Groups". Tabs of private windows are never read.
- **Cookies** keep the user signed in at most sites. Not where a site also keeps something in its own storage, or ties the session to the browser.
- **Not brought over:** passwords (the owner uses Proton Pass), what sites stored, extensions with their settings, and the history of Safari's other profiles.
- Importing twice doubles nothing. Bookmarks that an older version brought over without folders move into them.

## Tabs between windows

Within its strip, a tab only changes its place. Pulled more than 32 points away it gets a window of its own, which follows the pointer (`TabDrag`); brought within 8 points of another window's strip it goes in there, and can come out again. The page moves as it is, so what plays goes on playing. Only windows of the same profile take a tab, and private ones only take private tabs. A window with one tab moves along with it. Escape takes everything back. In full screen a tab stays in its strip.

A window that has lost its only tab is hidden, not closed, until the button is let go: the tab may come back to it, and the drag began there.

`--check-pull` moves the tabs itself. How it feels with a real pointer has to be tried by hand.

## One row, and no bars

**Tabs in the toolbar.** `Toolbar` lays out the strip in the gap between the address and what belongs to the browser. The address gets 38 % of that room, at most 350. While it has suggestions it grows over the tabs, up to 640; the tabs do not move for that. Tabs shrink to their icons (36) and scroll after that. If less than 260 is left, buttons go: extensions, then forward if there is nothing to go to, the puzzle piece, the profile. All of them can be reached in a menu.

**Hidden bars.** `RootView` gives the page the whole window and keeps the bars just outside, so the address field can take the keyboard at any time. They come at once with ⌘L and ⌘T, or when the pointer rests for 0.1 s within 3 points of the top edge (or of the side, with the tabs there). They leave 0.35 s after the pointer has, but not while something is typed, a tab is dragged, a menu is open or an extension's popup hangs on them. The window buttons go and come with them: AppKit undoes any attempt to move them, so they are hidden. New windows start the way it was chosen last.

**Full screen.** macOS's own keeps the bars. "Full Screen with Only the Page" does both at once, and brings the bars back afterwards if they were there before. What a page puts in full screen itself is a window of WebKit's, which takes our web view and leaves another view in its place. Nothing may put the web view back into our window until then (`PageView.isAway`), and going to another tab ends it first.

**Moving the window.** Only empty places among the bars do it (`WindowMove`). macOS moves a window by everything in its title bar that does not answer the private `_opaqueRectForWindowMoveWhenInTitlebar`, before the view hears of the click; `mouseDownCanMoveWindow` is not enough for views of our own. The bars and the root view answer it, and `--check-drag` fails if macOS stops asking.

`--check-layout`, `--check-hidden` and `--check-screen` look at all of this, but never fill the screen, so real full screen has to be tried by hand.

## Measured from the pictures

Every picture on helium.computer was looked at on 2026-12-25 (there are no videos). The window pictures are drawn at 1.383 pixels per point; sizes here are in points.

**Rows.** Everything sits on one grid: 28 high, 3 apart.

| Layout | Height above the page | How |
| --- | --- | --- |
| Classic | 65 | 3 + 28 tabs + 3 + 28 toolbar + 3 |
| Compact, and Dynamic with one tab | 34 | 3 + 28 + 3 |
| Dynamic with more tabs | 65 | Toolbar first, tabs **below** it |
| Vertical | 34 | Toolbar on top, sidebar 200 wide |
| Frameless | 3 | Only the border around the page |

**The page** is a rounded panel inside the window: 3 from the edges, corners of 8 to 9, a hairline border.

In Kestrel the line can be turned off. So can the corners (Settings > Appearance > Page): the page then reaches the edges of the window, which cut it where they curve, and the line is only drawn where the page meets the bars. The preview of a link lies in the lower corner, so the page's own curve cuts it, and moves to the other side if the link is there. The scrollbar beside the page is macOS's slim one (`scrollbar-width: thin` as a style of the user, which pages can override), and ends where the corners begin to curve: WebKit does that on macOS 27 for a web view that knows its corners (`PageView.cornerConfiguration`). `--check-edges` looks at all of this.

**Tabs**
- The current tab is a filled rounded rectangle (corner 8) in the same colour as the address bar. Other tabs have no background, only a hairline 16 high between them.
- Icon, then title. A long title fades out at the end; no "…".
- The close button shows on the current tab.
- The new tab button follows the last tab. With no tab strip it moves into the toolbar.
- Vertical tabs are 30 high, one every 32, with a faded "New Tab" row after the last. Pinned tabs are outlined tiles in a row at the top. A group is a solid coloured bar with its name and an arrow. A split pair is two half-width tabs in one row.

**Address bar**
- Shows only the site name (`wikipedia.org`). Centred on the window and at most 700 wide in Dynamic and Vertical; at the left in Classic and Compact. Compact gives it about 350 and the tabs the rest.
- Site settings at its left end, bookmark star at its right end.
- After a bang the site's name goes in front of the words, with a thin line between: `Wikipedia | Banana radiation`. The first suggestion says where it goes: "Banana radiation - Wikipedia Search".

**Colours**

| | Light | Dark |
| --- | --- | --- |
| Window | `#ffffff` | `#1d1f1c` |
| Current tab, address bar | `#e8e8e8` | `#3b3d3a` |
| Hairlines | `#ececec` | `#2f3034` |

**Small things worth having**
- "Link copied" appears for a moment at the top right of the page.
- A woken tab shows a small gauge in the address bar. It says how much memory sleeping saved and has a button to never put that site to sleep.
- The tab menu works on several selected tabs: New Tab Below, New Split View, Add to Group, Move to Another Window, Copy URLs, Reload, Duplicate, Pin, Mute Sites, Hibernate, Close, Close Others, Close Above, Close Below.

## Kestrel's own

The first three come first (owner, 2026-12-25).

- A new tab that never loses a keystroke, even while the page is busy.
- Sleeping tabs that show their last picture at once.
- Pre-waking a tab on hover or Ctrl+Tab.
- WebKit: less memory and battery use, the reason for the project.
- Tabs sleep because memory is short, not because a timer ran out.

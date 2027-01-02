# 02 - Instant new tab

## The problem

In Safari, opening a tab triggers an animation as the tab is added to the tab bar. Input is effectively delayed until it finishes. In Chrome, the shortcut gives an immediate new tab with the omnibox focused, and typing works straight away.

## Cause

This is a UI choice, not an engine limit. Since we own the UI, we can remove it.

## Design

1. **Focus first, draw second.** On the new-tab command: create the `Tab` model, set it selected, and make the omnibox first responder **synchronously on the same run-loop turn**. Any visual transition happens afterwards and never gates input.
2. **No animation on the critical path.** Insert the tab into the strip with animation disabled (`NSAnimationContext.runAnimationGroup` with `duration = 0`, or `CATransaction.setDisableActions(true)`). If a subtle animation is wanted later, make it start after focus is set, run on layer properties only (opacity/transform), and keep it under ~100 ms.
   - Done 2026-12-26, in 0.2 s (`Motion.swift`). Every view is at its final place in the same turn of the run loop, so clicks and keys never wait. Only the picture slides there: Core Animation adds a shrinking distance to the layer, in macOS's render server, which goes on while the app is busy. A change on the way starts from what is seen. More than three tabs at a time, restored windows, resizing and scrolling are not animated, and with Reduce Motion a new tab only fades in. Measured on a debug build: `newTab` takes 1.5 to 2 ms among 5 tabs and about 3 ms among 60, the layout after it 0.5 and 0.9 ms, the same with and without movement.
3. **Buffer keystrokes.** Since the omnibox is a real `NSTextField` that is already first responder, keystrokes land in it immediately. Verify there is no window where keys go to the previous tab's web view.
4. **Spare web view: yes, with a blank page already loaded.** [Measured](spike-results.md): it cuts the first response from about 100 ms to 20 ms for about 10 MB. A spare that has loaded nothing does not help. The background below was written before that. Creating a `WKWebView` can involve a WebContent process launch. Whether WebKit already prewarms processes for you is **unconfirmed**. Public reports put view creation at a few ms to 100+ ms, and one macOS 26.2 report says warm-up did not help a ~3 s delay. So: start with lazy creation when the user commits a URL, and keep a spare unattached view in `WebViewFactory` only if Spike 2 shows a worthwhile gain (see [11](11-research-findings.md)).
   - The new-tab page is native (an AppKit view, not a web page), so there is nothing to load before the user types.
   - If used, the spare must use the correct profile's `WKWebsiteDataStore`; keep one per active profile or create lazily on profile switch (verify cost), and release it before removing a data store (doc 04).
5. **Keep the shortcut configurable.** Chrome on macOS uses `Cmd+T`; the original request mentioned `Ctrl+T`. The default is `Cmd+T` (owner decision); the binding is a setting and `Ctrl+T` can be added as an alternative. Wire through the main menu key equivalents so system behaviour (menu flash, accessibility) is correct.

## The new tab page

`HomePage.swift`: the eight sites visited most, the first eight bookmarks and the last five closed tabs. It must never cost the key press anything:

- One view per window, shared by all its empty tabs. Its buttons are made once and only get other names.
- It comes up as it was. After the focus is set, a background task compares the version of the history with the one it knows, and only looks for the top sites if that has changed. No timers. The database is only waited for once, when the history is read at the start.
- The top sites come from the history in memory (`History::top_sites`): 2 to 5 ms for 30,000 pages, depending on what else the Mac does. Search results do not count. A site that was removed stays away until its last page is deleted from the history.
- What the user changes there (`arrange_sites`): a tile that was moved, renamed or added is kept at its place, and the sites visited most fill the places between. A removed one is hidden. Both are kept per profile on this device and are not synced.
- A tile has the name the site gives itself (`SiteNames.swift`: its meta tags, then its web app manifest). For a site that was never opened here, `sites.rs` makes one from the titles in the history, then from the host. Such names are deleted with the last page of the site.
- A tile whose site was never opened here, as after an import, gets its icon while the page is shown (`Icons.fetch`): from `/favicon.ico` or what the front page names, only from the site itself, without cookies, three at a time. A site without one is left alone for two weeks. Private windows never ask.
- A page that is opened names its own icon (`Icons.find`). Each page seen keeps its own, as pages of one site can differ, under a digest of its address and not the address (`pages.txt`, one line added for each change, at most 4000 pages). The list goes when the history does. The site's icon, for pages not seen, is that of the first page seen while the app runs. Reload Without Cache asks the site again, past the cache, and every page that showed the old picture gets the new one.

`--check-home` measures it. On the development Mac, in a Debug build, a new tab is ready for typing after 2 to 6 ms, with the page or without; the difference is smaller than that between two runs. 300 new tabs in a row take 0.8 to 1.7 s and make no further page, web view or web process. `--check-start` covers names, icons and changing the sites.

## Loading before Return

As Safari does with its top hit: while the address field completes to a site from the history, a new tab loads it out of sight (`Tab.loadAhead`). Return makes that web view the tab's page. A tab with a page only connects to the server (`_preconnectToServer:`), because another web view in its place would lose the way back.

**Searches** too, once three letters or more have been typed and the typing pauses for 350 ms, or when a suggestion is chosen with the arrows. Only where the search engine gets the words while they are typed anyway, for its suggestions, and never for what a bang sends elsewhere.

**Links:** when the pointer rests on one that leads to another server, the browser connects to it. Nothing is asked for.

Each has a switch in Settings, Search, and none happens in a private window.

What connecting ahead is worth, the time until the page starts to arrive, in this browser on a home connection (four loads each, 2026-12-27):

| | As it is | Connected ahead |
| --- | --- | --- |
| A Wikipedia article | 505 to 795 ms | 205 to 295 ms |
| A Qwant results page | 1290 to 1395 ms | 665 to 730 ms |

Until Return, the tab is as empty as before and nothing is visited. What matters here:

- **The keyboard stays where it is.** A page that focuses a field of its own as it loads made its web view first responder, out of the middle of the typing. `_setShouldSuppressFirstResponderChanges:` stops that. Without it, nothing is loaded ahead.
- **A page that wants the user is given up**, and loaded anew on Return: a message or question, a password, a permission, a download, a link for another app.
- **A page with sound or video is loaded anew too.** Playback is suspended while it is ahead, and what was refused does not try again.

`--check-ahead` covers all of this.

## What WebKit keeps on disk

WebKit has three sizes and picks by the kind of app: nothing, up to 75 MB for an ordinary app, up to 1 GB per profile for a browser. It gives this one the largest, and there is nothing larger. Settings, Storage offers the middle one, or heavier use of the largest: pages opened from the address field or a bookmark come from the copy on disk without asking the server (`returnCacheDataElseLoad`). Waking a sleeping tab takes what is on disk without asking, whatever this is set to; only what a site forbids keeping is fetched again (Spike 5).

## Acceptance criteria

- Press shortcut, then type immediately: **no dropped characters**, including when pressing keys within the first frame.
- Time from key-down to omnibox caret visible is under one display frame (~16 ms) on the dev machine. Measure with a signpost (`os_signpost`) from `keyDown` to `becomeFirstResponder`.
- If a spare is kept: it is ready for >99% of new-tab presses in normal use (log spare misses), and the measured gain justifies it.

## Edge cases

- Rapid repeated new tabs (spare pool depth of 1 may run out): either build 2 spares or fall back to normal creation, still without blocking focus.
- Opening a link in a new tab (middle click): can take the spare and start loading, not focus the omnibox.
- Memory: one idle spare per profile is small; make it dismissible under memory pressure.

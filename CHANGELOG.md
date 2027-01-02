# Changelog

## 0.16.1

### Fixed

- Reload Without Cache (Shift-Command-R) also gets the site's icon anew
- Pages of one site can have icons of their own, such as documents and spreadsheets. Each shows its own, on the tab and in history

## 0.16.0

### New

- A bookmarks bar below the toolbar, with your bookmarks and folders. Show or hide it with Shift-Command-B, or in Settings, Appearance

## 0.15.0

### New

- Right-click a picture: Save Image, or Save Image As to choose the name, the folder and the format (PNG, JPEG, HEIC or TIFF)
- Right-click a download: Copy Download Link for a download manager, or Open Page to go back to where it came from
- An arrow drops into the downloads button when a download starts, and a ring around the button shows how far it is

### Fixed

- Pictures that some sites keep in a closed-off part of the page, as chat sites do, could stay in the list as "File, Zero kB" for ever. They download now, and a download that never starts says so
- Menus and panels of the top bar no longer overlap their button
- The zoom value in the site panel no longer looks switched off
- Icons under Recently Closed have the same room on all sides
- The spinner of the problem report is level with Send, and the thank-you window is narrower

## 0.14.1

### Fixed

- What you type in the address bar is no longer lost when you switch to another tab and back

## 0.14.0

### New

- Chrome extensions: the Chrome Web Store's "Add to Chrome" button works. You see what the extension can do before adding it, and can save it as a ZIP instead. Chrome extensions aren't officially supported, so some may not work fully
- Google's "switch to Chrome" notices are hidden on its pages. Switch it off in Settings, Appearance

## 0.13.0

### New

- In a new tab, search results start loading when you pause typing, so they are often there the moment you press Return. Switch it off in Settings, Search
- Resting the pointer on a link connects to its site before you click, so a page on another site often starts arriving a few tenths of a second sooner. Switch it off in Settings, Search

### Better

- The button for a site’s settings has its own icon, two sliders, instead of the one from Control Center
- Plainer wording across settings, sync, reports and error pages

### Fixed

- The site and downloads buttons no longer stay highlighted for a moment after their panel closes

## 0.12.0

### New

- Sync: keep your profiles, bookmarks and history the same on all your Macs. Create an account in Settings, Sync. Everything is encrypted on your Mac first, and "What the Server Keeps" lists what is stored

### Fixed

- Pinned tabs at the side fill the width, evenly spaced
- The line around a pinned tab at the side appears right away, and goes when the tabs move back to the top

## 0.11.1

### Better

- Downloads shows a preview of each finished file, such as images, PDFs and text
- The highlight in the downloads list follows the rounded corners of the panel

### Fixed

- A download cancelled before it had started was only called "File"

## 0.11.0

### New

- In a new tab, the suggested site starts loading before you press Return, and other tabs connect to it early. Switch it off in Settings, Search
- A Storage page in Settings shows how much is cached from each site, lets you delete it, and has less, default and heavy caching. Heavy opens cached pages without checking the site, so they can be out of date until you reload

## 0.10.2

### Fixed

- Switching from one menu to another is now immediate

## 0.10.1

### Fixed

- After a menu closed, your next click could open that menu again, wherever you clicked. Clicks now go to what is under the pointer
- Clicking another menu button while a menu is open opens that one straight away

## 0.10.0

### New

- The download button opens a list with progress, speed and time left, where you can cancel or retry. Drag a file out of it, or right-click it to open, show in Finder, copy the link or move it to the trash
- The download button fills as files arrive, and lights up when there is something new

### Fixed

- Clicking from one menu button to another now opens the menu you clicked
- Buttons no longer stay highlighted after the pointer has left them
- The picture of your Mac account no longer has a white ring around it
- A server you trusted by hand is now described as "Encrypted, untrusted certificate"
- Problem reports list your clicks without entries from macOS itself

## 0.9.0

### New

- Pull a tab out of its window to give it a window of its own
- Drag tabs from one window to another. A window with one tab moves with it, and Escape puts everything back

### Fixed

- Location now works: macOS asks whether the browser may use it. Before, the question never appeared

## 0.8.1

- The first click on the address field selects all of it
- One screenshot command, ⇧⌘S. You choose what to capture on the page
- You can scroll while selecting an area, so it can be larger than the window
- Full page screenshots are sharp
- The web inspector opens below the page and stays with its tab
- The update window is easier to read, from the next update on
- The tab preview shows the picture above the details, with only the site's name
- An empty tab of a private window is called New Private Tab
- In the Extensions menu, the pin is easier to see and the highlights line up
- The buttons in the address field no longer show the text cursor, and their highlights line up
- The menu button no longer stays highlighted after its menu closes

## 0.8.0

- Tabs can sit in the toolbar, beside the address. View > Show Tabs in the Toolbar
- ⌥⌘T hides the tabs and the toolbar. They come back at the top edge or when you type. ⇧⌃⌘F fills the screen with only the page
- The page can have square corners and reach the edges of the window. Settings > Appearance
- Screenshots of the visible part, the whole page, one element or an area, saved to Downloads. Under Save and Share, or ⇧⌘S
- A site panel replaces the menu at the start of the address field. It sets camera, microphone, location, pop-ups, autoplay, JavaScript, sound and zoom for each site, and shows what the page uses and where it loads from. ⌃⌘I opens it
- Pointing at a tab shows a picture of its page. CPU use is shown only when the page is busy
- The start page shows sites by name, such as Instagram instead of instagram.com. You can add, rename, move and remove sites and bookmarks there, also with a right click
- Sites you haven't opened yet, for example after an import, get their icons
- Show All on the start page opens your bookmarks, and an x removes a tab from Recently Closed
- History > Restore Last Session brings back your last windows and tabs
- Pinned tabs stay after the browser restarts
- Extensions can be allowed in private windows, one by one, in Settings > Extensions
- Pointing at a sleeping tab no longer starts its audio or video. It starts when you go to the tab
- Dragging a tab no longer moves the window
- Suggestions from bookmarks and history have their own icons
- After a !bang, the address field says which site you are searching
- The "Hold ⌘Q to quit" notice is larger and higher on the screen

## 0.7.0

- Updating works when another account of the same Mac installed the browser, and needs no password there. Before, it asked for one and then opened the old version again. If that happens to you, download this version once and drag it to Applications
- Help > Report a Problem opens a window where you describe what happened, add pictures and choose what to include, such as your recent clicks or the last crash. You can read all of it first. Reports are encrypted on your Mac so only the developer can read them, and don't say who you are
- Right-clicking a page no longer offers Siri, or services such as the search in Safari. They are still in the app's menu

## 0.6.0

- The address field works as in Helium: it shows a short address with the site highlighted. The first click selects it, and a click into it shows the whole address
- A choice of search engines under Settings > Search: DuckDuckGo, Google, Bing, Brave, Ecosia, Kagi, Qwant, Startpage, or one of your own
- Hold ⌘Q to quit, so a mistyped ⌘W can't close everything. Settings > General turns this off
- Profiles have a photo. The first one uses the photo of your Mac account, and Settings > Profiles changes it. The profile menu shows the photos and what is open in each profile
- The extensions menu has a pin and a gear for each extension
- Right-click an extension's button to restart it if it hangs. It keeps its settings
- A slimmer scrollbar that ends where the page's corners begin
- The link preview sits in the corner of the page and moves if it would cover the link
- Settings > Appearance turns off the link preview and the line around the page
- The menu of the address field is shorter, without Siri and the search in Safari
- Site icons show in menus again. macOS 27 had hidden them
- The new tab button stays in place when the tabs fill the window

## 0.5.1

- Fixes Relaunch Now getting stuck after looking for updates. If you are on 0.5.0 or older, quit the browser once with ⌘Q instead, which installs the update
- Looking for updates while one is downloading waits for it, instead of saying that you have the newest version

## 0.5.0

- Hold the back or forward button, or right-click it, to go to any page before or after this one
- Right-click the reload button to reload without the cache, or to empty this site's cache first
- Right-click a tab to move it to a new window without reloading it, to mute it or its whole site, or to close the tabs on either side
- A speaker icon marks tabs that play sound. Click it to mute the tab
- Right-click an empty place among the tabs to bookmark all of them in a folder
- Paste and Go in the menu of the address field
- A shorter menu for pages, with View Page Source

## 0.4.0

- Importing from Safari now also brings open tabs, tab groups, site icons, and cookies, so you stay signed in. Choose what to import under File > Import from Another Browser
- Bookmark folders, in the menus and in the bookmarks window. Imported bookmarks keep theirs
- The address field completes sites you know, shows their icons and finds open tabs. The suggestions are attached to the field
- Rest the pointer on a tab to see its name, address, memory and CPU use
- New tabs show the sites you visit often, your first bookmarks and recently closed tabs. Right-click a site to remove it, or turn this off under Settings > Appearance
- Opening a tab is much faster when there are hundreds
- Tabs animate when they open, close and move, without delaying typing. Off with Reduce Motion
- A spinner on the tab and a thin line above the page show loading
- Tabs are grey while another window is in front
- You can open a server with its own certificate, such as a router or Proxmox at home, after a warning. This applies to that one certificate, and you can undo it from the start of the address field
- Clicking an extension's button again closes its popup
- Fixes tabs that stayed highlighted after opening many with the plus button
- Fixes imported tabs that stayed blank
- The page's corners match the window's

## 0.3.0

- Profiles, each with its own windows, logins, history, bookmarks and extensions. Click the profile button, or go to Settings > Profiles
- Import bookmarks and history from Chrome, Helium, Arc, Brave, Edge, Firefox, Safari and others, with File > Import from Another Browser
- Tabs can be a list at the side: Tabs > Show Tabs at the Side, or Settings > Appearance. Drag the edge to make it wider, or so narrow that only the icons are left
- Closing a tab always frees its memory
- Fixes a rare crash when closing a window

## 0.2.1

- Restarts after a crash without macOS asking first

## 0.2.0

- Extensions made for Safari, such as Proton Pass and uBlock Origin Lite. Turn them on under Settings > Extensions
- A menu with everything behind the three dots, and the same commands on a right click
- Bookmarks, with a star in the address field
- A window for the history, and deleting browsing data
- Settings

## 0.1.0

The first version for daily use.

- Tabs that open at once, sleep when memory is short, and wake where you left them
- An address field with DuckDuckGo, your history and !bangs
- Windows and tabs that come back after quitting, and private windows
- Find in page, zoom, downloads, pinned tabs
- Automatic updates

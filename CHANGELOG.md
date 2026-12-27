# Changelog

## 0.12.0

### New

- Sync: keep your profiles, bookmarks and history the same on all your Macs. Create an account in Settings, Sync. It is all locked on your Mac before it leaves, and "What the Server Keeps" says exactly what is stored

### Fixed

- Pinned tabs at the side share the whole width, with the same space everywhere
- The line around a pinned tab at the side shows at once, and no longer stays behind when the tabs move back to the top

## 0.11.1

### Better

- Downloads shows a small picture of each file that has arrived: images, PDFs, text and whatever else your Mac can draw
- The highlight in the downloads list follows the rounded corners of the panel

### Fixed

- A download cancelled before it had started was only called "File"

## 0.11.0

### New

- In a new tab, the site the address field completes to starts loading before you press Return. Other tabs connect to it ahead. Switch it off in Settings, Search
- A Storage page in Settings: see how much is saved from each site and delete it, and choose less, default or heavy caching. Heavy opens saved pages without asking the site, so they can be out of date until you reload

## 0.10.2

### Fixed

- Switching from one menu to another is now immediate, instead of waiting for the first one to fade away

## 0.10.1

### Fixed

- After a menu closed, your next click could open that menu again, wherever you clicked. Clicks now go to what is under the pointer
- Clicking another menu button while a menu is open should open that one straight away

## 0.10.0

### New

- Downloads have a proper list on their button: how far each one is, how fast and how long it will take, cancel and try again. Drag a file out of it, or right-click a line to open, show in Finder, copy the link or move to the trash
- The download button fills as files arrive, and lights up when something new is there

### Fixed

- Clicking from one menu button to another should open the menu you clicked, not the one before
- Buttons no longer stay highlighted after the pointer has left them
- No more white ring around the picture of your Mac account
- A server you trusted by hand is now described as "Encrypted, untrusted certificate"
- Reports about problems list what you clicked, without the noise from macOS

## 0.9.0

### New

- Pull a tab out of its window to give it a window of its own
- Drag tabs from one window to another. A window with one tab moves with it, and Escape puts everything back

### Fixed

- Location: macOS now asks whether the browser may know where you are. Before, the question never came up and pages couldn't find you

## 0.8.1

- The first click on the address field selects all of it
- One screenshot command, ⇧⌘S. What to take is chosen on the page
- While you choose an area, the page stands still and scrolls under your box, so the area can be larger than the window
- Full page screenshots are sharp
- The web inspector opens below the page, not above it, and stays with its tab
- The window about an update is easier to read. You'll see it from the update after this one
- The picture of a tab is above its details, which give only the name of the site
- An empty tab of a private window is called New Private Tab
- In the Extensions menu, the pin is easier to see and the highlights line up
- The buttons in the address field no longer show the text cursor, and their highlights line up
- The menu button no longer stays highlighted after its menu closes

## 0.8.0

- **One row.** Tabs can sit in the toolbar, beside the address. View > Show Tabs in the Toolbar
- **No bars.** ⌥⌘T hides the tabs and the toolbar; they come back at the top edge or when you type. ⇧⌃⌘F fills the screen with only the page
- **A square page** that reaches the edges of the window, for those who don't like the rounded corners. Settings > Appearance
- **Screenshots** of what you see, the whole page, one element, or an area you adjust, sharp and saved to Downloads. Under Save and Share, or ⇧⌘S
- A panel about the site, in place of the menu at the start of the address field: camera, microphone, location, pop-ups, autoplay, JavaScript, sound and zoom, remembered for each site, and what the page uses and where it was loaded from. ⌃⌘I opens it
- Resting on a tab shows a picture of its page. Processor time is only mentioned when the page really is busy
- The start page shows sites by their names, such as Instagram instead of instagram.com. Edit it to add, rename, move and remove sites, also with a right click; bookmarks can be changed there too
- Sites you haven't opened yet, for example after an import, get their icons
- Show All on the start page opens your bookmarks, and an x takes a tab off Recently Closed
- History > Restore Last Session brings back the windows and tabs of the last time
- Pinned tabs stay after the browser restarts
- Extensions can be allowed in private windows, one by one, in Settings > Extensions
- Pointing at a sleeping tab no longer starts what it was playing; that waits until you go to the tab
- Dragging a tab no longer moves the window
- Suggestions from bookmarks and history are marked as such, in place of the site's icon
- After a !bang, the address field says which site you are searching
- The sign to hold ⌘Q is higher up, larger and calmer

## 0.7.0

- Updating works when another account of the same Mac had installed the browser, and needs no password there. Until now it asked for one and then opened the old version again. **If that happens to you, download this version once and drag it to Applications**; from then on it updates itself
- Help > Report a Problem opens a window: say what happened, add pictures, and choose what goes along, such as the last things you clicked or the last crash. You can read all of it first. It is sealed on your Mac so that only the maker of the browser can read it, and it doesn't say who you are
- Right-clicking a page no longer offers Siri, or services such as the search in Safari. They are still in the app's menu

## 0.6.0

- The address field works as in Helium: short, with only the site bright. The first click selects it, and a click into it shows all of it
- A choice of search engines under Settings > Search: DuckDuckGo, Google, Bing, Brave, Ecosia, Kagi, Qwant, Startpage, or one of your own
- Hold ⌘Q to quit, so that nothing closes when you meant ⌘W. Settings > General turns this off
- Profiles have a photo. The first one starts with that of your Mac account; Settings > Profiles changes it. The profile menu shows the photos and what is open in each profile
- The extensions menu has a pin and a gear for each extension
- Right-click the button of an extension to restart it, for when it hangs. It keeps its settings
- A slimmer scrollbar that ends where the page's corners begin
- The preview of a link lies in the corner of the page, and gets out of the way of a link that is there
- Settings > Appearance turns off the preview of links and the line around the page
- The menu of the address field is short, without Siri and the search in Safari
- Sites have their icons in menus again. macOS 27 had hidden them
- The new tab button stays in place when the tabs fill the window

## 0.5.1

- Fixes Relaunch Now after looking for updates, which got stuck instead of updating. **Coming from 0.5.0 or older, quit the browser once with ⌘Q instead**: that installs the update
- Looking for updates while one is already being downloaded waits for it, instead of saying that you have the newest version

## 0.5.0

- Hold the back or forward button down, or right-click it, to go to any page before or after this one
- Right-click the reload button to reload without the cache, or to empty this site's cache first
- Right-click a tab to move it to a new window, where its page goes on as it was, to mute it or its whole site, or to close the tabs on either side
- A speaker in the tab shows where sound comes from. Click it to mute the tab
- Right-click an empty place among the tabs to bookmark all of them, in a folder
- Paste and Go in the menu of the address field
- A shorter menu for pages, with View Page Source

## 0.4.0

- Coming from Safari: the import now also brings open tabs, tab groups, the icons of sites, and cookies, so you stay signed in. Choose what to bring under File > Import from Another Browser
- Bookmark folders, in the menus and in the bookmarks window. Imported bookmarks keep theirs
- The address field completes sites you know, shows their icons, and finds tabs that are open. Its list is one piece with the field
- Rest the pointer on a tab to see its name, its address, and how much memory and processor time it uses
- New tabs show the sites you visit often, your first bookmarks and the tabs you closed last. Right-click a site to remove it, or turn this off under Settings > Appearance
- Opening a tab is much faster when there are hundreds
- Tabs slide when they open, close and move, and typing never waits for it. Not with Reduce Motion
- A turning ring in the tab and a thin line above the page show that a page loads
- Tabs are grey while another window is in front
- Servers with a certificate of their own, such as a router or Proxmox at home, can be opened after a warning. The choice counts for that one certificate, and the menu at the start of the address field takes it back
- Clicking the button of an extension again closes its popup
- Fixes tabs that stayed highlighted after opening many with the plus button
- Fixes imported tabs that stayed blank
- The page's corners fit those of the window

## 0.3.0

- Profiles, each with its own windows, logins, history, bookmarks and extensions. Click the profile button, or go to Settings > Profiles
- Import bookmarks and history from Chrome, Helium, Arc, Brave, Edge, Firefox, Safari and others, with File > Import from Another Browser
- Tabs can be a list at the side: Tabs > Show Tabs at the Side, or Settings > Appearance. Drag the edge to make it wider, or so narrow that only the icons are left
- Closed tabs always give their memory back
- Fixes a rare crash when closing a window

## 0.2.1

- Starts by itself after a crash, without a question from macOS

## 0.2.0

- Extensions made for Safari, such as Proton Pass and uBlock Origin Lite. Turn them on under Settings > Extensions
- A menu with everything behind the three dots, and the same commands on a right click
- Bookmarks, with a star in the address field
- A window for the history, and deleting browsing data
- Settings

## 0.1.0

The first version to use every day.

- Tabs that open at once, sleep when memory is short, and wake where you left them
- An address field with DuckDuckGo, your history and !bangs
- Windows and tabs that come back after quitting, and private windows
- Find in page, zoom, downloads, pinned tabs
- Updates that arrive by themselves

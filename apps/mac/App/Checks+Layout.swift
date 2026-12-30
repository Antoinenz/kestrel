#if DEBUG
import AppKit
import BrowserCore
import WebKit

/// Where the bars and the page are.
extension Checks {
    func layout(_ look: (BrowserWindow) async -> Void) async {
        defer { try? FileManager.default.removeItem(at: folder) }
        let window = windowForClicks().0
        window.window.setContentSize(NSSize(width: 1240, height: 820))
        await load("article", "Article", in: window)
        await look(window)
        print(failures == 0 ? "All fine" : "\(failures) wrong")
    }
    /// Only for this run. Nothing is written.
    private func set(_ values: [String: Any], _ window: BrowserWindow) {
        UserDefaults.standard.register(defaults: values)
        session.followSettings()
        window.root!.layoutSubtreeIfNeeded()
    }

    /// In the coordinates of the window, as if everything ran from left to right.
    private func place(_ view: NSView, _ window: BrowserWindow) -> NSRect {
        var frame = view.convert(view.bounds, to: window.root!)
        if window.root!.isMirrored { frame.origin.x = window.root!.bounds.width - frame.maxX }
        return frame
    }
    private func box(_ window: BrowserWindow) -> NSRect { place(window.omnibox.field.superview!, window) }
    private func tabs(_ window: BrowserWindow) -> [NSRect] { let see = Seen(window: window); return window.tabs.map { place(see.item($0), window) } }
    private func write(_ text: String, _ window: BrowserWindow) {
        window.openLocation(nil)
        (window.omnibox.field.currentEditor() as? NSTextView)?.insertText(text, replacementRange: NSRange(location: NSNotFound, length: 0))
        window.root!.layoutSubtreeIfNeeded()
    }

    func tabsInToolbar(_ window: BrowserWindow) async {
        let root = window.root!, strip = window.strip
        window.omnibox.isOffline = true
        for path in ["other", "article", "app"] { window.open(URLRequest(url: site.appending(path: path)), from: nil, select: false) }
        await until("more pages load") { window.tabs.allSatisfy { !$0.isLoading } }
        set(["tabsInToolbar": true], window)
        func isTidy() -> Bool {
            let all = [box(window)] + tabs(window)
            return all.allSatisfy { $0.minY == Look.gap && $0.height == Look.row } && zip(all, all.dropFirst()).allSatisfy { $0.maxX < $1.minX } && all.last!.maxX < root.bounds.width - 90
        }
        expect(isTidy() && window.area.frame.minY == 34, "everything is in one row \(box(window)) \(tabs(window))")
        await picture(window, "210-toolbar")
        for i in 0..<4 {
            let at = tabs(window)[i], hit = root.hitTest(root.superview!.convert(NSPoint(x: at.midX, y: at.midY), from: root))
            expect(hit?.isDescendant(of: Seen(window: window).item(window.tabs[i])) == true, "tab \(i) can be clicked")
        }
        expect(root.hitTest(root.superview!.convert(NSPoint(x: box(window).midX, y: 15), from: root))?.isDescendant(of: window.omnibox.field.superview!) == true, "and so can the address")

        // Typing
        let before = tabs(window), small = box(window).width
        write("art", window)
        expect(!window.omnibox.list.isHidden && box(window).width > small + 100 && tabs(window) == before, "the address grows over the tabs, which stay \(box(window).width) of \(small)")
        expect(window.omnibox.list.frame.width == box(window).width, "and the suggestions with it")
        await picture(window, "211-toolbar-typing")
        window.omnibox.dismiss()
        root.layoutSubtreeIfNeeded()
        expect(box(window).width == small, "and it goes back")
        window.newTab(nil)
        root.layoutSubtreeIfNeeded()
        expect(window.window.firstResponder === window.omnibox.field.currentEditor() && isTidy(), "a new tab is ready for typing, and all tabs can be seen")
        window.close(window.selected!)
        window.select(window.tabs[0])
        root.layoutSubtreeIfNeeded()

        // Moving one by hand
        let moved = window.tabs[1], from = tabs(window)[1], home = place(strip, window).minX
        let press = NSEvent.mouseEvent(with: .leftMouseDown, location: strip.convert(NSPoint(x: from.midX - home, y: 14), to: nil), modifierFlags: [], timestamp: 0, windowNumber: window.window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
        strip.press(moved, press)
        strip.pull(to: NSPoint(x: from.midX - home + from.width + 6, y: 14))
        root.layoutSubtreeIfNeeded()
        strip.release()
        root.layoutSubtreeIfNeeded()
        expect(window.tabs[2] === moved && isTidy(), "a tab can be moved along the row")

        // More than fit
        window.pin(window.tabs[0], true)
        for _ in 0..<30 { window.newTab(nil) }
        root.layoutSubtreeIfNeeded()
        let end = place(strip, window).maxX
        func isSeen(_ i: Int) -> Bool { let at = tabs(window)[i]; return at.minX >= place(strip, window).minX && at.maxX <= end && at.width >= 33 }
        expect(isSeen(window.tabs.count - 1), "many tabs scroll to the one that is used \(tabs(window).last!) in \(place(strip, window))")
        await picture(window, "212-toolbar-many")
        window.select(window.tabs[3])
        root.layoutSubtreeIfNeeded()
        expect(isSeen(3) && isSeen(0) && !isSeen(33), "also back, and the pinned one stays")

        // Little room
        window.window.setContentSize(window.window.minSize)
        root.layoutSubtreeIfNeeded()
        expect(isSeen(3) && box(window).width >= 120 && place(strip, window).width >= 100, "a narrow window has room for both \(box(window)) \(place(strip, window))")
        await picture(window, "213-toolbar-narrow")
        write("art", window)
        expect(window.omnibox.list.frame.width > 200, "and for suggestions \(window.omnibox.list.frame)")
        await picture(window, "214-toolbar-narrow-typing")
        window.omnibox.dismiss()
        window.window.setContentSize(NSSize(width: 1240, height: 820))

        // From right to left
        for view in Seen.views(window.window.contentView!.superview!) { view.userInterfaceLayoutDirection = .rightToLeft; view.needsLayout = true }
        root.layoutSubtreeIfNeeded()
        expect(box(window).maxX < place(strip, window).minX && isSeen(3) && isSeen(0), "from right to left it is the other way round")
        await picture(window, "215-toolbar-mirrored")
        for view in Seen.views(window.window.contentView!.superview!) { view.userInterfaceLayoutDirection = .leftToRight; view.needsLayout = true }
        window.close(Array(window.tabs[4...]), keeping: window.tabs[3])
        set(["tabsAtSide": true], window)
        expect(strip.isAtSide && !strip.isInToolbar && window.area.frame.minX > 200, "at the side goes before it")
        set(["tabsAtSide": false, "tabsInToolbar": false], window)
        expect(window.area.frame.minY == Look.header && tabs(window)[0].minY == Look.gap && box(window).minY == 34, "and back to two rows")
    }

    func hiddenBars(_ window: BrowserWindow) async {
        let root = window.root!, area = window.area, light = window.window.standardWindowButton(.closeButton)!
        var at = NSPoint(x: 600, y: 400)
        // From the top of the window, like everything else here.
        root.pointer = { NSPoint(x: at.x, y: root.bounds.height - at.y) }
        func rest(_ time: Double) async { try? await Task.sleep(for: .seconds(time)) }
        func go(_ x: CGFloat, _ y: CGFloat) { at = NSPoint(x: x, y: y); root.pointerMoved() }
        func settle() { root.layoutSubtreeIfNeeded() }
        /// Only the page can be seen.
        func isBare() -> Bool {
            settle()
            return !root.showsBars && area.frame == root.bounds && box(window).maxY < 0 && tabs(window).allSatisfy { $0.maxY < 0 || $0.maxX < 0 }
                && light.isHidden
        }
        window.window.makeFirstResponder(window.selected!.webView)
        window.omnibox.isOffline = true
        let before = (area.frame, light.frame)
        for (name, values) in [("top", [:]), ("toolbar", ["tabsInToolbar": true]), ("side", ["tabsInToolbar": false, "tabsAtSide": true])] as [(String, [String: Any])] {
            set(values, window)
            // One each. The window lies behind others, where macOS is late with drawing what slides, so pictures of that can be old.
            Motion.chosen = name == "top" ? .all : name == "side" ? Motion.Amount.none : .fades
            at = NSPoint(x: 600, y: 400)
            window.toggleBars(nil)
            expect(isBare(), "\(name): the page has the whole window \(area.frame) \(box(window)) \(tabs(window)[0]) \(light.frame)")
            await picture(window, "220-hidden-\(name)")
            let seen = await number(window.selected, "return innerHeight")
            expect(seen == Int(root.bounds.height), "\(name): and the page knows \(seen)")
            go(600, 1)
            at.y = 200
            await rest(0.3)
            expect(isBare(), "\(name): passing the edge changes nothing")
            go(600, 1)
            await until("\(name): staying there brings the bars") { root.showsBars }
            settle()
            expect(area.frame == root.bounds && box(window).minY >= Look.gap && tabs(window)[0].minX >= Look.gap && !light.isHidden && light.alphaValue == 1 && light.frame == before.1, "\(name): over the page")
            await until("\(name): and arrive") { root.subviews.allSatisfy { view in view.layer?.presentation().map { $0.position == view.layer!.position } ?? true } }
            await picture(window, "221-shown-\(name)")
            at.y = 25
            await rest(0.8)
            expect(root.showsBars, "\(name): they stay under the pointer")
            at.y = 300
            await rest(0.1)
            expect(root.showsBars, "\(name): and a moment longer")
            await until("\(name): then they leave") { isBare() }

            // Typing
            window.openLocation(nil)
            expect(root.showsBars && box(window).minY >= Look.gap && window.window.firstResponder === window.omnibox.field.currentEditor(), "\(name): the address comes at once with the keyboard")
            write("art", window)
            await rest(0.8)
            expect(root.showsBars && !window.omnibox.list.isHidden && window.omnibox.list.frame.minY == box(window).minY, "\(name): and stays, with its suggestions")
            if name == "top" { await picture(window, "222-hidden-typing") }
            window.window.makeFirstResponder(window.selected!.webView)
            await until("\(name): until the page is used again") { isBare() }
            window.newTab(nil)
            expect(root.showsBars && window.window.firstResponder === window.omnibox.field.currentEditor(), "\(name): so it is with a new tab")
            window.close(window.selected!)
            await until("\(name): which closes again") { isBare() && window.window.firstResponder === window.selected!.webView }
            window.showSite(nil)
            expect(root.showsBars && window.sitePanel != nil && box(window).minY >= Look.gap, "\(name): the panel about the site brings them, to hang on")
            window.sitePanel?.close()
            await until("\(name): and they leave after it") { isBare() }
            if name == "side" {
                go(1, 400)
                await rest(0.4)
                expect(root.showsBars, "the side works, too")
                at.x = 600
                await until("and lets them go") { isBare() }
            }
            // Clicks at the very top belong to the page.
            let top = root.superview!, hit = top.hitTest(NSPoint(x: 600, y: top.bounds.height - 12))
            expect(hit?.isDescendant(of: area) == true && hit?.mouseDownCanMoveWindow == false, "\(name): a click at the top reaches the page \(hit.map { "\(type(of: $0))" } ?? "nothing")")
            window.window.title = "Another"
            window.window.setContentSize(NSSize(width: 1100, height: 700))
            window.window.displayIfNeeded()
            expect(isBare(), "\(name): also in another size")
            window.window.setContentSize(NSSize(width: 1240, height: 820))
            window.toggleBars(nil)
            settle()
            expect(area.frame != root.bounds && light.frame == before.1 && !light.isHidden && light.alphaValue == 1, "\(name): and all is back")
        }
        set(["tabsAtSide": false], window)
        expect(area.frame == before.0, "as it was")
        // How long until the keyboard is in a new tab, and until all of it is laid out.
        func measure() async -> (focus: Double, drawn: Double) {
            var all: [(Double, Double)] = []
            for _ in 0..<9 {
                let start = CACurrentMediaTime()
                window.newTab(nil)
                let focus = CACurrentMediaTime()
                settle()
                CATransaction.flush()
                all.append((focus - start, CACurrentMediaTime() - start))
                window.close(window.selected!)
                await rest(0.05)
            }
            return (all.map(\.0).sorted()[4] * 1000, all.map(\.1).sorted()[4] * 1000)
        }
        Motion.chosen = .all
        let plain = await measure()
        set(["tabsInToolbar": true], window)
        let row = await measure()
        window.toggleBars(nil)
        let bare = await measure()
        window.toggleBars(nil)
        set(["tabsInToolbar": false], window)
        for (name, time) in [("on top", plain), ("in the toolbar", row), ("hidden", bare)] { print("      ", name, time.focus.formatted(.number.precision(.fractionLength(1))), "ms to type,", time.drawn.formatted(.number.precision(.fractionLength(1))), "ms drawn") }
        expect(max(row.drawn, bare.drawn) < plain.drawn + 8, "a new tab is as quick as always")
        for menu in [window.menu(), NSApp.mainMenu!.items.compactMap(\.submenu).first { $0.title == "View" }!] {
            expect(menu.items.contains { $0.title == "Hide Tabs and Toolbar" }, "it is in the menu \(menu.title)")
        }
        // One that closes while its bars are away.
        let other = session.newWindow()
        other.toggleBars(nil)
        other.window.performClose(nil)
        await until("a window closes without its buttons in sight") { !session.windows.contains { $0 === other } }
    }

    /// Clicks are handed to the views as AppKit would, and nothing moves the real window or pointer.
    func dragging(_ window: BrowserWindow) async {
        let root = window.root!, frame = root.superview!, strip = window.strip, see = Seen(window: window)
        window.omnibox.isOffline = true
        for path in ["other", "article", "app"] { window.open(URLRequest(url: site.appending(path: path)), from: nil, select: false) }
        await until("more pages load") { window.tabs.allSatisfy { !$0.isLoading } }
        window.pin(window.tabs[0], true)
        window.pin(window.tabs[1], true)
        /// Of what lies there, in the coordinates of the root view.
        func press(_ x: CGFloat, _ y: CGFloat) -> (hit: NSView?, event: NSEvent) {
            let at = NSPoint(x: root.isMirrored ? root.bounds.width - x : x, y: y)
            let event = NSEvent.mouseEvent(with: .leftMouseDown, location: root.convert(at, to: nil), modifierFlags: [], timestamp: 0, windowNumber: window.window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
            return (frame.hitTest(frame.convert(at, from: root)), event)
        }
        /// Whether a press there moves the window.
        func moves(_ x: CGFloat, _ y: CGFloat) -> Bool {
            let (hit, event) = press(x, y), before = WindowMove.count
            hit?.mouseDown(with: event)
            strip.release()
            return WindowMove.count > before
        }
        /// What macOS takes for its map: where a view says that the window must not be moved by it.
        func refuses(_ view: NSView) -> Bool {
            let name = NSSelectorFromString("_opaqueRectForWindowMoveWhenInTitlebar")
            guard !view.mouseDownCanMoveWindow else { return false }
            // Without it, macOS has changed how it does this, and somebody should look again.
            guard view.responds(to: name) else { return false }
            typealias Ask = @convention(c) (NSView, Selector) -> NSRect
            return unsafeBitCast(view.method(for: name), to: Ask.self)(view, name).contains(view.bounds)
        }
        for (name, values) in [("top", [:]), ("toolbar", ["tabsInToolbar": true]), ("side", ["tabsInToolbar": false, "tabsAtSide": true])] as [(String, [String: Any])] {
            set(values, window)
            for crowd in [0, 30] {
                for _ in 0..<crowd { window.newTab(nil) }
                window.select(window.tabs[2])
                root.layoutSubtreeIfNeeded()
                let what = "\(name), \(window.tabs.count) tabs"
                expect([root, strip, strip.superview!, window.omnibox.field.superview!.superview!].allSatisfy(refuses), "\(what): macOS is told not to move the window by the bars")
                var wrong: [String] = [], seen = 0
                for (tab, at) in zip(window.tabs, tabs(window)) {
                    let clip = place(strip, window).intersection(at)
                    guard see.item(tab).isInView, clip.width > 8, !clip.isNull else { continue }
                    seen += 1
                    // Not on the close button or speaker, which wait for the real mouse.
                    for (x, y) in [(clip.minX + 1, clip.midY), (clip.minX + 4, clip.minY + 1), (clip.minX + 4, clip.maxY - 1), (clip.minX + 4, clip.minY - 2)] where moves(x, y) { wrong.append("\(tab.title) \(x) \(y)") }
                    root.layoutSubtreeIfNeeded()
                }
                expect(wrong.isEmpty && seen > 2, "\(what): none of the \(seen) tabs in sight moves the window \(wrong)")
                window.select(window.tabs[2])
                root.layoutSubtreeIfNeeded()
                let gap = tabs(window)[2]
                expect(name == "side" ? !moves(gap.midX, gap.maxY + 1) : !moves(gap.maxX + 1, gap.midY), "\(what): nor the gap after one")
            }
            window.close(Array(window.tabs[4...]), keeping: window.tabs[2])
            root.layoutSubtreeIfNeeded()

            // A drag that a tab began goes to that tab, even if it is at another place by then.
            let tab = window.tabs[2], at = tabs(window)[2], (hit, down) = press(at.minX + 5, at.midY), before = WindowMove.count
            hit?.mouseDown(with: down)
            let to = press(name == "side" ? at.minX + 5 : at.maxX + 60, name == "side" ? at.maxY + 25 : at.midY).event
            hit?.mouseDragged(with: to)
            root.layoutSubtreeIfNeeded()
            hit?.mouseUp(with: to)
            root.layoutSubtreeIfNeeded()
            expect(window.tabs[3] === tab && WindowMove.count == before, "\(name): dragging a tab moves it and nothing else")

            // Buttons, also those that are grey, and the address
            let bar = window.omnibox.field.superview!.superview!, grey = bar.subviews.compactMap { $0 as? IconButton }.filter { !$0.isEnabled && !$0.isHidden && $0.frame.width > 0 }
            for button in grey { let at = place(button, window); expect(!moves(at.midX, at.midY), "\(name): a grey button does not move the window") }
            expect(!grey.isEmpty, "\(name): there are some")
            let controls = Seen.views(bar).filter { $0 is NSButton || $0 is AddressBox }
            expect(controls.allSatisfy { !$0.mouseDownCanMoveWindow }, "\(name): no control does")

            // What is empty still does.
            let end = tabs(window).last!, free = name == "side" ? NSPoint(x: end.midX, y: end.maxY + 200) : NSPoint(x: end.maxX + 38, y: end.midY)
            expect(moves(free.x, free.y), "\(name): the empty place after the tabs moves it \(press(free.x, free.y).hit.map { "\($0)" } ?? "nothing")")
            expect(moves(78, 15), "\(name): and so does the one beside the window buttons")
            expect(!moves(600, 500), "\(name): but not the page")
        }
        set(["tabsAtSide": false], window)
        window.toggleBars(nil)
        root.showBars()
        root.layoutSubtreeIfNeeded()
        let at = tabs(window)[2]
        expect(!moves(at.minX + 5, 10) && moves(700, 10) && !moves(600, 500), "the same over the page, while the bars are hidden")
    }

    func fullScreen(_ window: BrowserWindow) async {
        let root = window.root!, area = window.area
        let note = Notification(name: NSWindow.willEnterFullScreenNotification)
        // The user's screen is not ours, so only the window's own part of it.
        window.turnFullScreen = { if root.isFullScreen { window.windowWillExitFullScreen(note) } else { window.windowWillEnterFullScreen(note) }; root.layoutSubtreeIfNeeded() }
        let before = area.frame
        window.turnFullScreen()
        expect(root.isFullScreen && area.frame == before && tabs(window)[0].minX == Look.gap, "full screen keeps the bars")
        window.showOnlyPage(nil)
        root.layoutSubtreeIfNeeded()
        expect(area.frame == root.bounds && area.layer?.cornerRadius == 0 && area.layer?.borderWidth == 0, "from there, only the page is one step")
        window.showOnlyPage(nil)
        expect(!root.isFullScreen && !window.hidesBars && area.frame == before, "and the way back shows them again")
        window.showOnlyPage(nil)
        expect(root.isFullScreen && window.hidesBars && area.frame == root.bounds, "or both at once")
        window.toggleBars(nil)
        window.turnFullScreen()
        window.toggleBars(nil)
        window.showOnlyPage(nil)
        window.showOnlyPage(nil)
        expect(!root.isFullScreen && window.hidesBars, "bars that were hidden before stay so")
        window.toggleBars(nil)
        root.layoutSubtreeIfNeeded()

        // The page's own. WebKit takes the view to another window and leaves something in its place, which is what is done here.
        let tab = window.selected!, view = tab.webView as! PageView, stand = NSView(frame: view.frame)
        let screen = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 900, height: 600), styleMask: .borderless, backing: .buffered, defer: false)
        screen.isReleasedWhenClosed = false
        view.holder.replaceSubview(view, with: stand)
        view.frame = screen.contentView!.bounds
        screen.contentView!.addSubview(view)
        screen.orderBack(nil)
        view.pretended = true
        if #available(macOS 27, *) {
            screen.displayIfNeeded()
            let all = view.effectiveCornerRadii
            expect(all.map { max($0.topLeft, $0.topRight, $0.bottomLeft, $0.bottomRight) } ?? 0 == 0, "a page that fills the screen has no corners")
        }
        window.tabTurned(tab)
        expect(view.window === screen, "news about the tab leaves it there")
        window.newTab(nil)
        try? await Task.sleep(for: .milliseconds(300))
        expect(view.window === screen && tab.picture == nil, "another tab waits for it to come back")
        view.holder.replaceSubview(stand, with: view)
        view.pretended = nil
        screen.close()
        await until("and then it is put away as always") { view.superview == nil && tab.picture != nil }
        window.close(window.selected!)
        window.select(tab)
        expect(view.superview === view.holder && view.holder.superview === area && view.holder.frame == area.bounds && view.frame == view.holder.bounds, "and fits when it is shown again")

        // WebKit docks its inspector where the coordinates of what holds the page start, and moves the page past it. Done here
        // by hand, because opening the inspector would take the keyboard.
        view.frame = NSRect(x: 0, y: 200, width: view.holder.bounds.width, height: view.holder.bounds.height - 200)
        expect(view.convert(view.bounds, to: area).minY == 0, "a docked inspector is below the page \(view.convert(view.bounds, to: area))")
        view.frame = view.holder.bounds
    }

    /// The row of bookmarks below the toolbar.
    func bookmarksBar(_ window: BrowserWindow) async {
        let marks = window.marks, root = window.root!, core = window.profile.marks
        root.layoutSubtreeIfNeeded()
        expect(marks.isHidden, "there is no row for bookmarks while there are none")
        let page = window.area.frame
        core.saveBookmark(url: site.appending(path: "article").absoluteString, title: "Article")
        core.changeBookmark(page: KeptPage(url: site.appending(path: "other").absoluteString, title: "Other", time: 4_000_000_000, folder: "Reading\nLater"), title: "Other", folder: "Reading\nLater")
        session.bookmarksChanged()
        root.layoutSubtreeIfNeeded()
        var shown: [BookmarkButton] { marks.subviews.compactMap { $0 as? BookmarkButton }.filter { !$0.isHidden } }
        expect(!marks.isHidden && shown.map { $0.accessibilityLabel() ?? "" } == ["Article", "Reading"], "it has the bookmarks and folders that are in none: \(shown.map { $0.accessibilityLabel() ?? "" })")
        expect(window.area.frame.height == page.height - Look.row - Look.gap && marks.frame.minY >= window.bar.frame.maxY, "below the toolbar, and above the page")
        await picture(window, "140-bookmarks-bar")
        shown.first?.open(false)
        await until("a click opens one") { window.selected?.title == "Article" }
        for i in 0..<30 { core.saveBookmark(url: "https://site\(i).example/", title: "A bookmark with a long name \(i)") }
        session.bookmarksChanged()
        root.layoutSubtreeIfNeeded()
        let more = marks.subviews.compactMap { $0 as? IconButton }.first { !($0 is BookmarkButton) }
        expect(shown.count < 32 && more?.isHidden == false && shown.allSatisfy { $0.frame.maxX <= more!.frame.minX }, "what has no room is left to a menu: \(shown.count) shown")
        await picture(window, "140-bookmarks-bar-full")
        set(["showsBookmarksBar": false], window)
        expect(marks.isHidden && window.area.frame.height == page.height, "and it can be put away")
        set(["showsBookmarksBar": true], window)
        for mark in core.bookmarks() { core.forgetBookmark(url: mark.url, folder: mark.folder) }
        session.bookmarksChanged()
        root.layoutSubtreeIfNeeded()
        expect(marks.isHidden && window.area.frame.height == page.height, "it goes with the last bookmark")
    }

    func squarePage(_ window: BrowserWindow) async {
        let area = window.area, root = window.root!, before = area.frame
        set(["roundsPage": false], window)
        expect(area.frame == NSRect(x: 0, y: Look.header, width: root.bounds.width, height: root.bounds.height - Look.header), "a square page reaches the edges \(area.frame)")
        expect(area.layer?.cornerRadius == 0 && area.layer?.borderWidth == 0, "and has no corners of its own")
        if #available(macOS 27, *) {
            window.window.displayIfNeeded()
            let all = window.selected!.webView!.effectiveCornerRadii
            expect(all?.topLeft == 0 && all?.bottomRight ?? 0 > 0, "its scrollbar still ends where the window curves \(all?.topLeft ?? -1) \(all?.bottomRight ?? -1)")
        }
        await picture(window, "200-square")
        set(["showsOutline": false], window)
        await picture(window, "201-square-no-line")
        set(["tabsAtSide": true, "showsOutline": true], window)
        expect(area.frame.maxX == root.bounds.width && area.frame.maxY == root.bounds.height && area.frame.minX == Look.gap * 2 + 200, "also beside the tabs \(area.frame)")
        area.pointer = { NSPoint(x: 400, y: 100) }
        area.showLink(URL(string: "https://example.com/a/link"))
        await picture(window, "202-square-side")
        area.showLink(nil)
        set(["tabsAtSide": false, "roundsPage": true], window)
        expect(area.frame == before && area.layer?.cornerRadius ?? 0 > 0 && area.layer?.borderWidth == 1, "and round again")
    }
}
#endif

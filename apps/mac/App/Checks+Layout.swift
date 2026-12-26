#if DEBUG
import AppKit
import WebKit

/// Where the bars and the page are.
extension Checks {
    func layout() async {
        defer { try? FileManager.default.removeItem(at: folder) }
        let window = windowForClicks().0
        window.window.setContentSize(NSSize(width: 1240, height: 820))
        await load("article", "Article", in: window)
        await squarePage(window)
        await tabsInToolbar(window)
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
    private func type(_ text: String, _ window: BrowserWindow) {
        window.openLocation(nil)
        (window.omnibox.field.currentEditor() as? NSTextView)?.insertText(text, replacementRange: NSRange(location: NSNotFound, length: 0))
        window.root!.layoutSubtreeIfNeeded()
    }

    private func tabsInToolbar(_ window: BrowserWindow) async {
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
        type("art", window)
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
        type("art", window)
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

    private func squarePage(_ window: BrowserWindow) async {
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

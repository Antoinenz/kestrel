#if DEBUG
import AppKit
import WebKit

/// Tabs that are pulled out of a window, and into another one.
extension Checks {
    func pulling(_ window: BrowserWindow) async {
        window.window.setFrame(NSRect(x: 200, y: 200, width: 1240, height: 820), display: false)
        window.omnibox.isOffline = true
        for path in ["other", "app"] { window.open(URLRequest(url: site.appending(path: path)), from: nil, select: false) }
        await until("more pages load") { window.tabs.allSatisfy { !$0.isLoading } }
        window.window.layoutIfNeeded()

        /// Which window the system would say is under the pointer. A check's windows are not seen by anybody.
        var under: BrowserWindow?
        TabDrag.windowBelow = { _, _ in under?.window.windowNumber ?? 0 }
        func onScreen(_ tab: Tab, in window: BrowserWindow) -> NSPoint {
            window.window.layoutIfNeeded()
            let item = Seen(window: window).item(tab)
            return window.window.convertPoint(toScreen: item.convert(NSPoint(x: item.bounds.midX, y: item.bounds.midY), to: nil))
        }
        func event(_ kind: NSEvent.EventType, _ point: NSPoint, _ window: BrowserWindow) -> NSEvent {
            NSEvent.mouseEvent(with: kind, location: window.window.convertPoint(fromScreen: point), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
        }
        /// Takes the tab and moves the pointer there, as the strip hears of it. Says where it was taken.
        @discardableResult func take(_ tab: Tab, in window: BrowserWindow, to move: CGVector) -> NSPoint {
            let start = onScreen(tab, in: window), end = NSPoint(x: start.x + move.dx, y: start.y + move.dy)
            window.strip.press(tab, event(.leftMouseDown, start, window))
            window.strip.pull(event(.leftMouseDragged, end, window))
            return start
        }
        func near(_ a: NSPoint, _ b: NSPoint) -> Bool { abs(a.x - b.x) <= 2 && abs(a.y - b.y) <= 2 }
        func isHidden(_ window: BrowserWindow) -> Bool { window.window.alphaValue == 0 && window.window.ignoresMouseEvents }
        func windowOf(_ tab: Tab) -> BrowserWindow { tab.owner! }

        let tabs = window.tabs, article = tabs[0], other = tabs[1], app = tabs[2]
        let view = article.webView!
        _ = await js(article, "window.old = 7")

        // Within the strip
        var start = take(article, in: window, to: CGVector(dx: 260, dy: -20))
        expect(TabDrag.current == nil && window.tabs.first !== article && session.windows.count == 1, "a little way off, a tab only moves along the strip")
        window.strip.release()
        window.move(article, to: 0)

        // Out of it
        start = take(article, in: window, to: CGVector(dx: 40, dy: -300))
        let first = windowOf(article)
        expect(TabDrag.current != nil && session.windows.count == 2 && first !== window && first.tabs == [article] && window.tabs == [other, app], "pulled far enough, it gets a window of its own")
        let pointer = NSPoint(x: start.x + 40, y: start.y - 300)
        expect(article.webView === view && view.window === first.window, "with the same page in it")
        expect(near(onScreen(article, in: first), pointer), "the tab is under the pointer \(onScreen(article, in: first)) \(pointer)")
        let origin = first.window.frame.origin
        TabDrag.current?.move(to: NSPoint(x: pointer.x + 120, y: pointer.y - 60))
        expect(first.window.frame.origin == NSPoint(x: origin.x + 120, y: origin.y - 60), "and the window follows \(first.window.frame.origin) \(origin)")

        // Into another one
        under = window
        let between = onScreen(app, in: window)
        TabDrag.current?.move(to: between)
        window.window.layoutIfNeeded()
        expect(article.owner === window && window.tabs.count == 3 && window.selected === article && view.window === window.window, "over another window's tabs it goes in there")
        expect(window.tabs == [other, article, app], "where the pointer is \(window.tabs.map(\.title))")
        expect(isHidden(first) && window.strip.isDragging, "the empty window is out of sight, and the tab is still held")
        TabDrag.current?.move(to: NSPoint(x: between.x - 400, y: between.y))
        expect(window.tabs.first === article, "and can be moved along \(window.tabs.map(\.title))")

        // And out again
        under = nil
        TabDrag.current?.move(to: NSPoint(x: between.x, y: between.y - 250))
        expect(article.owner === first && !isHidden(first) && session.windows.count == 2 && window.tabs == [other, app], "out again, into the same window as before")
        TabDrag.current?.end()
        window.strip.release()
        await until("it stays there, and the page is as it was") { await number(article, "return window.old") == 7 }
        expect(TabDrag.current == nil && session.windows.count == 2 && first.selected === article && !first.strip.isDragging, "after the button is let go")
        session.storage.flush()
        let saved = try! session.storage.windows()
        expect(saved.count == 2 && saved.flatMap(\.tabs).count == 3 && saved.contains { $0.tabs.map(\.id) == [article.id] }, "so it is on disk \(saved.map { $0.tabs.map(\.id) })")
        await picture(first, "300-pulled-out")

        // The only tab takes its window along
        let frame = first.window.frame
        start = take(article, in: first, to: CGVector(dx: 30, dy: 0))
        expect(TabDrag.current != nil && session.windows.count == 2 && first.window.frame.origin == NSPoint(x: frame.minX + 30, y: frame.minY), "a window with one tab moves with it \(first.window.frame.origin) \(frame.origin)")

        // Escape
        under = window
        TabDrag.current?.move(to: onScreen(other, in: window))
        expect(article.owner === window && isHidden(first), "it can be brought to another window")
        TabDrag.current?.cancel()
        window.strip.release()
        expect(TabDrag.current == nil && article.owner === first && first.window.frame == frame && !isHidden(first) && session.windows.count == 2 && window.tabs == [other, app], "and Escape takes all of it back")

        // For good
        under = window
        take(article, in: first, to: CGVector(dx: 30, dy: 0))
        TabDrag.current?.move(to: onScreen(other, in: window))
        TabDrag.current?.end()
        expect(session.windows.count == 1 && article.owner === window && window.tabs.count == 3 && view.window === window.window, "let go there, the empty window is gone")
        session.storage.flush()
        let kept = try! session.storage.windows()
        expect(kept.count == 1 && kept[0].tabs.count == 3, "from disk, too \(kept.map { $0.tabs.map(\.id) })")

        // What brings a page back goes along. It is written when a tab is left.
        window.select(other)
        await until("the page that is left is written down") { session.storage.flush(); return session.storage.state(tab: article.id) != nil }
        take(article, in: window, to: CGVector(dx: 0, dy: -300))
        let again = windowOf(article)
        under = window
        TabDrag.current?.move(to: onScreen(other, in: window))
        TabDrag.current?.end()
        session.storage.flush()
        expect(again !== window && article.owner === window && session.storage.state(tab: article.id) != nil && session.storage.takeError() == nil, "and is still there after the trip out and back")

        // Back to where it was, within one window
        let order = window.tabs
        start = take(order[0], in: window, to: CGVector(dx: 0, dy: -300))
        TabDrag.current?.cancel()
        expect(window.tabs == order && session.windows.count == 1 && order[0].owner === window, "Escape puts it back in its place \(window.tabs.map(\.title))")

        // The events themselves: letting go and Escape. Moves are not sent, as the drag then asks where the real pointer is.
        func send(_ event: NSEvent) { NSApp.postEvent(event, atStart: false) }
        take(order[0], in: window, to: CGVector(dx: 0, dy: -300))
        send(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.window.windowNumber, context: nil, characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: 53)!)
        await until("the Escape key takes it back") { TabDrag.current == nil && window.tabs == order }
        take(order[0], in: window, to: CGVector(dx: 0, dy: -300))
        let apart = windowOf(order[0])
        send(event(.leftMouseUp, .zero, window))
        await until("letting go of the button leaves it there") { TabDrag.current == nil && apart !== window && order[0].owner === apart }
        window.receive(order[0], from: apart)
        window.move(order[0], to: 0)
        apart.window.close()

        // Not into any window
        let hidden = session.newWindow(isPrivate: true)
        hidden.window.setFrame(NSRect(x: 300, y: 100, width: 900, height: 600), display: false)
        under = hidden
        take(other, in: window, to: CGVector(dx: 0, dy: -300))
        hidden.window.layoutIfNeeded()
        TabDrag.current?.move(to: onScreen(hidden.selected!, in: hidden))
        expect(other.owner !== hidden && hidden.tabs.count == 1, "a tab does not go into a private window")
        TabDrag.current?.cancel()
        hidden.window.close()
        under = nil

        // A pinned one, and tabs at the side
        window.pin(window.tabs[0], true)
        let pinned = window.tabs[0]
        take(pinned, in: window, to: CGVector(dx: 0, dy: -300))
        let third = windowOf(pinned)
        expect(third !== window && pinned.isPinned && third.tabs.first === pinned, "a pinned tab stays pinned")
        TabDrag.current?.end()
        third.window.close()
        UserDefaults.standard.register(defaults: ["tabsAtSide": true])
        session.followSettings()
        window.window.layoutIfNeeded()
        let last = window.tabs.last!
        take(last, in: window, to: CGVector(dx: 60, dy: 0))
        expect(TabDrag.current == nil, "at the side, a tab can be pulled a little way off")
        window.strip.release()
        take(last, in: window, to: CGVector(dx: 400, dy: 0))
        expect(TabDrag.current != nil && last.owner !== window, "and further out into a window of its own")
        TabDrag.current?.end()
        last.owner?.window.close()
        TabDrag.windowBelow = { NSWindow.windowNumber(at: $0, belowWindowWithWindowNumber: $1.windowNumber) }
    }
}
#endif

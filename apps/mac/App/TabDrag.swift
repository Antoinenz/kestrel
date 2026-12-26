import AppKit

/// A tab that has been pulled out of its strip. It gets a window of its own, which follows the pointer, and goes into
/// whichever strip of the same profile it is brought to, and out of that one again, until the button is let go. A tab that
/// is alone takes its window along. Escape takes all of it back.
///
/// Within one strip the strip moves tabs by itself, and none of this is there.
final class TabDrag {
    private(set) static var current: TabDrag?
    /// How far beyond its strip a tab has to be pulled to come out, and how near to another strip to go in.
    private static let out: CGFloat = 32, into: CGFloat = 8

    private let tab: Tab
    /// The one that has the tab now.
    private var window: BrowserWindow
    /// Where the tab was taken, from its top left.
    private let grip: NSPoint
    private let home: (window: BrowserWindow, index: Int, frame: NSRect)
    /// While the window follows the pointer: where in it the pointer is.
    private var held: NSPoint?
    /// Windows whose only tab is elsewhere now. Hidden until the end, when it is clear that they are not needed again.
    private var spares: [BrowserWindow] = []
    private var monitor: Any?

    /// The number of the window that is seen at this point of the screen, below the given one, of whatever app. The checks
    /// have their own.
    static var windowBelow: (NSPoint, NSWindow) -> Int = { NSWindow.windowNumber(at: $0, belowWindowWithWindowNumber: $1.windowNumber) }

    private init(_ tab: Tab, _ window: BrowserWindow, _ index: Int, _ grip: NSPoint) {
        (self.tab, self.window, self.grip) = (tab, window, grip)
        home = (window, index, window.window.frame)
    }

    /// Takes over from the strip, once the tab is far enough from it. `index` is where it was when it was taken.
    static func begin(_ tab: Tab, of window: BrowserWindow, from index: Int, grip: NSPoint, at point: NSPoint) {
        // In full screen, another window would come up on top of it.
        guard current == nil, !window.window.styleMask.contains(.fullScreen), window.tabs.count == 1 || isFar(point, from: window) else { return }
        let drag = TabDrag(tab, window, index, grip)
        current = drag
        Trail.add("tab pulled out")
        drag.monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDragged, .leftMouseUp, .leftMouseDown, .keyDown]) { event in
            let (kind, key) = (event.type, event.type == .keyDown ? event.keyCode : 0)
            return MainActor.assumeIsolated { current?.take(kind, key) == true } ? nil : event
        }
        if window.tabs.count > 1 { drag.pullOut(at: point) } else { drag.loosen(at: point) }
    }

    private func take(_ kind: NSEvent.EventType, _ key: UInt16) -> Bool {
        switch kind {
        case .leftMouseDragged: move(to: NSEvent.mouseLocation)
        case .leftMouseUp: end()
        // The release went elsewhere.
        case .leftMouseDown: end(); return false
        // No shortcut acts on a tab that is on its way.
        default: if key == 53 { cancel() }
        }
        return true
    }

    /// The pointer is here now.
    func move(to point: NSPoint) {
        // A page can close its own tab.
        guard window.tabs.contains(tab) else { return end() }
        if let held {
            if let other = target(at: point) { return put(into: other, at: point) }
            window.window.setFrameOrigin(NSPoint(x: point.x - held.x, y: point.y - held.y))
        } else if window.tabs.count > 1, Self.isFar(point, from: window) {
            pullOut(at: point)
        } else {
            window.strip.pull(to: window.strip.position(onScreen: point))
        }
    }

    private static func isFar(_ point: NSPoint, from window: BrowserWindow) -> Bool { !window.tabZone.insetBy(dx: -out, dy: -out).contains(point) }

    /// A strip that the tab can go into: of the window that is seen at that point, if that is one of the same profile.
    private func target(at point: NSPoint) -> BrowserWindow? {
        let number = Self.windowBelow(point, window.window)
        guard let other = window.session.windows.first(where: { $0.window.windowNumber == number }), other !== window, other.profile === window.profile,
              !other.tabs.isEmpty, other.tabZone.insetBy(dx: -Self.into, dy: -Self.into).contains(point) else { return nil }
        return other
    }

    /// Into a window that is only its.
    private func pullOut(at point: NSPoint) {
        window.strip.release()
        if let spare = spares.popLast() {
            spare.receive(tab, from: window)
            unhide(spare)
            window = spare
        } else if let new = window.moveToNewWindow(tab, size: looseSize) {
            window = new
        }
        bringForward(window)
        loosen(at: point)
    }

    /// The window that has the tab follows the pointer from now on, with the tab under it where it was taken.
    private func loosen(at point: NSPoint) {
        window.strip.release()
        window.root?.showBars()
        window.root?.layoutSubtreeIfNeeded()
        let held = window.strip.spot(of: tab, at: grip) ?? NSPoint(x: window.window.frame.width / 2, y: window.window.frame.height - Look.header / 2)
        self.held = held
        window.window.setFrameOrigin(NSPoint(x: point.x - held.x, y: point.y - held.y))
    }

    /// The size of a new window. One that fills the screen could not be moved anywhere.
    private var looseSize: NSSize {
        let size = window.window.frame.size, room = window.window.screen?.visibleFrame.size ?? size
        return size.width > room.width * 0.9 && size.height > room.height * 0.9 ? NSSize(width: room.width * 0.75, height: room.height * 0.8) : size
    }

    private func put(into other: BrowserWindow, at point: NSPoint) {
        let source = window
        other.receive(tab, from: source)
        if source.tabs.isEmpty {
            (source.window.alphaValue, source.window.ignoresMouseEvents) = (0, true)
            spares.append(source)
        }
        (window, held) = (other, nil)
        bringForward(other)
        other.root?.showBars()
        other.root?.layoutSubtreeIfNeeded()
        other.strip.take(tab, grip: grip)
        other.strip.pull(to: other.strip.position(onScreen: point))
        Trail.add("tab put into a window")
    }

    private func unhide(_ window: BrowserWindow) { (window.window.alphaValue, window.window.ignoresMouseEvents) = (1, false) }
    private func bringForward(_ window: BrowserWindow) { if !Session.isCheck { window.window.makeKeyAndOrderFront(nil) } }

    /// The button was let go. The tab is where it is.
    func end() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        Self.current = nil
        window.strip.release()
        // One may have got another tab meanwhile, from a link that was opened elsewhere.
        for spare in spares { if spare.tabs.isEmpty { spare.window.close() } else { unhide(spare) } }
        spares = []
        window.session.remember(window.window)
    }

    /// Everything goes back to where it was.
    func cancel() {
        window.strip.release()
        // Unless a page has closed it in the meantime.
        if window.session.windows.contains(where: { $0 === home.window }) {
            if window !== home.window {
                let source = window
                home.window.receive(tab, from: source)
                spares.removeAll { $0 === home.window }
                if source.tabs.isEmpty { spares.append(source) }
                unhide(home.window)
                window = home.window
                bringForward(window)
            }
            window.move(tab, to: home.index)
            window.window.setFrame(home.frame, display: true)
        }
        end()
    }
}

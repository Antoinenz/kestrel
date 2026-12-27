import AppKit

/// Keys that belong to the browser are handled before the page sees them. Left alone, AppKit offers every
/// Command key to the focused web view first, which asks the page's process and only then tries the menu.
final class BrowserApplication: NSApplication {
    /// Only these menus go first. Pages may still handle copy, find and the rest themselves.
    /// The menus do the matching, because they know keyboards without Latin letters.
    var firstMenus: [NSMenu] = []
    /// A menu has closed since the last press that came here, so the press that closed it may not have.
    private var menuClosed = false

    override func finishLaunching() {
        super.finishLaunching()
        _ = NotificationCenter.default.addObserver(forName: NSMenu.didEndTrackingNotification, object: nil, queue: nil) { [weak self] _ in
            MainActor.assumeIsolated { self?.menuClosed = true }
        }
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, !event.modifierFlags.isDisjoint(with: [.command, .control]),
           firstMenus.contains(where: { $0.performKeyEquivalent(with: event) }) { return }
        super.sendEvent(event.type == .leftMouseDown || event.type == .rightMouseDown ? counted(event) : event)
    }
    /// The click that closes a menu never reaches the app, but macOS counts it. AppKit gives a click counted as the
    /// second of a double click to whatever had the one before, wherever the pointer is: the button of the menu just
    /// closed, which then opened again instead of what was clicked. So the first click after a menu is never a second.
    private func counted(_ event: NSEvent) -> NSEvent {
        defer { menuClosed = false }
        guard menuClosed, event.clickCount > 1 else { return event }
        return NSEvent.mouseEvent(with: event.type, location: event.locationInWindow, modifierFlags: event.modifierFlags,
                                  timestamp: event.timestamp, windowNumber: event.windowNumber, context: nil,
                                  eventNumber: event.eventNumber, clickCount: 1, pressure: event.pressure) ?? event
    }
    /// Every button, menu item and key of the app comes by here, and much that AppKit sends to itself, which would
    /// crowd out what was clicked in a report.
    override func sendAction(_ action: Selector, to target: Any?, from sender: Any?) -> Bool {
        if action != MenuAction.selector, sender is NSControl || sender is NSMenuItem { Trail.add(action: action) }
        return super.sendAction(action, to: target, from: sender)
    }
}

@main struct Main {
    static func main() {
        // The windows are remembered by the browser itself. With macOS's own way, the app would not start after a crash
        // until someone has answered whether to reopen the windows.
        UserDefaults.standard.register(defaults: ["ApplePersistenceIgnoreState": true, "NSQuitAlwaysKeepsWindows": false])
        let app = BrowserApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}

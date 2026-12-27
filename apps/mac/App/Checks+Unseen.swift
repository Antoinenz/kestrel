#if DEBUG
import AppKit

/// Checks run while somebody is using the Mac. Their windows lie under the wallpaper: nothing shows on the screen or
/// takes a click, pages are still drawn, and the window server still gives a picture of each window. Sheets, popovers
/// and menus go there too. CHECK_SHOW=1 leaves them on the screen, for the little that macOS only does where it can be seen.
extension Checks {
    static let isShown = ProcessInfo.processInfo.environment["CHECK_SHOW"] != nil
    private static let under = Int(CGWindowLevelForKey(.desktopWindow)) - 20
    private static var told: Set<Bool> = []

    /// Every window starts under the desktop, and stays there whatever level it is given later.
    static func keepOutOfSight() {
        guard !isShown else { return }
        typealias SetLevel = @convention(c) (NSWindow, Selector, Int) -> Void
        typealias Make = @convention(c) (Unmanaged<NSWindow>, Selector, NSRect, UInt, UInt, ObjCBool) -> Unmanaged<NSWindow>?
        let set = NSSelectorFromString("setLevel:"), make = NSSelectorFromString("initWithContentRect:styleMask:backing:defer:")
        let setMethod = class_getInstanceMethod(NSWindow.self, set)!, makeMethod = class_getInstanceMethod(NSWindow.self, make)!
        let setBefore = unsafeBitCast(method_getImplementation(setMethod), to: SetLevel.self)
        let makeBefore = unsafeBitCast(method_getImplementation(makeMethod), to: Make.self)
        let level = under
        let lower: @convention(block) (NSWindow, Int) -> Void = { window, _ in setBefore(window, set, level) }
        let made: @convention(block) (Unmanaged<NSWindow>, NSRect, UInt, UInt, ObjCBool) -> Unmanaged<NSWindow>? = { window, frame, style, backing, later in
            let new = makeBefore(window, make, frame, style, backing, later)
            if let new { setBefore(new.takeUnretainedValue(), set, level) }
            return new
        }
        method_setImplementation(setMethod, imp_implementationWithBlock(lower))
        method_setImplementation(makeMethod, imp_implementationWithBlock(made))
    }

    /// Fails the run if a window gets out after all. The cover macOS lays over an app it restricts, as for Screen Time,
    /// is not ours to move, and is only mentioned.
    func watchTheScreen() {
        guard !Self.isShown else { return }
        let timer = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                for (what, isCover) in Self.showing() where Self.told.insert(isCover).inserted {
                    if isCover { print("       macOS covers the app, as Screen Time does. It is left where it is:", what) }
                    else { self?.expect(false, "no window of the checks shows on the screen: \(what)") }
                }
            }
        }
        RunLoop.main.add(timer, forMode: .common)
    }
    private static func showing() -> [(what: String, isCover: Bool)] {
        let all = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
        let ours = all.filter { $0[kCGWindowOwnerPID as String] as? Int32 == getpid() && ($0[kCGWindowLayer as String] as? Int ?? 0) > under }
        return ours.map { one in
            let bounds = one[kCGWindowBounds as String] as? [String: Any] ?? [:], number = one[kCGWindowNumber as String] as? Int ?? 0
            let kind = NSApp.windows.first { $0.windowNumber == number }.map { "\(type(of: $0))" } ?? "a window the app does not list"
            return ("\(kind), \(bounds["Width"] ?? 0) × \(bounds["Height"] ?? 0)", kind.hasPrefix("NSLockoutUI"))
        }
    }
}
#endif

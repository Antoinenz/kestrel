import AppKit

/// ⌘Q has to be held down for a moment, because it is right beside ⌘W. The settings turn this off.
enum HoldToQuit {
    static let time = 0.8

    /// Says what to do, and returns once the keys are up. True if they were down long enough.
    static func isMeant(by press: NSEvent) -> Bool {
        let sign = HoldSign(over: NSApp.keyWindow ?? NSApp.mainWindow)
        sign.show()
        let isLong = !isLetGo(press, before: .now.addingTimeInterval(time))
        // Or the app that comes to the front next would get the same keys, and quit as well.
        while isLong, NSApp.isActive, !isLetGo(press, before: .now.addingTimeInterval(0.2)) {}
        sign.hide(after: isLong ? 0 : 0.9)
        return isLong
    }
    private static func isLetGo(_ press: NSEvent, before late: Date) -> Bool {
        while let next = NSApp.nextEvent(matching: [.keyDown, .keyUp, .flagsChanged], until: late, inMode: .eventTracking, dequeue: true) {
            if next.type == .keyUp && next.keyCode == press.keyCode || next.type == .flagsChanged && !next.modifierFlags.contains(.command) { return true }
        }
        return false
    }
}

/// `Hold ⌘Q to quit`, high on the screen, where the eyes are. Never takes the keyboard.
final class HoldSign: NSPanel {
    init(over window: NSWindow?) {
        let label = NSTextField(labelWithString: String(localized: "Hold ⌘Q to quit"))
        label.font = .systemFont(ofSize: 24, weight: .medium)
        label.textColor = .white
        label.alignment = .center
        let text = label.intrinsicContentSize
        let size = NSSize(width: max(text.width.rounded(.up) + 112, 340), height: 92)
        let screen = (window?.screen ?? NSScreen.main)?.frame ?? .zero
        // A little over a quarter of the way down.
        let at = NSPoint(x: (screen.midX - size.width / 2).rounded(), y: (screen.maxY - screen.height * 0.29 - size.height / 2).rounded())
        super.init(contentRect: NSRect(origin: at, size: size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        (isReleasedWhenClosed, isOpaque, backgroundColor, hasShadow, ignoresMouseEvents, level) = (false, false, .clear, false, true, .popUpMenu)
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        let back = NSView(frame: NSRect(origin: .zero, size: size))
        back.wantsLayer = true
        back.layer?.backgroundColor = NSColor(white: 0.08, alpha: 0.8).cgColor
        back.layer?.cornerRadius = 22
        label.frame = NSRect(x: 0, y: ((size.height - text.height) / 2).rounded(), width: size.width, height: text.height.rounded(.up))
        back.addSubview(label)
        contentView = back
    }

    func show() { orderFrontRegardless() }
    func hide(after time: Double) {
        DispatchQueue.main.asyncAfter(deadline: .now() + time) {
            NSAnimationContext.runAnimationGroup({
                $0.duration = 0.2
                self.animator().alphaValue = 0
            }, completionHandler: { MainActor.assumeIsolated { self.close() } })
        }
    }
}

import AppKit

extension NSView {
    /// Frames are written for left to right, and mirrored for languages that run the other way.
    func lay(_ view: NSView, _ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) {
        view.frame = NSRect(x: isMirrored ? bounds.width - x - width : x, y: y, width: max(0, width), height: height)
    }
    var isMirrored: Bool { userInterfaceLayoutDirection == .rightToLeft }
}

/// For empty places among the bars, the only ones the window is moved by. Left to itself, macOS moves it by everything in the
/// title bar that does not refuse, tabs too, and it decides that before a view hears of the click. Refusing takes more than
/// `mouseDownCanMoveWindow`: macOS asks for a rectangle, which only its own controls answer by themselves. So the root view and
/// the bars answer it for all that is in them (`holdsWindow`), and an empty place asks to move the window here.
enum WindowMove {
    static func start(_ window: NSWindow?, _ event: NSEvent) {
        #if DEBUG
        if Session.isCheck { count += 1; return }
        #endif
        if event.clickCount == 2 { window?.performZoom(nil) } else { window?.performDrag(with: event) }
    }
    #if DEBUG
    static var count = 0
    #endif
}

/// Tabs, then toolbar, then page. With the tabs at the side the toolbar comes first, or it holds them itself. The find bar, the suggestions and what
/// is said about a tab lie over the page, and so do all the bars while they are hidden and somebody needs them.
final class RootView: NSView {
    private let edge = SideEdge()
    /// How wide the tabs are at the side, or nothing when they are at the top.
    var side: CGFloat? { didSet { needsLayout = true; if (side == nil) != (oldValue == nil) { updateTrackingAreas() } } }
    /// The toolbar has the tabs in it, and lays them out.
    var isCompact = false { didSet { needsLayout = true } }
    /// The page has no corners of its own and reaches the edges of the window.
    var isSquare = false { didSet { needsLayout = true } }
    /// The window buttons are not there in full screen.
    var isFullScreen = false { didSet { needsLayout = true } }
    /// The row of bookmarks is there, below the toolbar.
    var showsMarks = false { didSet { marks.isHidden = !showsMarks; if showsMarks != oldValue { needsLayout = true } } }
    private let strip: TabStrip, bar: NSView, marks: NSView, content: PageArea, find: NSView, list: NSView
    init(strip: TabStrip, bar: NSView, marks: NSView, content: PageArea, find: NSView, list: NSView, card: NSView) {
        (self.strip, self.bar, self.marks, self.content, self.find, self.list) = (strip, bar, marks, content, find, list)
        super.init(frame: .zero)
        wantsLayer = true
        marks.isHidden = true
        for view in [content, find, column, shelf, strip, edge, marks, list, bar, card] { addSubview(view) }
        edge.onDrag = { [weak self] x in
            guard let self else { return }
            let width = (isMirrored ? bounds.width - x : x) - Look.gap
            // In between there would be room for no more than two letters.
            side = width < 90 ? TabStrip.narrow : min(max(width, 130), 400)
        }
        edge.onEnd = { [weak self] in if let side = self?.side { Settings.sideWidth = side } }
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }
    override var wantsUpdateLayer: Bool { true }
    override func updateLayer() { layer?.backgroundColor = Look.window.cgColor }
    override var mouseDownCanMoveWindow: Bool { false }
    @objc(_opaqueRectForWindowMoveWhenInTitlebar) func holdsWindow() -> NSRect { bounds }
    /// Around the bars. What was not wanted by the page or something over it ends up here, too, and does nothing.
    override func mouseDown(with event: NSEvent) {
        let at = convert(event.locationInWindow, from: nil), hit = superview.flatMap { hitTest($0.convert(event.locationInWindow, from: nil)) }
        guard at.y <= header, hit === self || hit === shelf || hit === column else { return }
        // Right above the tabs still means the tab.
        if !strip.press(near: event) { WindowMove.start(window, event) }
    }
    override func mouseDragged(with event: NSEvent) { strip.pull(event) }
    override func mouseUp(with event: NSEvent) { strip.release() }
    /// Clicks on an empty place, in the toolbar or an empty tab, end up here.
    var makeMenu: (() -> NSMenu)?
    override func menu(for event: NSEvent) -> NSMenu? { makeMenu?() }

    override func layout() {
        super.layout()
        let (row, gap, width) = (Look.row, Look.gap, bounds.width - Look.gap * 2)
        // Around the page.
        let rim = isSquare ? 0 : gap, buttons: CGFloat = isFullScreen ? 0 : 80
        // Bars that are hidden wait just outside, where they can still get the keyboard.
        let up = isAway ? -(header + Self.shade) : 0
        edge.isHidden = side == nil || isAway
        (content.isSquare, content.isWhole, content.hasNeighbour) = (isSquare || hidesBars, hidesBars, side != nil && !hidesBars)
        if hidesBars { content.frame = bounds }
        if side != nil {
            let side = sideWidth, height = bounds.height - header - gap, aside = isAway ? -(gap + side + gap + Self.shade) : 0
            lay(bar, gap + buttons, gap + up, width - buttons, row)
            lay(strip, gap + aside, header, side, height)
            if !hidesBars { lay(content, gap + side + gap, header, bounds.width - side - gap * 2 - rim, bounds.height - header - rim) }
            lay(edge, gap + side - 1, header, gap + 2, height)
            lay(column, aside, 0, gap + side + gap, bounds.height)
        } else {
            if isCompact { lay(bar, gap + buttons, gap + up, width - buttons, row) } else {
                lay(strip, gap, gap + up, width, row)
                lay(bar, gap, gap + row + gap + up, width, row)
            }
            if !hidesBars { lay(content, rim, header, bounds.width - rim * 2, bounds.height - header - rim) }
        }
        if showsMarks { lay(marks, gap, header - row - gap + up, width, row) }
        lay(shelf, 0, up, bounds.width, header)
        (shelf.isHidden, column.isHidden) = (!hidesBars, !hidesBars || side == nil)
        // The tabs in the toolbar and the suggestions follow it.
        bar.needsLayout = true
        lay(find, bounds.width - gap - 14 - FindBar.size.width, (isAway ? 0 : header) + 10, FindBar.size.width, FindBar.size.height)
        for button in buttonsOfWindow {
            guard let bar = button.superview else { continue }
            // In the middle of the first row. In full screen macOS shows them by itself.
            button.setFrameOrigin(NSPoint(x: button.frame.minX, y: bar.bounds.height - gap - row / 2 - button.frame.height / 2))
            // Not moved away, because AppKit puts them back. A click there belongs to the page once they are gone.
            button.alphaValue = isAway && !isFullScreen ? 0 : 1
            button.isHidden = isAway && !isFullScreen && !isFading
        }
    }
    private var header: CGFloat {
        (side == nil && !isCompact ? Look.header : Look.gap + Look.row + Look.gap) + (showsMarks ? Look.row + Look.gap : 0)
    }
    /// Where the tabs are, or would be if the bars were not hidden: a row at the top, or a column at the side.
    var tabZone: NSRect {
        guard side != nil else { return NSRect(x: 0, y: 0, width: bounds.width, height: Look.gap + Look.row + Look.gap) }
        let width = Look.gap + sideWidth + Look.gap
        return NSRect(x: isMirrored ? bounds.width - width : 0, y: 0, width: width, height: bounds.height)
    }
    /// Always some room for the page.
    private var sideWidth: CGFloat { side.map { min($0, max(TabStrip.narrow, bounds.width - Look.gap * 2 - 320)) } ?? 0 }
    private var buttonsOfWindow: [NSButton] { [.closeButton, .miniaturizeButton, .zoomButton].compactMap { window?.standardWindowButton($0) } }

    // MARK: Hiding the bars

    /// The page has the whole window. The bars come over it when the pointer goes to the edge or something is typed in them.
    var hidesBars = false {
        didSet {
            guard hidesBars != oldValue else { return }
            showsBars = false
            needsLayout = true
            updateTrackingAreas()
        }
    }
    private(set) var showsBars = false
    /// The window buttons are on their way out.
    private var isFading = false
    private var isAway: Bool { hidesBars && !showsBars }
    /// Behind them, while they are over the page.
    private let shelf = BarBack(), column = BarBack()
    /// As far as their shadow reaches.
    private static let shade: CGFloat = 14
    var isTyping: () -> Bool = { false }
    /// Something else needs them to stay.
    var isHeld: () -> Bool = { false }
    /// Where the pointer is in the window. The checks bring their own.
    lazy var pointer: () -> NSPoint? = { [weak self] in self?.window?.mouseLocationOutsideOfEventStream }
    /// Until they come, and while they are there.
    private var timer: Timer?
    private var unused: Double?
    /// Whoever only passes the edge does not want them, and whoever slips off them for a moment still does.
    static let patience = 0.1, grace = 0.35

    /// At once, for the keyboard. Only the picture of them slides.
    func showBars() {
        slide(true)
        watchBars()
    }
    private func slide(_ isIn: Bool) {
        guard hidesBars, isIn != showsBars else { return }
        let parts = [shelf, column, strip, bar, marks], old = parts.map { $0.layer?.presentation()?.frame ?? $0.frame }
        let lights = isFullScreen ? [] : buttonsOfWindow, before = lights.map { $0.isHidden ? 0 : $0.layer?.presentation()?.opacity ?? 1 }
        isFading = !isIn && window?.isVisible == true && Motion.amount != .none
        showsBars = isIn
        needsLayout = true
        layoutSubtreeIfNeeded()
        guard window?.isVisible == true, Motion.amount != .none else { return }
        func move(_ view: NSView, _ old: NSRect) {
            guard old.origin != view.frame.origin else { return }
            view.layer?.glide("position", from: NSValue(point: NSPoint(x: old.minX - view.frame.minX, y: old.minY - view.frame.minY)), to: NSValue(point: .zero))
        }
        if Motion.amount == .all {
            for (view, old) in zip(parts, old) where !view.isHidden { move(view, old) }
        } else if isIn { for view in parts { view.layer?.fade(from: 0) } }
        for (light, old) in zip(lights, before) { light.layer?.fade(from: old) }
        if isFading {
            DispatchQueue.main.asyncAfter(deadline: .now() + Motion.time) { [weak self] in
                self?.isFading = false
                self?.needsLayout = true
            }
        }
    }

    /// Looks whether they are still needed, for as long as they are there.
    func watchBars() {
        timer?.invalidate()
        (timer, unused) = (nil, nil)
        // The end of typing leads here again.
        guard showsBars, !isTyping() else { return }
        // Not while a menu is open, because timers rest then.
        timer = .scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.look() } }
        timer?.tolerance = 0.03
    }
    private func look() {
        let now = CACurrentMediaTime()
        if isNear || isHeld() { unused = nil } else if let unused, now - unused >= Self.grace {
            slide(false)
            watchBars()
        } else { unused = unused ?? now }
    }
    /// The pointer is at an edge the bars come from, or on them.
    private var isNear: Bool {
        guard let at = pointer().map({ convert($0, from: nil) }) else { return false }
        let x = isMirrored ? bounds.width - at.x : at.x
        guard x >= 0, x <= bounds.width, at.y <= bounds.height else { return false }
        // Above a window in full screen is only the menu bar.
        guard at.y >= 0 else { return isFullScreen }
        return at.y <= (showsBars ? header + 10 : Self.reach) || side != nil && x <= (showsBars ? sideWidth + Look.gap * 2 + 10 : Self.reach)
    }
    private static let reach: CGFloat = 3
    func pointerMoved() {
        guard isAway else { return }
        timer?.invalidate()
        timer = !isNear ? nil : .scheduledTimer(withTimeInterval: Self.patience, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { if let self, self.isNear { self.showBars() } }
        }
    }
    override func mouseEntered(with event: NSEvent) { pointerMoved() }
    override func mouseExited(with event: NSEvent) { pointerMoved() }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.filter { $0.owner === self }.forEach(removeTrackingArea)
        guard hidesBars else { return }
        // All of it, because a quick pointer goes past the edge into the menu bar.
        for area in [bounds, NSRect(x: 0, y: 0, width: bounds.width, height: Self.reach)]
            + (side == nil ? [] : [NSRect(x: isMirrored ? bounds.width - Self.reach : 0, y: 0, width: Self.reach, height: bounds.height)]) {
            addTrackingArea(NSTrackingArea(rect: area, options: [.mouseEnteredAndExited, .activeInActiveApp], owner: self))
        }
    }
}

/// What the bars lie on when they are over the page. Clicks go on to the root view.
private final class BarBack: NSView {
    init() {
        super.init(frame: .zero)
        wantsLayer = true
        shadow = NSShadow()
        layer?.shadowOpacity = 0.25
        layer?.shadowRadius = 6
    }
    required init?(coder: NSCoder) { fatalError() }
    override var wantsUpdateLayer: Bool { true }
    override func updateLayer() { layer?.backgroundColor = Look.window.cgColor }
    override var mouseDownCanMoveWindow: Bool { false }
    @objc(_opaqueRectForWindowMoveWhenInTitlebar) func holdsWindow() -> NSRect { bounds }
}

/// Between the tabs at the side and the page, to change how wide they are.
private final class SideEdge: NSView {
    /// Where the pointer is in the window's content.
    var onDrag: (CGFloat) -> Void = { _ in }
    var onEnd: () -> Void = {}
    override func resetCursorRects() { addCursorRect(bounds, cursor: .resizeLeftRight) }
    override func mouseDown(with event: NSEvent) {}
    override func mouseDragged(with event: NSEvent) { if let superview { onDrag(superview.convert(event.locationInWindow, from: nil).x) } }
    override func mouseUp(with event: NSEvent) { onEnd() }
}

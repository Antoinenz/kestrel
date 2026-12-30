import AppKit

/// Laid out as in Helium: back, forward, reload, the address with what belongs to the site, then what belongs to the
/// browser. Extensions, downloads if there are any, the profile, a new version if one is ready, and the menu.
final class Toolbar: NSView {
    private unowned let browser: BrowserWindow
    private var omnibox: Omnibox { browser.omnibox }
    private let box = AddressBox()
    private let back = HoldButton("arrow.backward", String(localized: "Back"))
    private let forward = HoldButton("arrow.forward", String(localized: "Forward"))
    private let reload = HoldButton("arrow.clockwise", String(localized: "Reload"))
    let site = IconButton("", "", size: 11)
    private let star = IconButton("star", String(localized: "Bookmark This Page"), size: 12)
    /// By extension. Kept while it runs, because its popup hangs on it.
    private var own: [(id: String, button: ExtensionButton)] = []
    private let extensions = IconButton("puzzlepiece.extension", String(localized: "Extensions"))
    let downloads = DownloadButton("arrow.down.circle", String(localized: "Downloads"))
    let profile = IconButton("person.crop.circle", String(localized: "Profile"))
    private let update = UpdateButton()
    let more = IconButton("", "")
    private var isLoading = false
    /// The tabs are in it, between the address and what belongs to the browser.
    var hasTabs = false { didSet { needsLayout = true } }

    init(browser: BrowserWindow) {
        self.browser = browser
        super.init(frame: .zero)
        box.field = omnibox.field
        for (button, action) in [(back, #selector(BrowserWindow.pageBack)), (forward, #selector(BrowserWindow.pageForward)),
                                 (reload, #selector(BrowserWindow.reloadOrStop)), (star, #selector(BrowserWindow.bookmarkPage))] {
            (button.target, button.action) = (browser, action)
        }
        back.makeMenu = { [weak browser] in browser?.travelMenu(isBack: true) ?? NSMenu() }
        forward.makeMenu = { [weak browser] in browser?.travelMenu(isBack: false) ?? NSMenu() }
        reload.makeMenu = { [weak browser] in browser?.reloadMenu() ?? NSMenu() }
        site.show(Look.sliders, String(localized: "About This Site"))
        site.opensMenu(browser, #selector(BrowserWindow.showSite))
        extensions.opensMenu(self, #selector(openExtensions))
        downloads.opensMenu(browser, #selector(BrowserWindow.showDownloads))
        profile.opensMenu(self, #selector(openProfile))
        more.show(Self.dots, String(localized: "Menu"))
        more.opensMenu(self, #selector(openMenu))
        (update.target, update.action) = (self, #selector(openUpdate))
        for view in [back, forward, reload, box, extensions, downloads, profile, update, more] { addSubview(view) }
        for view in [site, omnibox.sign, omnibox.site, omnibox.hint, omnibox.field, star] { box.addSubview(view) }
        // Their corners run along those of the field, which are 3 points further out.
        for button in [site, star] { button.layer?.cornerRadius = Look.corner - 3 }
        omnibox.site.onChange = { [weak self] in self?.needsLayout = true }
        omnibox.onChange = { [weak self] in self?.needsLayout = true }
        showDownloads()
        showUpdate()
        showExtensions()
        showProfile()
        followSettings()
    }
    required init?(coder: NSCoder) { fatalError() }

    // MARK: What it shows

    func update(for tab: Tab) {
        back.isEnabled = tab.canGoBack
        forward.isEnabled = tab.webView?.canGoForward ?? false
        reload.isEnabled = tab.url != nil
        showStar()
        if tab.isLoading != isLoading {
            isLoading = tab.isLoading
            reload.show(isLoading ? "xmark" : "arrow.clockwise", isLoading ? String(localized: "Stop") : String(localized: "Reload"))
        }
        needsLayout = true
    }
    func showStar() {
        let isMarked = browser.isBookmarked
        star.show(isMarked ? "star.fill" : "star", isMarked ? String(localized: "Remove Bookmark") : String(localized: "Bookmark This Page"))
        star.contentTintColor = isMarked ? .controlAccentColor : nil
    }
    func showExtensions() {
        guard let all = browser.profile.extensions else { return }
        let shown = browser.profile.shownExtensions.filter { $0.isInToolbar && (all.running[$0.id] != nil || all.restarting.contains($0.id)) }
        for old in own where !shown.contains(where: { $0.id == old.id }) { old.button.removeFromSuperview() }
        own = shown.map { one in
            let button = own.first { $0.id == one.id }?.button ?? {
                let new = ExtensionButton("", "")
                (new.target, new.action, new.identifier) = (self, #selector(useExtension), .init(one.id))
                new.makeMenu = { [weak self] in self?.browser.menu(forExtension: one.id) }
                addSubview(new)
                return new
            }()
            guard !all.restarting.contains(one.id) else {
                (button.badge, button.isEnabled) = ("", false)
                return (one.id, button)
            }
            let action = all.running[one.id]?.action(for: browser.selected)
            button.show(all.icon(one, for: browser.selected), action?.label.isEmpty == false ? action!.label : one.name)
            button.badge = action?.badgeText ?? ""
            button.isEnabled = action?.isEnabled ?? true
            return (one.id, button)
        }
        needsLayout = true
    }
    func button(for id: String) -> NSView { [own.first { $0.id == id }?.button, extensions].compactMap(\.self).first { !$0.isHidden && !missing.contains($0) } ?? more }
    @objc private func useExtension(_ sender: NSButton) {
        guard let id = sender.identifier?.rawValue, let button = sender as? ExtensionButton else { return }
        // A second click closes the popup. The press has often closed it already, as any click beside it does.
        if browser.profile.extensions?.closePopup(of: id, since: button.pressed) == true { return }
        browser.profile.extensions?.running[id]?.performAction(for: browser.selected)
    }
    func showDownloads() {
        let all = browser.session.downloads
        // Also while its list is open, which hangs on it.
        let isHidden = all.items.isEmpty && browser.downloadsPanel == nil
        if downloads.isHidden != isHidden { (downloads.isHidden, needsLayout) = (isHidden, true) }
        (downloads.isRunning, downloads.progress) = (all.isRunning, all.fraction)
        // The ring is the circle while there is one.
        downloads.show(all.isRunning ? "arrow.down" : "arrow.down.circle", String(localized: "Downloads"))
        downloads.contentTintColor = all.hasNews ? .controlAccentColor : nil
    }
    /// What a panel can hang on: the button, or the menu's if there is no room for it.
    func anchor(_ button: NSView) -> NSView { !button.isHidden && !missing.contains(button) ? button : more }
    func showProfile() {
        let all = browser.session.profiles
        if browser.profile.id == nil { profile.show("hand.raised.circle", String(localized: "Private Window")) }
        else if let info = all[browser.profile.id] { profile.show(all.picture(info, 20), info.name) }
        else { profile.show("person.crop.circle", String(localized: "Profile")) }
    }
    func showUpdate() {
        update.isHidden = browser.session.updater?.ready == nil
        needsLayout = true
    }
    func followSettings() {
        extensions.isHidden = !Settings.showsExtensions
        profile.isHidden = !Settings.showsProfile
        needsLayout = true
    }

    // MARK: Menus

    @objc private func openExtensions() { extensions.open(browser.extensionsMenu()) }
    @objc private func openProfile() { profile.open(browser.profileMenu()) }
    @objc private func openMenu() { more.open(browser.menu()) }
    @objc private func openUpdate() {
        guard let release = browser.session.updater?.ready?.release else { return }
        let menu = NSMenu()
        menu.autoenablesItems = false
        let title = menu.addItem(withTitle: String(localized: "Version \(release.version) Is Ready"), action: nil, keyEquivalent: "")
        title.subtitle = String(localized: "Installs when you quit")
        title.isEnabled = false
        menu.addItem(.separator())
        menu.addItem(withTitle: String(localized: "Relaunch Now"), action: #selector(AppDelegate.relaunchToUpdate), keyEquivalent: "")
        menu.addItem(withTitle: String(localized: "What’s New"), action: #selector(AppDelegate.showNews), keyEquivalent: "")
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: update.menuY), in: update)
    }

    /// Three dots, one above the other.
    private static let dots: NSImage = {
        let image = NSImage(size: NSSize(width: 14, height: 14), flipped: false) { _ in
            NSColor.black.setFill()
            for y in [1.7, 7, 12.3] { NSBezierPath(ovalIn: NSRect(x: 7 - 1.4, y: y - 1.4, width: 2.8, height: 2.8)).fill() }
            return true
        }
        image.isTemplate = true
        return image
    }()

    // MARK: Layout

    /// Buttons there is no room for.
    private var missing: [NSView] = []
    /// The least room for the address and the tabs together.
    private static let least: CGFloat = 260

    override var isFlipped: Bool { true }
    /// The tabs lie below, so that the address can grow over them.
    override func hitTest(_ point: NSPoint) -> NSView? {
        let hit = super.hitTest(point)
        return hit === self && hasTabs && browser.strip.frame.contains(point) ? nil : hit
    }
    override var mouseDownCanMoveWindow: Bool { false }
    @objc(_opaqueRectForWindowMoveWhenInTitlebar) func holdsWindow() -> NSRect { bounds }
    override func mouseDown(with event: NSEvent) { WindowMove.start(window, event) }

    override func layout() {
        super.layout()
        let (row, step) = (Look.row, Look.row + 2)
        let trailing = ([more, update, profile, downloads, extensions] + own.reversed().map(\.button)).filter { !$0.isHidden }
        func width(_ view: NSView) -> CGFloat { view === update ? update.intrinsicContentSize.width + 20 : row }
        // Beside the tabs there may be too little room for all buttons. Those go first that can be reached in another way.
        missing = []
        if hasTabs {
            var room = bounds.width - step * 3 - 6 - trailing.reduce(0) { $0 + width($1) + 2 }
            for view in own.reversed().map(\.button) + (forward.isEnabled ? [] : [forward]) + [extensions, profile, forward] where room < Self.least {
                guard !view.isHidden, !missing.contains(view) else { continue }
                missing.append(view)
                room += step
            }
        }
        var start: CGFloat = 0
        for button in [back, forward, reload] {
            let isMissing = missing.contains(button)
            lay(button, start, 0, isMissing ? 0 : row, row)
            if !isMissing { start += step }
        }
        start += 4
        // From the end towards the address, which takes what is left.
        var end = bounds.width
        for view in trailing {
            let width = missing.contains(view) ? 0 : width(view)
            lay(view, end - width, 0, width, row)
            if width > 0 { end -= width + 2 }
        }
        end -= 2
        if hasTabs {
            let room = end - start, address = min(350, max(Self.least / 2, room * 0.38)).rounded(), tabs = start + address + 5
            browser.strip.frame = NSRect(x: frame.minX + (isMirrored ? bounds.width - end : tabs), y: frame.minY, width: max(0, end - tabs), height: row)
            // The suggestions need more, and get it from the tabs, which stay where they are.
            let wide = omnibox.list.isHidden ? address : max(address, min(room, 640))
            lay(box, start, 0, wide, row)
            browser.strip.covered = max(0, wide - address - 5)
        } else { lay(box, start, 0, end - start, row) }

        // The list is one piece with the field and has no ring, so there is none while it is open.
        box.hasRing = omnibox.isEditing && omnibox.list.isHidden && (window?.isKeyWindow == true || Session.isCheck)
        // Only pages have a site and can be bookmarked. While typing, what Return would do is in the place of the site.
        let isPage = browser.selected?.url != nil
        site.isHidden = !isPage || omnibox.isTyping
        omnibox.sign.isHidden = !site.isHidden
        star.isHidden = !isPage || !Settings.showsStar
        // Where the text pointer is depends on which buttons there are.
        box.window?.invalidateCursorRects(for: box)
        let label = omnibox.site, from: CGFloat = 30, to = box.bounds.width - (star.isHidden ? 10 : 30)
        let h = omnibox.field.intrinsicContentSize.height
        box.lay(site, 3, 3, row - 6, row - 6)
        box.lay(omnibox.sign, 8, (row - 16) / 2, 16, 16)
        box.lay(star, box.bounds.width - row + 3, 3, row - 6, row - 6)
        box.lay(label, from + 2, 0, label.width, row)
        box.lay(omnibox.field, from + label.width, ((row - h) / 2).rounded(), to - from - label.width, h)
        // Right behind the text, if there is room for some of it.
        let hint = omnibox.hint, text = (omnibox.field.stringValue as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 13)]).width.rounded(.up)
        let behind = omnibox.field.frame.width - text - 10
        hint.isHidden = hint.stringValue.isEmpty || behind < 40 || isMirrored
        if !hint.isHidden { box.lay(hint, from + label.width + text + 6, omnibox.field.frame.minY, min(behind, hint.intrinsicContentSize.width.rounded(.up) + 6), h) }
        // The suggestions hang down from the address, over the page.
        omnibox.list.frame = NSRect(x: frame.minX + box.frame.minX, y: frame.minY, width: box.frame.width, height: omnibox.list.frame.height)
    }
}

/// What the address and its buttons lie on. All of it leads to the text, not only the line in the middle.
final class AddressBox: NSView {
    weak var field: AddressField?
    var hasRing = false { didSet { if hasRing != oldValue { needsDisplay = true } } }
    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = Look.corner
    }
    required init?(coder: NSCoder) { fatalError() }
    override var wantsUpdateLayer: Bool { true }
    override func updateLayer() {
        layer?.backgroundColor = Look.fill.cgColor
        layer?.borderColor = NSColor.controlAccentColor.cgColor
        layer?.borderWidth = hasRing ? 2 : 0
    }
    override var mouseDownCanMoveWindow: Bool { false }
    override func mouseDown(with event: NSEvent) {
        guard let field else { return }
        // In a text that is being typed, this places the insertion point.
        if let editor = field.currentEditor() { editor.mouseDown(with: event) } else { field.mouseDown(with: event) }
    }
    /// Where the pointer is one for typing: between the buttons at both ends.
    var typingArea: NSRect {
        var (from, to) = (bounds.minX, bounds.maxX)
        for button in subviews where button is NSButton && !button.isHidden {
            if button.frame.midX < bounds.midX { from = max(from, button.frame.maxX) } else { to = min(to, button.frame.minX) }
        }
        return NSRect(x: from, y: bounds.minY, width: max(0, to - from), height: bounds.height)
    }
    override func resetCursorRects() { addCursorRect(typingArea, cursor: .iBeam) }
}

/// A word in the accent colour, so it is noticed once and not in the way after that.
private final class UpdateButton: NSButton {
    init() {
        super.init(frame: .zero)
        isBordered = false
        attributedTitle = NSAttributedString(string: String(localized: "Update"), attributes: [.font: NSFont.systemFont(ofSize: 12, weight: .medium), .foregroundColor: NSColor.controlAccentColor])
        toolTip = String(localized: "A new version is ready")
        wantsLayer = true
        layer?.cornerRadius = Look.corner
    }
    required init?(coder: NSCoder) { fatalError() }
    override func draw(_ dirtyRect: NSRect) {
        NSColor.controlAccentColor.withAlphaComponent(isHighlighted ? 0.25 : 0.14).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: Look.corner, yRadius: Look.corner).fill()
        super.draw(dirtyRect)
    }
}

extension NSView {
    /// Where to pop up a menu below this so that a little room is left. AppKit puts the first item there, and the menu
    /// itself begins 5 points above it.
    var menuY: CGFloat {
        let below = Look.menuGap + 5
        return isFlipped ? bounds.maxY + below : -below
    }
}

extension NSPopover {
    /// Below the button with a little room. AppKit keeps the arrow at the edge of the view that it is given, whatever
    /// part of it is asked for, so it gets one that is larger than the button and lets every click through.
    func hang(from button: NSView) {
        guard let root = button.window?.contentView else { return }
        let perch = Perch(frame: root.convert(button.bounds, from: button).insetBy(dx: 0, dy: -Look.menuGap))
        // It stays with its button when the window changes size.
        perch.autoresizingMask = [perch.frame.midX > root.bounds.midX ? .minXMargin : .maxXMargin, root.isFlipped ? .maxYMargin : .minYMargin]
        root.addSubview(perch)
        perch.leaves(with: self)
        show(relativeTo: perch.bounds, of: perch, preferredEdge: perch.isFlipped ? .maxY : .minY)
    }
}

private final class Perch: NSView {
    private var watch: (any NSObjectProtocol)?
    override var isFlipped: Bool { superview?.isFlipped ?? false }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    func leaves(with popover: NSPopover) {
        watch = NotificationCenter.default.addObserver(forName: NSPopover.didCloseNotification, object: popover, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                if let watch = self.watch { NotificationCenter.default.removeObserver(watch) }
                self.removeFromSuperview()
            }
        }
    }
}

/// A borderless symbol that gets a rounded background under the pointer.
class IconButton: NSButton {
    /// The one the pointer is over. A button is not always told that the pointer has left: not while a menu is open, or
    /// when the button moves away from under it. So only one can look hovered, and it looks again.
    private(set) static weak var under: IconButton?
    private var hovered = false { didSet { if hovered != oldValue { needsDisplay = true } } }
    /// Menus other than those of buttons, and leaving the app.
    private static let watches: Void = {
        for name in [NSMenu.didEndTrackingNotification, NSApplication.didResignActiveNotification] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { under?.look() }
            }
        }
    }()
    /// Its menu is open.
    var isOpen = false { didSet { needsDisplay = true } }
    /// When its panel closed, if it has one instead of a menu. Seconds since the Mac started.
    var closed: TimeInterval?
    private let size: CGFloat
    private var isForMenu = false
    /// What was clicked to close its menu.
    var instead: IconButton?
    /// When the mouse button went down on it, while the click is being dealt with. Seconds since the Mac started.
    private(set) var pressed: TimeInterval = .infinity
    init(_ symbol: String, _ name: String, size: CGFloat = 13) {
        self.size = size
        super.init(frame: .zero)
        if !symbol.isEmpty { show(symbol, name) }
        title = ""
        isBordered = false
        wantsLayer = true
        layer?.cornerRadius = size < 12 ? 5 : Look.corner
        _ = Self.watches
    }
    required init?(coder: NSCoder) { fatalError() }
    func show(_ symbol: String, _ name: String) { show(Look.symbol(symbol, name, size: size), name) }
    func show(_ image: NSImage?, _ name: String) {
        self.image = image
        toolTip = name
        setAccessibilityLabel(name)
    }
    /// Opens when pressed, like every menu on the Mac.
    func opensMenu(_ target: AnyObject, _ action: Selector) {
        (self.target, self.action, isForMenu) = (target, action, true)
        setAccessibilityRole(.menuButton)
    }
    /// Below the button, on the side where there is room.
    func open(_ menu: NSMenu) {
        let end = isMirrored ? 0 : bounds.width - menu.size.width
        let start = isMirrored ? bounds.width - menu.size.width : 0
        let isLate = (superview.map { $0.convert(frame, to: nil).midX } ?? 0) > (window?.frame.width ?? 0) / 2
        Self.under?.hovered = false
        isOpen = true
        NotificationCenter.default.addObserver(self, selector: #selector(menuGoing), name: Self.going, object: menu)
        menu.popUp(positioning: nil, at: NSPoint(x: isLate != isMirrored ? end : start, y: menuY), in: self)
        NotificationCenter.default.removeObserver(self, name: Self.going, object: menu)
        rest()
        if let next = instead { Task { next.press(at: ProcessInfo.processInfo.systemUptime) } }
        instead = nil
    }
    /// A menu only says that it has closed once it has faded, and until then the button would still look pressed. This
    /// comes as it starts to go. AppKit does not list it, so what follows the menu stays in case it goes away.
    private static let going = Notification.Name("NSMenuWillEndTrackingNotification")
    @objc func menuGoing(_ note: Notification) {
        // Ending it without the fade, below, says this once more.
        guard instead == nil else { return }
        instead = clickedInstead()
        rest()
        // The other menu can't open before this one has gone, and fading takes a quarter of a second.
        if instead != nil { (note.object as? NSMenu)?.cancelTrackingWithoutAnimation() }
    }
    /// The button of another menu, if a click on it is what closes this one. The click goes no further by itself.
    func clickedInstead() -> IconButton? {
        guard isClicking(), let at = pointer(), let other = window?.contentView?.superview?.hitTest(at) as? IconButton,
              other !== self, other.isForMenu, other.isEnabled else { return nil }
        return other
    }
    /// Whether the mouse button has just gone down. The checks bring their own.
    lazy var isClicking: () -> Bool = { NSEvent.pressedMouseButtons & 1 != 0 || NSApp.currentEvent?.type == .leftMouseDown }
    /// What a click on the button of a menu does.
    private func press(at time: TimeInterval) {
        pressed = time
        _ = sendAction(action, to: target)
        pressed = .infinity
    }
    private func rest() {
        highlight(false)
        (isOpen, hovered) = (false, false)
    }
    override var mouseDownCanMoveWindow: Bool { false }
    /// One that is grey would hand the click on to the bar below, and that moves the window. A menu opens at once, not
    /// through the button's own tracking, which would keep it pressed until the menu is gone.
    override func mouseDown(with event: NSEvent) {
        guard isEnabled else { return }
        if isForMenu { return press(at: event.timestamp) }
        pressed = event.timestamp
        super.mouseDown(with: event)
        pressed = .infinity
    }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeInActiveApp], owner: self))
        look()
    }
    override func viewDidHide() {
        super.viewDidHide()
        hovered = false
    }
    /// Where the pointer is in the window. The checks bring their own.
    lazy var pointer: () -> NSPoint? = { [weak self] in self?.window?.mouseLocationOutsideOfEventStream }
    /// Stops looking hovered if the pointer is elsewhere.
    func look() {
        if hovered, !(pointer().map { bounds.contains(convert($0, from: nil)) } ?? false) { hovered = false }
    }
    /// Grey while another window is in front, like the window buttons.
    override func viewWillMove(toWindow new: NSWindow?) {
        super.viewWillMove(toWindow: new)
        for name in [NSWindow.didBecomeMainNotification, NSWindow.didResignMainNotification] {
            NotificationCenter.default.removeObserver(self, name: name, object: nil)
            if let new { NotificationCenter.default.addObserver(self, selector: #selector(followWindow), name: name, object: new) }
        }
    }
    override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); followWindow() }
    /// Menus have buttons too, but are never the main window. In checks every window is behind another one.
    @objc private func followWindow() { alphaValue = window?.canBecomeMain == true && window?.isMainWindow == false && !Session.isCheck ? 0.45 : 1 }
    override func mouseEntered(with event: NSEvent) {
        if Self.under !== self { Self.under?.hovered = false }
        (Self.under, hovered) = (self, true)
    }
    override func mouseExited(with event: NSEvent) { hovered = false }
    /// Whether the background of a button under the pointer is drawn.
    var isLit: Bool { hovered }
    override func draw(_ dirtyRect: NSRect) {
        let isPressed = isOpen || isHighlighted
        if hovered || isPressed, isEnabled {
            NSColor.labelColor.withAlphaComponent(isPressed ? 0.18 : 0.09).setFill()
            NSBezierPath(roundedRect: bounds, xRadius: layer?.cornerRadius ?? 0, yRadius: layer?.cornerRadius ?? 0).fill()
        }
        super.draw(dirtyRect)
    }
}

/// The button of the downloads, with a ring around the arrow that fills as they arrive. While it is not known how much
/// there is to come, a part of the ring goes round.
final class DownloadButton: IconButton {
    var progress: Double? { didSet { if progress != oldValue { showRing() } } }
    var isRunning = false { didSet { if isRunning != oldValue { showRing() } } }
    private let track = CAShapeLayer(), ring = CAShapeLayer()
    private static let side: CGFloat = 22

    private func showRing() {
        guard isRunning, let layer else {
            ring.removeAllAnimations()
            return [track, ring].forEach { $0.removeFromSuperlayer() }
        }
        if ring.superlayer == nil {
            let circle = CGMutablePath(), middle = CGPoint(x: Self.side / 2, y: Self.side / 2)
            // From the top, the way a clock goes.
            let top = isFlipped ? -CGFloat.pi / 2 : CGFloat.pi / 2
            circle.addArc(center: middle, radius: Self.side / 2 - 1, startAngle: top, endAngle: top + (isFlipped ? 2 : -2) * .pi, clockwise: !isFlipped)
            for one in [track, ring] {
                (one.path, one.fillColor, one.lineWidth, one.lineCap) = (circle, nil, 1.75, .round)
                layer.addSublayer(one)
            }
        }
        for one in [track, ring] { one.frame = CGRect(x: (bounds.width - Self.side) / 2, y: (bounds.height - Self.side) / 2, width: Self.side, height: Self.side) }
        effectiveAppearance.performAsCurrentDrawingAppearance {
            track.strokeColor = NSColor.labelColor.withAlphaComponent(0.14).cgColor
            ring.strokeColor = NSColor.controlAccentColor.cgColor
        }
        ring.strokeEnd = progress.map { max(0.03, $0) } ?? 0.25
        if progress != nil {
            ring.removeAnimation(forKey: "turn")
        } else if ring.animation(forKey: "turn") == nil, Motion.amount == .all {
            let turn = CABasicAnimation(keyPath: "transform.rotation.z")
            (turn.fromValue, turn.toValue, turn.duration, turn.repeatCount) = (0, (isFlipped ? 2 : -2) * Double.pi, 0.9, .infinity)
            // Stays when the window is hidden and shown again.
            turn.isRemovedOnCompletion = false
            ring.add(turn, forKey: "turn")
        }
    }
    override func layout() { super.layout(); showRing() }
    override func viewDidChangeEffectiveAppearance() { super.viewDidChangeEffectiveAppearance(); showRing() }
}

/// The button of an extension, with the few letters it may show, such as how much was blocked.
final class ExtensionButton: IconButton {
    var badge = "" { didSet { if badge != oldValue { needsDisplay = true } } }
    var makeMenu: (() -> NSMenu?)?
    override func menu(for event: NSEvent) -> NSMenu? { makeMenu?() }
    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard !badge.isEmpty else { return }
        let text = NSAttributedString(string: String(badge.prefix(4)), attributes: [.font: NSFont.systemFont(ofSize: 8, weight: .semibold), .foregroundColor: NSColor.white])
        let size = text.size(), width = max(12, size.width + 6)
        let box = NSRect(x: min(bounds.width - width, bounds.midX), y: isFlipped ? bounds.height - 12 : 0, width: width, height: 12)
        NSColor(white: 0.35, alpha: 1).setFill()
        NSBezierPath(roundedRect: box, xRadius: 4, yRadius: 4).fill()
        text.draw(at: NSPoint(x: box.midX - size.width / 2, y: box.midY - size.height / 2))
    }
}

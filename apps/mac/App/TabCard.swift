import AppKit
import BrowserCore

/// What a tab is and what it costs, shown while the pointer rests on it. Lies over the page like the list of suggestions, so it
/// needs no window. Nothing is made or measured until then.
final class TabCard: NSView {
    let title = NSTextField(wrappingLabelWithString: ""), address = NSTextField(wrappingLabelWithString: ""), facts = NSTextField(labelWithString: "")
    /// The tab it is about, from when the pointer comes to it.
    private(set) weak var tab: Tab?
    private weak var item: NSView?
    private var isBeside = false
    /// Before it shows, while it does, and before it goes.
    private var timer: Timer?
    private var isLeaving = false
    let meter = Meter()
    /// How the page looks, above the words.
    let view = NSView()
    /// `coming` keeps the place free, so that nothing jumps when the picture is there.
    private enum Preview { case none, coming, here, failed }
    private var preview = Preview.none
    static let size: CGFloat = 280, patience = 0.45
    private static let edge: CGFloat = 10, rim: CGFloat = 5

    init() {
        super.init(frame: .zero)
        isHidden = true
        wantsLayer = true
        layer?.cornerRadius = Look.corner
        layer?.borderWidth = 1
        shadow = NSShadow()
        layer?.shadowOpacity = 0.2
        layer?.shadowRadius = 12
        title.font = .systemFont(ofSize: 13, weight: .medium)
        for label in [title, address] {
            label.maximumNumberOfLines = 2
            label.cell?.truncatesLastVisibleLine = true
            label.isSelectable = false
        }
        // Addresses have no spaces to break at.
        address.lineBreakMode = .byCharWrapping
        facts.lineBreakMode = .byTruncatingTail
        for label in [address, facts] { (label.font, label.textColor) = (.systemFont(ofSize: 11), .secondaryLabelColor) }
        for label in [title, address, facts] { addSubview(label) }
        view.wantsLayer = true
        view.layer?.cornerRadius = Look.corner - Self.rim
        view.layer?.masksToBounds = true
        view.layer?.contentsGravity = .resizeAspectFill
        view.setAccessibilityElement(false)
        addSubview(view)
        meter.tabs = { [weak self] in (self?.window?.delegate as? BrowserWindow)?.tabs ?? [] }
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }
    override var wantsUpdateLayer: Bool { true }
    override func updateLayer() {
        layer?.backgroundColor = Look.fill.cgColor
        // At the top it lies over the address field, which has the same colour.
        layer?.borderColor = NSColor.labelColor.withAlphaComponent(0.12).cgColor
    }
    /// The pointer only counts in the window that is in use.
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        for name in [NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification] {
            NotificationCenter.default.removeObserver(self, name: name, object: nil)
            if let window { NotificationCenter.default.addObserver(self, selector: #selector(windowTurned), name: name, object: window) }
        }
        windowTurned()
    }
    @objc private func windowTurned() { meter.isRunning = window?.isKeyWindow == true }
    /// Never in the way of a click.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// The pointer moved to this tab, or to none of them.
    func point(at tab: Tab?, _ item: NSView?, isBeside: Bool) {
        guard let tab, let item else {
            if isHidden { return hide() }
            // Between two tabs there is a gap.
            guard !isLeaving else { return }
            isLeaving = true
            timer?.invalidate()
            timer = .scheduledTimer(withTimeInterval: 0.1, repeats: false) { [weak self] _ in MainActor.assumeIsolated { self?.hide() } }
            return
        }
        timer?.invalidate()
        let isOther = tab !== self.tab
        (self.tab, self.item, self.isBeside, isLeaving) = (tab, item, isBeside, false)
        if isOther { clear() }
        // While the user still waits for the card. A page only has to paint once the pointer rests.
        look(at: tab, mayTake: false)
        // From one tab to the next there is no more waiting.
        if isHidden { timer = .scheduledTimer(withTimeInterval: Self.patience, repeats: false) { [weak self] _ in MainActor.assumeIsolated { self?.appear() } } } else { appear() }
    }
    func hide() {
        timer?.invalidate()
        (timer, tab, isLeaving) = (nil, nil, false)
        clear()
        isHidden = true
    }

    private func appear() {
        let isNew = isHidden
        isHidden = false
        update()
        if isNew, !isHidden, Motion.amount != .none { layer?.fade(from: 0) }
        timer = .scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.update() } }
        timer?.tolerance = 0.2
    }

    /// Brings up the picture that was taken when the user left the tab, or takes one of a page that nobody has seen yet.
    /// Never wakes a page, and nobody waits for it. The page in front needs none.
    private func look(at tab: Tab, mayTake: Bool = true) {
        guard preview == .none, tab.url != nil, tab.trouble == nil, tab !== tab.owner?.selected else { return }
        let width = Int(Self.size - Self.rim * 2)
        let canTake = tab.webView != nil && tab.isReady && !tab.isLoading
        let make: () async -> CGImage?
        if let picture = tab.picture, !picture.isEarly || !canTake {
            if let small = picture.knownSmall { return show(small) }
            make = { await picture.small(width: width * 2) }
        } else {
            guard mayTake, canTake, let owner = tab.owner else { return }
            make = { await owner.look(at: tab, width: width) }
        }
        preview = .coming
        Task { [weak self, weak tab] in
            let made = await make()
            guard let self, let tab, tab === self.tab, preview == .coming else { return }
            if let made { show(made) } else { preview = .failed }
            guard !isHidden else { return }
            update()
            if made != nil, Motion.amount != .none { view.layer?.fade(from: 0) }
        }
    }
    private func clear() {
        preview = .none
        view.layer?.contents = nil
    }
    private func show(_ image: CGImage) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        preview = .here
        view.layer?.contents = image
        CATransaction.commit()
    }

    private func update() {
        guard let tab, let item, let superview, item.window != nil else { return hide() }
        look(at: tab)
        (title.stringValue, address.stringValue) = (tab.title, tab.url.map(Self.site) ?? "")
        facts.stringValue = describe(tab)
        // Below the tab, or beside it when the tabs are at the side.
        let at = superview.convert(item.bounds, from: item), room = superview.bounds, width = min(Self.size, room.width - Look.gap * 2)
        var y = Self.edge - 1
        view.isHidden = preview == .none || preview == .failed
        if !view.isHidden {
            // As the page is in the window, or its upper part if that is tall.
            let inner = width - Self.rim * 2, page = tab.owner?.area.bounds.size ?? .zero, height = (inner * min(0.65, page.height / max(1, page.width))).rounded()
            view.frame = NSRect(x: Self.rim, y: Self.rim, width: inner, height: height)
            if let image = view.layer?.contents, CFGetTypeID(image as CFTypeRef) == CGImage.typeID {
                let image = image as! CGImage, shown = height / inner * CGFloat(image.width) / CGFloat(max(1, image.height))
                view.layer?.contentsRect = CGRect(x: 0, y: 0, width: 1, height: min(1, shown))
            }
            y = view.frame.maxY + Self.edge - 3
        }
        for label in [title, address, facts] {
            label.isHidden = label.stringValue.isEmpty
            guard !label.isHidden else { continue }
            let height = label.sizeThatFits(NSSize(width: width - Self.edge * 2 + 4, height: 200)).height.rounded(.up)
            // Labels keep a little room at both ends.
            label.frame = NSRect(x: Self.edge - 2, y: y, width: width - Self.edge * 2 + 4, height: height)
            y += height + 3
        }
        y += Self.edge - 4
        let x = isBeside ? isMirrored ? at.minX - 6 - width : at.maxX + 6 : isMirrored ? at.maxX - width : at.minX
        let top = isBeside ? at.minY : at.maxY + 4
        frame = NSRect(x: min(max(x, Look.gap), room.maxX - width - Look.gap).rounded(), y: max(Look.gap, min(top, room.maxY - y - Look.gap)).rounded(), width: width, height: y)
    }

    /// Only the name of the site, with its port if it has one. An address without a site, such as of a file, is shown as it is.
    private static func site(_ url: URL) -> String {
        let shown = showAddress(address: url.absoluteString, isShort: true)
        guard shown.host.length > 0 else { return shown.text }
        return String((shown.text as NSString).substring(from: Int(shown.host.start)).prefix { !"/?#".contains($0) })
    }

    /// One line, only with what there is to say.
    private func describe(_ tab: Tab) -> String {
        if tab.isAsleep { return String(localized: "Asleep") }
        guard tab.webView != nil else { return "" }
        var facts: [String] = []
        if tab.saved != nil { facts.append(String(localized: "Waking up")) } else if tab.isLoading { facts.append(String(localized: "Loading…")) }
        switch tab.sound {
        case .none: break
        case .playing: facts.append(String(localized: "Playing sound"))
        case .muted: facts.append(String(localized: "Muted"))
        }
        let megabytes = tab.megabytes
        if megabytes > 0 {
            let memory = (Int64(megabytes) * 1_048_576).formatted(.byteCount(style: .memory))
            facts.append(tab.sharesProcess ? String(localized: "\(memory), shared with other tabs of this site") : memory)
        }
        if let load = meter.load(tab) { facts.append(String(localized: "\(load.formatted(.percent.precision(.fractionLength(0)))) CPU")) }
        return facts.joined(separator: " · ")
    }
}

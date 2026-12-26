import WebKit

/// Holds pages. The top one is seen; a page put at the bottom is hidden by it but still counts as visible,
/// so WebKit paints it. That is how a page wakes, or is photographed, without the user seeing it.
final class PageArea: NSView {
    private let cover = NSView()
    private var shown: Picture?
    private let link = LinkPreview()
    /// Without corners of its own, for a page that reaches the edges of the window. Those cut it where they curve.
    var isSquare = false { didSet { if isSquare != oldValue { dress() } } }
    /// It has the whole window, so there is nothing to draw a line against.
    var isWhole = false { didSet { if isWhole != oldValue { dress() } } }
    /// The line, where a square page meets the browser. One all around would be cut off at the window's corners.
    private let rule = CALayer()
    /// The tabs are beside it.
    var hasNeighbour = false { didSet { if hasNeighbour != oldValue { needsLayout = true } } }
    let line = LoadLine()
    var onTouch: (() -> Void)?

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.masksToBounds = true
        cover.wantsLayer = true
        cover.layer?.contentsGravity = .topLeft
        cover.layer?.isOpaque = true
        // Over the pages, but under a picture, which looks as if the page were there.
        addSubview(line)
        line.layer?.zPosition = 1
        cover.layer?.zPosition = 2
        rule.zPosition = 3
        layer?.addSublayer(rule)
        followSettings()
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }
    override var wantsUpdateLayer: Bool { true }
    override func updateLayer() {
        layer?.backgroundColor = Look.window.cgColor
        layer?.borderColor = Look.hairline.cgColor
        still { rule.borderColor = Look.hairline.cgColor }
    }
    private func still(_ change: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        change()
        CATransaction.commit()
    }

    private func dress() {
        still {
            layer?.borderWidth = Settings.showsOutline && !isSquare ? 1 : 0
            (rule.borderWidth, rule.isHidden) = (1, !Settings.showsOutline || !isSquare || isWhole)
        }
        if #available(macOS 27, *) {
            // The page has its own, for its scrollbars.
            for view in [self] + subviews + subviews.compactMap({ ($0 as? PageHolder)?.page }) { view.invalidateCornerConfiguration() }
        }
        round()
    }
    private func round() {
        var radius: CGFloat = 0
        if !isSquare {
            // That of the window less the gap, before macOS 27 can say it.
            radius = if #available(macOS 26, *) { 13 } else { Look.corner }
            if #available(macOS 27, *), let all = effectiveCornerRadii { radius = max(all.topLeft, all.topRight, all.bottomLeft, all.bottomRight) }
        }
        still { layer?.cornerRadius = radius }
    }

    /// The curve of the window's corners goes on inside. All four are alike, because a layer has only one radius that
    /// costs nothing.
    @available(macOS 27, *) override var cornerConfiguration: NSViewCornerConfiguration? { Self.corners(isSquare: isSquare) }
    /// Square ones only follow the window, where they are in its corners. That keeps WebKit's scrollbars out of the curve.
    @available(macOS 27, *) static func corners(isSquare: Bool) -> NSViewCornerConfiguration { .corners(radius: .containerConcentric(isSquare ? 0 : Look.corner)) }
    @available(macOS 27, *) override func viewDidChangeEffectiveCornerRadii() {
        super.viewDidChangeEffectiveCornerRadii()
        round()
    }

    private func place(_ view: NSView, _ where_: NSWindow.OrderingMode) {
        // It would be torn out of the full screen.
        if (view as? PageView)?.isAway == true { return }
        // A page that has left took no holder with it.
        for case let holder as PageHolder in subviews where !holder.hasPage { holder.removeFromSuperview() }
        var placed = view
        if let page = view as? PageView {
            if page.superview !== page.holder {
                page.holder.frame = bounds
                (page.frame, page.autoresizingMask) = (page.holder.bounds, [.width, .height])
                page.holder.addSubview(page)
                page.holder.page = page
            }
            placed = page.holder
        }
        placed.frame = bounds
        placed.autoresizingMask = [.width, .height]
        addSubview(placed, positioned: where_, relativeTo: nil)
        if #available(macOS 27, *) { (view as? PageView)?.invalidateCornerConfiguration() }
    }
    /// Whether the page is in it, seen or not.
    private func holds(_ page: NSView) -> Bool { page.superview === self || (page.superview as? PageHolder)?.superview === self }

    func followSettings() {
        dress()
        if !Settings.showsLinks { showLink(nil) }
    }

    /// Where the link under the pointer leads.
    func showLink(_ url: URL?) {
        guard let url, Settings.showsLinks else { return link.removeFromSuperview() }
        link.label.stringValue = url.absoluteString
        if link.superview == nil { addSubview(link, positioned: .above, relativeTo: nil) }
        needsLayout = true
    }
    /// Set by the checks, because the real pointer is the user's.
    var pointer: () -> NSPoint? = { nil }
    override func layout() {
        super.layout()
        lay(line, 0, 0, bounds.width, 3)
        // Only the sides that are seen: the others lie just outside.
        still { rule.frame = CGRect(x: hasNeighbour && !isMirrored ? 0 : -1, y: 0, width: bounds.width + (hasNeighbour ? 1 : 2), height: bounds.height + 1) }
        guard link.superview === self else { return }
        // In the corner, so the page's own curve is that of the preview too. In the other one if the link itself is there.
        let size = link.size, width = min(size.width, bounds.width * 0.6).rounded(.up), top = bounds.height - size.height
        let at = pointer() ?? window.map { convert($0.mouseLocationOutsideOfEventStream, from: nil) } ?? .zero
        link.isAtEnd = at.y > top - 12 && (isMirrored ? bounds.width - at.x : at.x) < width + 12
        lay(link, link.isAtEnd ? bounds.width - width : 0, top, width, size.height)
    }

    /// Everything happens in one go, so no frame in between can be empty.
    func show(_ page: NSView?, cover picture: Picture?) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        link.removeFromSuperview()
        line.follow(page as? WKWebView)
        if let page { place(page, .above) }
        if let picture {
            cover.layer?.contentsScale = window?.backingScaleFactor ?? 2
            if shown !== picture { cover.layer?.contents = picture.contents }
            shown = picture
            place(cover, .above)
        } else { uncover() }
        CATransaction.commit()
    }
    func uncover() {
        shown = nil
        cover.removeFromSuperview()
        cover.layer?.contents = nil
    }
    func hideBehind(_ page: NSView) { if !holds(page) { place(page, .below) } }

    // The picture swallows clicks, because the page below may not have the same thing in that place yet.
    override func hitTest(_ point: NSPoint) -> NSView? {
        let hit = super.hitTest(point)
        return hit === cover ? self : hit
    }
    override func mouseDown(with event: NSEvent) { onTouch?() }
    override func scrollWheel(with event: NSEvent) { onTouch?() }
}

/// Holds one page, and WebKit's inspector when that is docked to it. WebKit puts the inspector where the coordinates start
/// and the page after it, which is below the page only where they count from the bottom. So this view is not flipped, unlike
/// the area. Each page has one of its own, so that its inspector goes and comes with it.
final class PageHolder: NSView {
    fileprivate(set) weak var page: PageView?
    fileprivate var hasPage: Bool { page.map { $0.superview === self || $0.isAway } ?? false }
}

/// Lies in a lower corner of the page. Never in the way of the pointer.
private final class LinkPreview: NSView {
    let label = NSTextField(labelWithString: "")
    var isAtEnd = false { didSet { if isAtEnd != oldValue { needsDisplay = true } } }
    init() {
        super.init(frame: .zero)
        label.font = .systemFont(ofSize: 11)
        label.lineBreakMode = .byTruncatingMiddle
        wantsLayer = true
        layer?.cornerRadius = Look.corner
        layer?.borderWidth = 1
        addSubview(label)
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }
    override var wantsUpdateLayer: Bool { true }
    override func updateLayer() {
        layer?.backgroundColor = Look.fill.cgColor
        layer?.borderColor = Look.hairline.cgColor
        // Only the corner that points into the page.
        layer?.maskedCorners = isAtEnd != isMirrored ? .layerMinXMinYCorner : .layerMaxXMinYCorner
    }
    /// The text keeps clear of the curve. It is measured here, because a label that may be cut asks for too little.
    var size: NSSize {
        let text = (label.stringValue as NSString).size(withAttributes: [.font: label.font!])
        return NSSize(width: text.width + 5 + 22, height: label.intrinsicContentSize.height + 8)
    }
    override func layout() {
        super.layout()
        let height = label.intrinsicContentSize.height
        lay(label, isAtEnd ? 10 : 12, ((bounds.height - height) / 2).rounded(), bounds.width - 22, height)
    }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

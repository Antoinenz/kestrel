import AppKit
import WebKit

/// Lies over the page while the user chooses what to take, and while a long page is put together. The page knows nothing of it, and
/// it is never in the picture, because WebKit only draws the page.
final class ScreenshotPicker: NSView {
    var onCancel: () -> Void = {}, onKind: (Screenshot.Kind) -> Void = { _ in }
    /// For an area, the box as it is seen, and the part of the page it is, in its own pixels, if it goes beyond what is seen.
    var onTake: (Screenshot.Kind, NSRect?, CGRect?) -> Void = { _, _, _ in }
    var canPick: (Screenshot.Kind) -> Bool = { _ in true }
    /// A PDF can't be asked how far it goes.
    var canScroll = true
    private(set) var kind: Screenshot.Kind?
    /// The element under the pointer.
    private var pointed: NSRect?
    /// The chosen area: on the page, which scrolls under it, or on the view.
    private var chosen: (rect: NSRect, isOnPage: Bool)?
    /// The page as far as it can be scrolled, all in points: the part of the view that shows it, how far it is scrolled,
    /// and all there is of it. Unknown until the page has answered.
    struct Reach: Equatable { var seen: NSRect, at: NSPoint, all: NSRect }
    private(set) var reach: Reach?
    /// Where to the page is on its way.
    private var target: NSPoint?
    /// What will be taken, as it lies on the view.
    var box: NSRect? {
        guard kind == .area else { return pointed }
        guard let chosen else { return nil }
        guard chosen.isOnPage, let reach else { return chosen.rect }
        return chosen.rect.offsetBy(dx: reach.seen.minX - reach.at.x, dy: reach.seen.minY - reach.at.y)
    }
    private weak var area: NSView?
    private let page: WKWebView
    private let shade = CAShapeLayer(), frameLine = CAShapeLayer(), knobs = CAShapeLayer(), picture = CALayer()
    private let bar = ScreenshotBar(), size = ScreenshotLabel()
    /// The side or the whole of the box that the pointer has hold of, and where both were then.
    private var pull: (grip: Grip, from: NSPoint, rect: NSRect, isOnPage: Bool)?
    private var pointer = NSPoint.zero
    private var roll: Timer?
    private var asked: Task<Void, Never>?
    /// The last question about the page that has not been asked yet. The pointer moves faster than pages answer.
    private var next: String?
    private var watch: NSObjectProtocol?

    init?(over area: NSView, page: WKWebView) {
        guard let root = area.superview else { return nil }
        (self.area, self.page) = (area, page)
        super.init(frame: area.frame)
        wantsLayer = true
        layer?.masksToBounds = true
        layer?.cornerRadius = area.layer?.cornerRadius ?? 0
        picture.contentsGravity = .resizeAspectFill
        shade.fillRule = .evenOdd
        for one in [picture, shade, frameLine, knobs] {
            one.actions = ["path": NSNull(), "contents": NSNull(), "bounds": NSNull(), "position": NSNull(), "frame": NSNull(), "fillColor": NSNull(), "strokeColor": NSNull()]
            layer?.addSublayer(one)
        }
        (frameLine.fillColor, frameLine.lineWidth, knobs.lineWidth) = (nil, 2, 1.5)
        addSubview(size)
        addSubview(bar)
        size.isHidden = true
        bar.onKind = { [weak self] in self?.onKind($0) }
        bar.onTake = { [weak self] in self?.take() }
        bar.onCancel = { [weak self] in self?.onCancel() }
        root.addSubview(self, positioned: .above, relativeTo: area)
        area.postsFrameChangedNotifications = true
        watch = NotificationCenter.default.addObserver(forName: NSView.frameDidChangeNotification, object: area, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.follow() } }
        ignorePointer(true)
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel(String(localized: "Screenshot"))
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    func leave() {
        asked?.cancel()
        stopRolling()
        watch.map(NotificationCenter.default.removeObserver)
        watch = nil
        ignorePointer(false)
        removeFromSuperview()
    }
    /// WebKit follows the pointer even below other views. Without this, links would light up and change the pointer's shape.
    private func ignorePointer(_ ignores: Bool) {
        if page.responds(to: Selector(("_setIgnoresNonWheelEvents:"))) { page.setValue(ignores, forKey: "ignoresNonWheelEvents") }
    }
    private func follow() {
        guard let area, frame != area.frame else { return }
        frame = area.frame
        if kind == .area, let chosen {
            if !chosen.isOnPage { self.chosen = (Self.fit(chosen.rect, in: bounds), false) }
            if canScroll { ask("hold()") }
        }
        if kind == .element { ask("box()") }
        needsLayout = true
    }

    // MARK: Choosing

    func pick(_ kind: Screenshot.Kind) {
        self.kind = kind
        asked?.cancel()
        stopRolling()
        (asked, next, pointed, pull, reach, target) = (nil, nil, nil, nil, nil, nil)
        // Something to start from. A drag beside it draws another one.
        chosen = kind == .area ? (bounds.insetBy(dx: bounds.width * 0.2, dy: bounds.height * 0.2).whole, false) : nil
        bar.show(kind, can: canPick, kind == .area ? String(localized: "Drag to select. Scroll for more.") : String(localized: "Click an element. ↑ selects its parent, ↓ goes back."))
        window?.invalidateCursorRects(for: self)
        needsLayout = true
        if kind == .area, canScroll { ask("hold()") }
        // The element that is under the pointer already.
        if kind == .element, let window, !Session.isCheck { point(at: convert(window.mouseLocationOutsideOfEventStream, from: nil)) }
    }
    private func take() {
        guard let kind, let box, box.width >= 1, box.height >= 1 else { return NSSound.beep() }
        guard kind == .area else { return onTake(kind, nil, nil) }
        // What is seen whole is taken as it is seen. More than that is put together from the page.
        var more: CGRect?
        if let chosen, chosen.isOnPage, let reach, !reach.seen.insetBy(dx: -1, dy: -1).contains(box) {
            more = chosen.rect.applying(CGAffineTransform(scaleX: 1 / page.pageZoom, y: 1 / page.pageZoom))
        }
        onTake(kind, box, more)
    }

    /// Scrolls the page under an area, by so many points.
    func scroll(by way: CGSize) {
        guard let reach else { return }
        let from = target ?? reach.at
        let to = NSPoint(x: min(max(from.x + way.width, reach.all.minX), max(reach.all.minX, reach.all.maxX - reach.seen.width)),
                         y: min(max(from.y + way.height, reach.all.minY), max(reach.all.minY, reach.all.maxY - reach.seen.height)))
        guard to != from else { return }
        target = to
        ask("to(\(to.x / page.pageZoom), \(to.y / page.pageZoom))")
    }
    /// The page has said how far it goes and where it is.
    private func reached(_ numbers: [CGFloat]) {
        let points = numbers.map { $0 * page.pageZoom }, isFirst = reach == nil
        let new = Reach(seen: NSRect(x: points[4], y: points[5], width: points[6], height: points[7]), at: NSPoint(x: points[8], y: points[9]),
                        all: NSRect(x: points[0], y: points[1], width: points[2], height: points[3]))
        reach = new
        // The box that was there while waiting stays where it is seen, and now belongs to the page.
        if isFirst, let chosen, !chosen.isOnPage, new.seen.insetBy(dx: -1, dy: -1).contains(chosen.rect) {
            self.chosen = (chosen.rect.offsetBy(dx: new.at.x - new.seen.minX, dy: new.at.y - new.seen.minY).whole, true)
        }
        stretch()
        needsLayout = true
    }

    /// While it works. Nothing can be chosen any more.
    func say(_ text: String, _ share: Double? = nil) {
        // A single part is done before anyone could read it.
        guard picture.contents != nil || kind != nil else { return }
        (kind, pointed, chosen, pull) = (nil, nil, nil, nil)
        stopRolling()
        bar.say(text, share)
        window?.invalidateCursorRects(for: self)
        needsLayout = true
    }
    /// Hides that the page scrolls.
    func cover(with image: CGImage) {
        picture.contents = image
        needsLayout = true
        if window?.firstResponder !== self { window?.makeFirstResponder(self) }
    }

    func point(at point: NSPoint) {
        guard bounds.contains(point), !bar.frame.contains(point) else { return }
        ask("at(\(point.x / page.pageZoom), \(point.y / page.pageZoom))")
    }
    private func ask(_ question: String) {
        next = question
        guard asked == nil else { return }
        asked = Task { [weak self, page] in
            while let question = self?.next, !Task.isCancelled {
                self?.next = nil
                // Another page may have come in between.
                var at = await ScreenshotPage.ask(page, question)
                if at == nil, await ScreenshotPage.install(in: page) { at = await ScreenshotPage.ask(page, question) }
                guard !Task.isCancelled, let self else { return }
                if next == nil { target = nil }
                if kind == .area, let at, at.count == 10 { reached(at) }
                guard kind == .element else { continue }
                let zoom = page.pageZoom
                pointed = at.flatMap { $0.count == 4 ? NSRect(x: $0[0] * zoom, y: $0[1] * zoom, width: $0[2] * zoom, height: $0[3] * zoom).whole : nil }
                needsLayout = true
            }
            if !Task.isCancelled { self?.asked = nil }
        }
    }

    // MARK: Drawing

    override func layout() {
        super.layout()
        let (blue, dark) = (NSColor.controlAccentColor, NSColor.black)
        for one in [picture, shade, frameLine, knobs] { one.frame = bounds }
        let box = box, hole = CGMutablePath(), shown = box?.intersection(bounds)
        hole.addRect(bounds)
        if let box = shown, !box.isNull { hole.addRect(box) }
        shade.path = hole
        shade.fillColor = dark.withAlphaComponent(kind == .element ? 0.2 : 0.4).cgColor
        // On the inside, so that all of it can be seen at the edge of the page.
        frameLine.path = shown.flatMap { $0.width < 2 || $0.height < 2 ? nil : CGPath(rect: $0.insetBy(dx: 1, dy: 1), transform: nil) }
        frameLine.strokeColor = blue.cgColor
        let dots = CGMutablePath()
        if kind == .area, let box { for grip in Grip.edges { dots.addEllipse(in: NSRect(origin: grip.place(in: box), size: .zero).insetBy(dx: -5, dy: -5)) } }
        knobs.path = dots
        (knobs.fillColor, knobs.strokeColor) = (NSColor.white.cgColor, blue.cgColor)

        let need = bar.need(in: bounds.width - 24)
        bar.frame = NSRect(x: ((bounds.width - need.width) / 2).rounded(), y: bounds.height - need.height - 16, width: need.width, height: need.height)
        size.isHidden = box == nil || kind == nil
        if let box {
            size.stringValue = "\(Int(box.width)) × \(Int(box.height))"
            let s = size.need, above = box.minY - s.height - 6
            // Above it, or inside where there is no room.
            size.frame = NSRect(x: min(max(box.midX - s.width / 2, 6), bounds.width - s.width - 6).rounded(), y: min(above >= 6 ? above : max(box.minY, 0) + 8, bounds.height - s.height - 6), width: s.width, height: s.height)
        }
    }
    override func viewDidChangeEffectiveAppearance() { super.viewDidChangeEffectiveAppearance(); needsLayout = true }

    // MARK: The pointer and the keyboard

    /// Which sides of the box move: -1 is the left or upper one, 1 the other, 0 neither.
    struct Grip: Equatable {
        var x = 0, y = 0
        var moves = false
        static let edges = [-1, 0, 1].flatMap { x in [-1, 0, 1].map { Grip(x: x, y: $0) } }.filter { $0 != Grip() }
        func place(in box: NSRect) -> NSPoint { NSPoint(x: box.midX + CGFloat(x) * box.width / 2, y: box.midY + CGFloat(y) * box.height / 2) }
    }
    static let least: CGFloat = 8
    /// How close to the edge of what scrolls the pointer makes more of the page come.
    static let edge: CGFloat = 32

    private func grip(at point: NSPoint) -> Grip? {
        guard let box else { return nil }
        // The corners first, because in a small box everything is close.
        let near = Grip.edges.sorted { abs($0.x) + abs($0.y) > abs($1.x) + abs($1.y) }
        if let knob = near.first(where: { hypot($0.place(in: box).x - point.x, $0.place(in: box).y - point.y) <= 10 }) { return knob }
        let out = box.insetBy(dx: -5, dy: -5), inside = box.insetBy(dx: 5, dy: 5)
        guard out.contains(point) else { return nil }
        if inside.contains(point) { return Grip(moves: true) }
        return Grip(x: point.x < inside.minX ? -1 : point.x > inside.maxX ? 1 : 0, y: point.y < inside.minY ? -1 : point.y > inside.maxY ? 1 : 0)
    }
    static func fit(_ box: NSRect, in room: NSRect) -> NSRect {
        let w = min(box.width, room.width), h = min(box.height, room.height)
        return NSRect(x: min(max(box.minX, room.minX), room.maxX - w), y: min(max(box.minY, room.minY), room.maxY - h), width: w, height: h).whole
    }
    /// The box after its grip has moved this far. Pulled over its other side, it turns over.
    static func drag(_ box: NSRect, _ grip: Grip, by way: CGSize, in room: NSRect) -> NSRect {
        if grip.moves { return fit(box.offsetBy(dx: way.width, dy: way.height), in: room) }
        func side(_ low: CGFloat, _ high: CGFloat, _ which: Int, _ way: CGFloat, _ from: CGFloat, _ most: CGFloat) -> (CGFloat, CGFloat) {
            guard which != 0 else { return (low, high) }
            let still = which < 0 ? high : low, moved = min(max((which < 0 ? low : high) + way, from), most)
            if abs(moved - still) >= least { return (min(still, moved), max(still, moved)) }
            // There is always room on one side.
            return still + least <= most && (moved >= still || still < from + least) ? (still, still + least) : (still - least, still)
        }
        let x = side(box.minX, box.maxX, grip.x, way.width, room.minX, room.maxX), y = side(box.minY, box.maxY, grip.y, way.height, room.minY, room.maxY)
        return NSRect(x: x.0, y: y.0, width: x.1 - x.0, height: y.1 - y.0).whole
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseMoved, .activeInKeyWindow, .inVisibleRect], owner: self))
    }
    override func resetCursorRects() { addCursorRect(bounds, cursor: kind == nil ? .arrow : .crosshair) }
    override func mouseMoved(with event: NSEvent) {
        let at = convert(event.locationInWindow, from: nil)
        switch kind {
        case _ where bar.frame.contains(at): NSCursor.arrow.set()
        case .element: point(at: at)
        case .area: cursor(for: grip(at: at)).set()
        default: break
        }
    }
    private func cursor(for grip: Grip?) -> NSCursor {
        guard let grip else { return .crosshair }
        if grip.moves { return .openHand }
        let place: NSCursor.FrameResizePosition = switch (grip.x, grip.y) {
        case (-1, -1): .topLeft
        case (0, -1): .top
        case (1, -1): .topRight
        case (-1, 0): .left
        case (1, 0): .right
        case (-1, 1): .bottomLeft
        case (0, 1): .bottom
        default: .bottomRight
        }
        return .frameResize(position: place, directions: .all)
    }
    /// A point of the view, measured where the chosen area is.
    private func measured(_ point: NSPoint, onPage: Bool) -> NSPoint {
        guard onPage, let reach else { return point }
        return NSPoint(x: point.x - reach.seen.minX + reach.at.x, y: point.y - reach.seen.minY + reach.at.y)
    }
    override func mouseDown(with event: NSEvent) {
        let at = convert(event.locationInWindow, from: nil)
        guard kind == .area else { return }
        pointer = at
        if let grip = grip(at: at), let chosen {
            pull = (grip, measured(at, onPage: chosen.isOnPage), chosen.rect, chosen.isOnPage)
        } else {
            // A new one belongs to what it starts on: the page, or what stays where it is beside what scrolls.
            let onPage = reach?.seen.contains(at) == true, from = measured(at, onPage: onPage)
            pull = (Grip(x: 1, y: 1), from, NSRect(origin: from, size: .zero), onPage)
        }
        if pull?.grip.moves == true { NSCursor.closedHand.set() }
    }
    override func mouseDragged(with event: NSEvent) {
        guard kind == .area, pull != nil else { return }
        pointer = convert(event.locationInWindow, from: nil)
        stretch()
        if speed() == .zero { stopRolling() } else if roll == nil {
            let timer = Timer(timeInterval: 1 / 60, repeats: true) { [weak self] _ in MainActor.assumeIsolated { if let self { self.scroll(by: self.speed()) } } }
            RunLoop.main.add(timer, forMode: .common)
            roll = timer
        }
    }
    private func stretch() {
        guard kind == .area, let pull else { return }
        let now = measured(pointer, onPage: pull.isOnPage), way = CGSize(width: now.x - pull.from.x, height: now.y - pull.from.y)
        // A click beside the box is not yet another box.
        if pull.rect.isEmpty, hypot(way.width, way.height) < 4 { return }
        chosen = (Self.drag(pull.rect, pull.grip, by: way, in: pull.isOnPage ? reach?.all ?? bounds : bounds), pull.isOnPage)
        needsLayout = true
    }
    /// While a side is pulled to the edge of what scrolls, more of the page comes, faster further out.
    private func speed() -> CGSize {
        guard pull?.isOnPage == true, let seen = reach?.seen else { return .zero }
        func push(_ at: CGFloat, _ from: CGFloat, _ to: CGFloat) -> CGFloat { (min(at - from - Self.edge, 0) + max(at - to + Self.edge, 0)) / 2 }
        return CGSize(width: push(pointer.x, seen.minX, seen.maxX), height: push(pointer.y, seen.minY, seen.maxY))
    }
    private func stopRolling() {
        roll?.invalidate()
        roll = nil
    }
    override func mouseUp(with event: NSEvent) {
        if kind == .area {
            pull = nil
            stopRolling()
            mouseMoved(with: event)
        } else if kind == .element { take() }
    }
    override func rightMouseDown(with event: NSEvent) {}
    override func menu(for event: NSEvent) -> NSMenu? { nil }
    /// The page can still be scrolled to what is wanted. Under an area it keeps still and is scrolled from here, so that
    /// the area stays where it is on the page and can be larger than what is seen.
    override func scrollWheel(with event: NSEvent) {
        guard kind != nil else { return }
        if kind == .area, reach != nil {
            let line: CGFloat = event.hasPreciseScrollingDeltas ? 1 : 16
            pointer = convert(event.locationInWindow, from: nil)
            scroll(by: CGSize(width: -event.scrollingDeltaX * line, height: -event.scrollingDeltaY * line))
        } else {
            page.scrollWheel(with: event)
            if kind == .element { point(at: convert(event.locationInWindow, from: nil)) }
        }
    }

    override func cancelOperation(_ sender: Any?) { onCancel() }
    override func keyDown(with event: NSEvent) {
        let far: CGFloat = event.modifierFlags.contains(.shift) ? 10 : 1, resizes = event.modifierFlags.contains(.option)
        let way: CGSize? = switch event.specialKey {
        case .leftArrow: CGSize(width: -far, height: 0)
        case .rightArrow: CGSize(width: far, height: 0)
        case .upArrow: CGSize(width: 0, height: -far)
        case .downArrow: CGSize(width: 0, height: far)
        default: nil
        }
        switch (event.specialKey, kind) {
        case _ where event.keyCode == 53: onCancel()
        case (.carriageReturn, _?), (.enter, _?): take()
        case (.upArrow, .element): ask("wider()")
        case (.downArrow, .element): ask("narrower()")
        case (.pageUp, .area): scroll(by: CGSize(width: 0, height: -(reach?.seen.height ?? 0) * 0.9))
        case (.pageDown, .area): scroll(by: CGSize(width: 0, height: (reach?.seen.height ?? 0) * 0.9))
        case (.home, .area): scroll(by: CGSize(width: 0, height: -(reach?.all.height ?? 0)))
        case (.end, .area): scroll(by: CGSize(width: 0, height: reach?.all.height ?? 0))
        case (_, .area):
            guard let way, let chosen else { return }
            let new = Self.drag(chosen.rect, resizes ? Grip(x: 1, y: 1) : Grip(moves: true), by: way, in: chosen.isOnPage ? reach?.all ?? bounds : bounds)
            self.chosen = (new, chosen.isOnPage)
            // The side that moved stays in view.
            if chosen.isOnPage, let reach {
                let view = NSRect(origin: reach.at, size: reach.seen.size)
                scroll(by: CGSize(width: way.width > 0 ? max(new.maxX - view.maxX, 0) : way.width < 0 ? min(new.minX - view.minX, 0) : 0,
                                  height: way.height > 0 ? max(new.maxY - view.maxY, 0) : way.height < 0 ? min(new.minY - view.minY, 0) : 0))
            }
            needsLayout = true
        // Keys never reach the page below, nor make a sound.
        default: break
        }
    }
}

/// White on dark, whatever the page looks like.
private final class ScreenshotLabel: NSTextField {
    init() {
        super.init(frame: .zero)
        (isEditable, isSelectable, isBordered, drawsBackground, alignment) = (false, false, false, false, .center)
        font = .monospacedDigitSystemFont(ofSize: 11, weight: .medium)
        textColor = .white
        // Width before height in every language.
        baseWritingDirection = .leftToRight
        wantsLayer = true
        layer?.cornerRadius = 5
        layer?.backgroundColor = NSColor.black.withAlphaComponent(0.7).cgColor
    }
    required init?(coder: NSCoder) { fatalError() }
    var need: NSSize { NSSize(width: intrinsicContentSize.width.rounded(.up) + 10, height: intrinsicContentSize.height.rounded(.up) + 2) }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

/// Four kinds of screenshots, what to do, and the buttons. Also says how far it is.
private final class ScreenshotBar: NSView {
    var onKind: (Screenshot.Kind) -> Void = { _ in }, onTake: () -> Void = {}, onCancel: () -> Void = {}
    private let kinds = [Screenshot.Kind.visible, .page, .element, .area].map { kind in
        let button = IconButton(kind.symbol, kind.title)
        (button.tag, button.title, button.font, button.imagePosition, button.imageHugsTitle) = (kind.rawValue, kind.title, .systemFont(ofSize: 12), .imageLeading, true)
        return button
    }
    private let hint = NSTextField(labelWithString: ""), line = NSProgressIndicator()
    private let save = NSButton(title: String(localized: "Save"), target: nil, action: nil), cancel = NSButton(title: String(localized: "Cancel"), target: nil, action: nil)
    private var isWorking = false

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 12
        layer?.borderWidth = 1
        shadow = NSShadow()
        layer?.shadowOpacity = 0.25
        layer?.shadowRadius = 12
        for button in kinds { (button.target, button.action) = (self, #selector(choose)) }
        (save.target, save.action, cancel.target, cancel.action) = (self, #selector(take), self, #selector(leave))
        save.bezelColor = .controlAccentColor
        hint.font = .systemFont(ofSize: 12)
        hint.textColor = .secondaryLabelColor
        hint.lineBreakMode = .byTruncatingTail
        (line.isIndeterminate, line.maxValue, line.controlSize, line.isHidden) = (false, 1, .small, true)
        for view in kinds + [hint, line, save, cancel] { addSubview(view) }
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }
    override var wantsUpdateLayer: Bool { true }
    override func updateLayer() {
        layer?.backgroundColor = Look.window.cgColor
        layer?.borderColor = Look.hairline.cgColor
    }
    // Clicks between the buttons are not for the page.
    override func mouseDown(with event: NSEvent) {}
    override func mouseUp(with event: NSEvent) {}

    func show(_ kind: Screenshot.Kind, can: (Screenshot.Kind) -> Bool, _ text: String) {
        for button in kinds {
            let one = Screenshot.Kind(rawValue: button.tag)!
            (button.isEnabled, button.contentTintColor) = (can(one), one == kind ? .controlAccentColor : nil)
            button.setAccessibilityValue(one == kind ? 1 : 0)
        }
        hint.stringValue = text
        save.isHidden = kind == .element
        needsLayout = true
    }
    func say(_ text: String, _ share: Double?) {
        isWorking = true
        for view in kinds + [save] { view.isHidden = true }
        hint.stringValue = text
        line.isHidden = false
        line.isIndeterminate = share == nil
        if let share { line.doubleValue = share } else { line.startAnimation(nil) }
        needsLayout = true
    }

    private var ends: CGFloat { (save.isHidden ? 0 : save.fittingSize.width + 8) + cancel.fittingSize.width + 12 }
    private func width(_ button: NSButton, isNamed: Bool) -> CGFloat { isNamed ? button.attributedTitle.size().width.rounded(.up) + 36 : 28 }
    private func kindsWide(isNamed: Bool) -> CGFloat { kinds.reduce(8) { $0 + width($1, isNamed: isNamed) + 4 } }
    func need(in room: CGFloat) -> NSSize {
        if isWorking { return NSSize(width: min(room, 360), height: 44) }
        // In a narrow window the hint goes first, then the names.
        let icons = kindsWide(isNamed: kindsWide(isNamed: true) + ends + 8 <= room), all = icons + hint.intrinsicContentSize.width.rounded(.up) + 24 + ends
        return NSSize(width: min(max(icons + ends + 8, min(all, room)), max(room, 100)), height: 44)
    }
    override func layout() {
        super.layout()
        var x: CGFloat = 8
        let isNamed = kindsWide(isNamed: true) + ends + 8 <= bounds.width + 1
        if !isWorking {
            for button in kinds {
                button.imagePosition = isNamed ? .imageLeading : .imageOnly
                lay(button, x, 8, width(button, isNamed: isNamed), 28)
                x += width(button, isNamed: isNamed) + 4
            }
        }
        var end = bounds.width - 12
        for button in [save, cancel] where !button.isHidden {
            let s = button.fittingSize
            end -= s.width
            lay(button, end, ((bounds.height - s.height) / 2).rounded(), s.width, s.height)
            end -= 8
        }
        let h = hint.intrinsicContentSize.height, room = end - x - 12
        hint.isHidden = room < 60
        lay(hint, x + 8, isWorking ? 7 : ((bounds.height - h) / 2).rounded(), room, h)
        lay(line, x + 8, 26, room, 10)
    }
    @objc private func choose(_ sender: NSButton) { if let kind = Screenshot.Kind(rawValue: sender.tag) { onKind(kind) } }
    @objc private func take() { onTake() }
    @objc private func leave() { onCancel() }
}

/// Says for a moment that the picture is saved. Goes by itself, but not from under the pointer.
final class ScreenshotNotice: NSView {
    private static weak var last: ScreenshotNotice?
    private let file: URL
    private weak var area: NSView?
    private let title = NSTextField(labelWithString: String(localized: "Screenshot saved")), detail = NSTextField(wrappingLabelWithString: "")
    private let find = NSButton(title: String(localized: "Show in Finder"), target: nil, action: nil), copy = NSButton(title: String(localized: "Copy"), target: nil, action: nil)
    private let done = IconButton("xmark", String(localized: "Close"), size: 9)
    private var timer: Timer?, watch: NSObjectProtocol?
    static let time = 8.0

    /// The next one is on its way.
    static func hide() { last?.leave() }
    static func show(_ file: URL, _ canvas: ScreenshotCanvas, isCut: Bool, over area: NSView, in root: NSView) {
        hide()
        let notice = ScreenshotNotice(file, canvas, isCut: isCut, over: area)
        root.addSubview(notice, positioned: .above, relativeTo: area)
        notice.place()
        if Motion.amount != .none { notice.layer?.fade(from: 0) }
        notice.wait()
        last = notice
        NSAccessibility.post(element: notice, notification: .announcementRequested, userInfo: [.announcement: notice.title.stringValue + ". " + notice.detail.stringValue])
    }
    private init(_ file: URL, _ canvas: ScreenshotCanvas, isCut: Bool, over area: NSView) {
        (self.file, self.area) = (file, area)
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 12
        layer?.borderWidth = 1
        shadow = NSShadow()
        layer?.shadowOpacity = 0.2
        layer?.shadowRadius = 12
        title.font = .systemFont(ofSize: 13, weight: .medium)
        // Marked as left to right, or the two would change places in Arabic.
        let both = "\u{2066}\(canvas.width.formatted()) × \(canvas.height.formatted())\u{2069}", size = String(localized: "\(both) pixels")
        // A picture that is not all of it must say so.
        detail.stringValue = isCut ? String(localized: "\(size). The page is too long for one image, so the end was cut off.") : size
        detail.font = .systemFont(ofSize: 11)
        detail.textColor = isCut ? .labelColor : .secondaryLabelColor
        detail.isSelectable = false
        (find.target, find.action, copy.target, copy.action, done.target, done.action) = (self, #selector(reveal), self, #selector(copyPicture), self, #selector(close))
        toolTip = file.lastPathComponent
        for view in [title, detail, find, copy, done] { addSubview(view) }
        area.postsFrameChangedNotifications = true
        watch = NotificationCenter.default.addObserver(forName: NSView.frameDidChangeNotification, object: area, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.place() } }
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInActiveApp, .inVisibleRect], owner: self))
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }
    override var wantsUpdateLayer: Bool { true }
    override func updateLayer() {
        layer?.backgroundColor = Look.window.cgColor
        layer?.borderColor = Look.hairline.cgColor
    }
    override func mouseDown(with event: NSEvent) {}
    override func menu(for event: NSEvent) -> NSMenu? { nil }

    /// In the lower corner at the end of the line.
    private func place() {
        guard let area else { return leave() }
        let width = min(300, area.frame.width - 28), text = detail.sizeThatFits(NSSize(width: width - 24, height: 200)).height.rounded(.up), height = 12 + 17 + 3 + text + 10 + 24 + 12
        frame = NSRect(x: isMirrored ? area.frame.minX + 14 : area.frame.maxX - 14 - width, y: area.frame.maxY - 14 - height, width: width, height: height)
        lay(title, 12, 12, width - 48, 17)
        lay(done, width - 32, 8, 24, 24)
        lay(detail, 12, 32, width - 24, text)
        var x: CGFloat = 12
        for button in [find, copy] {
            let s = button.fittingSize
            lay(button, x, height - 12 - s.height, s.width, s.height)
            x += s.width + 8
        }
    }
    private func wait() {
        timer?.invalidate()
        timer = .scheduledTimer(withTimeInterval: Self.time, repeats: false) { [weak self] _ in MainActor.assumeIsolated { self?.leave() } }
    }
    private func leave() {
        timer?.invalidate()
        watch.map(NotificationCenter.default.removeObserver)
        watch = nil
        removeFromSuperview()
    }
    override func mouseEntered(with event: NSEvent) { timer?.invalidate() }
    override func mouseExited(with event: NSEvent) { wait() }

    @objc private func close() { leave() }
    @objc private func reveal() {
        NSWorkspace.shared.activateFileViewerSelecting([file])
        leave()
    }
    /// As a picture for editors and messages, and as a file for the Finder.
    @objc func copyPicture() {
        let item = NSPasteboardItem()
        item.setString(file.absoluteString, forType: .fileURL)
        if let data = try? Data(contentsOf: file, options: .mappedIfSafe) { item.setData(data, forType: .png) }
        BrowserWindow.clipboard.clearContents()
        BrowserWindow.clipboard.writeObjects([item])
        title.stringValue = String(localized: "Copied")
        wait()
    }
}

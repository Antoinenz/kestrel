import AppKit
import BrowserCore

/// What an empty tab shows: the sites that are visited the most, the first bookmarks, and the tabs closed last. There is one
/// per window for all its empty tabs. It comes up as it was, and what has changed since is looked for in the background, so
/// that a new tab never waits for it.
final class HomePage: NSView {
    private weak var browser: BrowserWindow?
    private let scroll = NSScrollView(), sheet = Sheet()
    private let sites = Section(String(localized: "Frequently Visited")), marks = Section(String(localized: "Bookmarks"))
    private let closed = Section(String(localized: "Recently Closed"))
    private var sections: [Section] { [sites, marks, closed] }
    private var found = Found()
    /// The version of the history that this was found in. Nothing if it has to be looked for again.
    private var seen: UInt64?
    private var looking: Task<Void, Never>?
    /// While its tiles are moved, changed and removed instead of opened.
    private(set) var isEditing = false
    private lazy var add = HomeLink(String(localized: "Add…")) { [weak self] in self?.addSite() }
    private lazy var reset = HomeLink(String(localized: "Reset…")) { [weak self] in self?.resetSites() }
    private lazy var edit = HomeLink("") { [weak self] in self?.isEditing.toggle(); self?.fill() }
    private lazy var showAll = HomeLink(String(localized: "Show All")) { NSApp.sendAction(Command.bookmarks.action, to: NSApp.delegate, from: nil) }
    /// The tile that follows the pointer, and where it was.
    private var dragged: (tile: HomeButton, from: Int)?
    /// Where each tile of a site belongs.
    private var spots: [NSRect] = []
    /// Only for a profile that has nothing to show yet.
    private lazy var welcome: NSView = addCentered([
        NSTextField.text(String(localized: "Sites you visit often appear here.")),
        NSButton(title: Command.importData.title, target: NSApp.delegate, action: Command.importData.action),
    ])

    nonisolated private struct Found { var sites: [Site] = [], marks: [KeptPage] = [] }
    nonisolated private static let most = 8

    init(browser: BrowserWindow) {
        self.browser = browser
        super.init(frame: .zero)
        wantsLayer = true
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.documentView = sheet
        addSubview(scroll)
        (sites.links, marks.links) = ([add, reset, edit], [showAll])
        showAll.setAccessibilityLabel(Command.bookmarks.title)
        for section in sections { for view in [section.title] + section.links { sheet.addSubview(view) } }
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }
    override var wantsUpdateLayer: Bool { true }
    override func updateLayer() { layer?.backgroundColor = Look.page.cgColor }

    // MARK: What it shows

    /// Looks for changes if it can be seen. Returns at once.
    func refresh() {
        guard superview != nil else { return }
        looking?.cancel()
        looking = Task { [weak self] in
            guard !Task.isCancelled, let self, let core = browser?.profile.core else { return }
            if Settings.showsSites, let (version, new) = await Self.look(in: core, since: seen) {
                guard !Task.isCancelled, dragged == nil else { return }
                (seen, found) = (version, new)
            }
            fill()
        }
    }
    func bookmarksChanged() {
        looking?.cancel()
        seen = nil
        refresh()
    }

    /// Nothing if the history is still the same.
    @concurrent private static func look(in core: Core, since seen: UInt64?) async -> (UInt64, Found)? {
        // At the start it is still being read.
        if seen == nil { core.waitForHistory() }
        let version = core.historyVersion()
        guard version != seen else { return nil }
        // Those in folders were put away.
        let marks = core.bookmarks().filter(\.folder.isEmpty)
        return (version, Found(sites: core.topSites(limit: UInt32(most)), marks: Array(marks.prefix(most))))
    }

    /// The buttons stay and only get other names.
    private func fill() {
        guard let browser, superview != nil, dragged == nil else { return }
        let isOn = Settings.showsSites, icons = browser.profile.icons
        // Sites that came from another browser or device were never opened here, and have no icon yet.
        var bare: [URL] = []
        func icon(_ url: URL) -> NSImage? {
            let icon = icons.icon(for: url)
            if icon == nil { bare.append(url) }
            return icon
        }
        fill(sites, isOn ? found.sites : []) { button, site in
            guard let url = URL(string: site.url) else { return }
            let name = site.name.isEmpty ? site.url : site.name
            button.show(name, letter: name, icon: icon(url), help: site.url) { [weak self] in self?.go(url, inNewTab: $0) }
            button.isEditing = isEditing
            button.edit = { [weak self] in self?.edit(site) }
            // One with a name of its own would lose it.
            button.keep = site.title.isEmpty ? (site.isKept, { [weak self] in self?.change(site) { $0.isKept.toggle() } }) : nil
            button.remove = (String(localized: "Remove"), { [weak self] in self?.remove(site) })
            button.move = { [weak self, weak button] in if let button { self?.step(button, by: $0) } }
            button.drag = { [weak self, weak button] in if let button { self?.drag(button, to: $0) } }
            button.finish = { [weak self] in self?.isEditing = false; self?.fill() }
        }
        fill(marks, isOn ? found.marks : []) { button, mark in
            guard let url = URL(string: mark.url) else { return }
            let host = url.host() ?? mark.url
            button.show(mark.title.isEmpty ? host : mark.title, letter: host, icon: icon(url), help: mark.url) { [weak self] in self?.go(url, inNewTab: $0) }
            button.edit = { [weak self] in self?.edit(mark) }
            button.remove = (String(localized: "Remove Bookmark"), { [weak self] in
                self?.browser?.profile.marks.forgetBookmark(url: mark.url, folder: mark.folder)
                self?.browser?.session.bookmarksChanged()
            })
        }
        fill(closed, isOn ? Array(browser.closedTabs.prefix(5)) : []) { button, tab in
            button.isRow = true
            button.show(tab.title, letter: "", icon: icons.icon(for: tab.url), help: tab.url?.absoluteString ?? "") { [weak browser, weak tab] _ in
                if let tab { browser?.reopen(tab) }
            }
            button.remove = (String(localized: "Remove from List"), { [weak browser, weak tab] in if let tab { browser?.forget(tab) } })
        }
        icons.fetch(bare) { [weak self] in self?.fill() }
        // Without any sites there still has to be a way to get removed ones back.
        let isArranged = isOn && browser.profile.core.hasArrangedSites()
        sites.isShown = sites.count > 0 || isArranged
        edit.show(isEditing ? String(localized: "Done") : String(localized: "Edit"), isEditing ? String(localized: "Done Editing Sites") : String(localized: "Edit Frequently Visited Sites"))
        (edit.isHidden, add.isHidden, reset.isHidden, showAll.isHidden) = (!sites.isShown, !isEditing || !sites.isShown, !isEditing || !isArranged, !marks.isShown)
        let isNew = isOn && seen != nil && sections.allSatisfy { !$0.isShown }
        if isNew || welcome.superview != nil { welcome.isHidden = !isNew }
        // The Tab key goes from the address field through all of them and back.
        let field = browser.omnibox.field
        let all: [NSView] = sections.flatMap { section -> [NSView] in Array(section.buttons.prefix(section.count)) + section.links.filter { !$0.isHidden } }
        // What had the keyboard may just have been removed.
        if let old = window?.firstResponder as? HomeButton, old.isDescendant(of: self), old.isHidden { window?.makeFirstResponder(sections.first { $0.buttons.contains(old) }?.buttons.last { !$0.isHidden } ?? field) }
        field.nextKeyView = all.reversed().reduce(field as NSView) { next, button in
            button.nextKeyView = next
            return button
        }
        needsLayout = true
    }
    private func go(_ url: URL, inNewTab: Bool) {
        if inNewTab { browser?.open(URLRequest(url: url), from: browser?.selected, select: false) } else { browser?.go(to: url) }
    }
    override func viewDidMoveToSuperview() {
        super.viewDidMoveToSuperview()
        guard superview == nil else { return }
        browser?.omnibox.field.nextKeyView = nil
        (isEditing, dragged) = (false, nil)
    }
    private func fill<Item>(_ section: Section, _ items: [Item], _ show: (HomeButton, Item) -> Void) {
        while section.buttons.count < items.count {
            let button = HomeButton()
            section.buttons.append(button)
            sheet.addSubview(button)
        }
        for (button, item) in zip(section.buttons, items) { show(button, item) }
        for (i, button) in section.buttons.enumerated() { button.isHidden = i >= items.count }
        (section.count, section.isShown) = (items.count, !items.isEmpty)
    }

    // MARK: Changing the sites

    private func change(_ site: Site, _ change: (inout Site) -> Void) {
        guard let i = found.sites.firstIndex(where: { $0.url == site.url }) else { return }
        change(&found.sites[i])
        keepSites()
    }
    /// Those that are kept, are so in the places they have now.
    private func keepSites() {
        browser?.profile.core.arrangeSites(sites: found.sites)
        // Other windows show them too.
        browser?.session.historyChanged()
    }
    private func remove(_ site: Site) {
        if site.isKept {
            found.sites.removeAll { $0.url == site.url }
            browser?.profile.core.arrangeSites(sites: found.sites)
        }
        // Or it would soon be back by itself.
        if !site.host.isEmpty { browser?.profile.core.hideSite(host: site.host) }
        browser?.session.historyChanged()
    }
    private func edit(_ site: Site) {
        guard let browser else { return }
        Task {
            guard let new = await SiteForm.ask(String(localized: "Edit Site"), name: site.name, url: site.url, core: browser.profile.core, in: browser.window),
                  new.url != site.url || new.name != site.name else { return }
            change(site) { ($0.url, $0.title, $0.isKept) = (new.url, new.name == site.name ? site.title : new.name, true) }
            // The one that was here before does not come back beside it.
            let core = browser.profile.core
            if new.url != site.url, !site.host.isEmpty, core.topSites(limit: UInt32(Self.most)).first(where: { $0.url == new.url })?.host != site.host {
                core.hideSite(host: site.host)
                browser.session.historyChanged()
            }
        }
    }
    private func addSite() {
        guard let browser else { return }
        Task {
            guard let new = await SiteForm.ask(String(localized: "Add Site"), core: browser.profile.core, in: browser.window) else { return }
            // It takes the place of the last one that is only there because it is visited. If all are kept, there is another row.
            if found.sites.count >= Self.most, let last = found.sites.lastIndex(where: { !$0.isKept }) { found.sites.remove(at: last) }
            found.sites.removeAll { $0.url == new.url }
            found.sites.append(Site(host: "", url: new.url, name: new.name, title: new.name, isKept: true))
            keepSites()
        }
    }
    private func resetSites() {
        guard let browser, browser.window.attachedSheet == nil else { return }
        let alert = NSAlert()
        alert.messageText = String(localized: "Reset to your most visited sites?")
        alert.informativeText = String(localized: "This undoes your changes to this list. Removed sites can appear again.")
        alert.addButton(withTitle: String(localized: "Reset")).hasDestructiveAction = true
        alert.addButton(withTitle: String(localized: "Cancel"))
        Task {
            guard await alert.beginSheetModal(for: browser.window) == .alertFirstButtonReturn else { return }
            isEditing = false
            browser.profile.core.resetSites()
            browser.session.historyChanged()
        }
    }
    private func edit(_ mark: KeptPage) {
        guard let browser else { return }
        Task {
            let marks = browser.profile.marks
            guard let new = await SiteForm.ask(String(localized: "Edit Bookmark"), name: mark.title, url: mark.url, core: marks, in: browser.window) else { return }
            if new.url != mark.url { marks.forgetBookmark(url: mark.url, folder: mark.folder) }
            marks.changeBookmark(page: KeptPage(url: new.url, title: new.name, time: mark.time, folder: mark.folder), title: new.name, folder: mark.folder)
            browser.session.bookmarksChanged()
        }
    }

    // MARK: Moving them

    /// With the keyboard, by one place.
    private func step(_ tile: HomeButton, by places: Int) {
        guard let from = sites.buttons.firstIndex(of: tile), found.sites.indices.contains(from + places) else { return }
        move(from, to: from + places)
        found.sites[from + places].isKept = true
        keepSites()
    }
    /// Nothing stands for the end of it.
    private func drag(_ tile: HomeButton, to corner: NSPoint?) {
        guard let now = sites.buttons.firstIndex(of: tile), spots.indices.contains(now) else { return }
        guard let corner else {
            guard let from = dragged?.from else { return }
            dragged = nil
            tile.layer?.zPosition = 0
            needsLayout = true
            layoutSubtreeIfNeeded(gliding: [tile])
            if from != now, found.sites.indices.contains(now) {
                found.sites[now].isKept = true
                keepSites()
            } else { refresh() }
            return
        }
        if dragged == nil { dragged = (tile, now) }
        tile.layer?.zPosition = 1
        func distance(_ i: Int) -> CGFloat { hypot(spots[i].minX - corner.x, spots[i].minY - corner.y) }
        let to = spots.indices.min { distance($0) < distance($1) }!
        if to != now { move(now, to: to) }
        tile.setFrameOrigin(corner)
    }
    private func move(_ from: Int, to: Int) {
        guard found.sites.indices.contains(from), found.sites.indices.contains(to) else { return }
        found.sites.insert(found.sites.remove(at: from), at: to)
        sites.buttons.insert(sites.buttons.remove(at: from), at: to)
        needsLayout = true
        layoutSubtreeIfNeeded(gliding: sites.buttons.filter { $0 !== dragged?.tile })
    }
    private func layoutSubtreeIfNeeded(gliding tiles: [HomeButton]) {
        let before = tiles.map(\.frame.origin)
        layoutSubtreeIfNeeded()
        guard Motion.amount == .all else { return }
        for (tile, old) in zip(tiles, before) where tile.frame.origin != old {
            tile.layer?.glide("position", from: NSValue(point: NSPoint(x: old.x - tile.frame.minX, y: old.y - tile.frame.minY)), to: NSValue(point: .zero))
        }
    }

    // MARK: Layout

    override func layout() {
        super.layout()
        scroll.frame = bounds
        // All in one row, or in two of half as many. Anything in between looks torn.
        let room = scroll.contentSize, columns = room.width >= 660 ? Self.most : Self.most / 2
        let width = min(room.width - 32, CGFloat(columns) * (columns == Self.most ? 88 : 104)), step = (width / CGFloat(columns)).rounded(.down)
        let edge = ((step - HomeButton.face) / 2).rounded(), tall = HomeButton.tall
        // How high all of it is, and where each part begins.
        var height: CGFloat = 0
        let places = sections.map { section -> CGFloat in
            guard section.isShown else { return height }
            if height > 0 { height += 30 }
            defer { height += 24 + (section === closed ? CGFloat(section.count) * HomeButton.line : max(0, CGFloat((section.count + columns - 1) / columns) * (tall + 14) - 14)) }
            return height
        }
        sheet.frame = NSRect(x: 0, y: 0, width: room.width, height: max(room.height, height + 48))
        scroll.verticalScrollElasticity = sheet.frame.height > room.height ? .allowed : .none
        // A little above the middle, where it looks centred.
        let x = ((room.width - width) / 2).rounded(), top = max(24, ((room.height - height) * 0.4).rounded())
        spots = []
        for (section, place) in zip(sections, places) {
            section.title.alignment = isMirrored ? .right : .left
            // A button has a little room around its words.
            var end = x + width - edge + 2
            for link in section.links.reversed() where !link.isHidden {
                let wide = link.intrinsicContentSize.width.rounded(.up)
                sheet.lay(link, end - wide, top + place - 5, wide, 24)
                end -= wide + 14
            }
            sheet.lay(section.title, x + edge - 2, top + place, end - x - edge, 16)
            for (i, button) in section.buttons.prefix(section.count).enumerated() {
                if section === closed {
                    sheet.lay(button, x + edge - 8, top + place + 24 + CGFloat(i) * HomeButton.line, width - edge * 2 + 16, HomeButton.line)
                } else {
                    let now = button.frame
                    defer {
                        if section === sites { spots.append(button.frame) }
                        if button === dragged?.tile { button.frame = now }
                    }
                    sheet.lay(button, x + CGFloat(i % columns) * step, top + place + 24 + CGFloat(i / columns) * (tall + 14), step, tall)
                }
            }
        }
    }
}

private final class Sheet: NSView {
    override var isFlipped: Bool { true }
}

private final class Section {
    let title: NSTextField
    /// At the end of the same line.
    var links: [HomeLink] = []
    var buttons: [HomeButton] = []
    var isShown = false { didSet { title.isHidden = !isShown } }
    /// How many of them are used.
    var count = 0
    init(_ name: String) {
        title = NSTextField(labelWithString: name)
        title.font = .systemFont(ofSize: 11, weight: .medium)
        title.textColor = .secondaryLabelColor
        title.isHidden = true
    }
}

/// A few words that do something, beside the name of a section.
final class HomeLink: NSButton {
    private let run: () -> Void
    private var isHovered = false { didSet { color() } }
    init(_ name: String, _ run: @escaping () -> Void) {
        self.run = run
        super.init(frame: .zero)
        (isBordered, isHidden, target, action) = (false, true, self, #selector(press))
        show(name)
    }
    required init?(coder: NSCoder) { fatalError() }
    /// The label is for VoiceOver, which does not see where it stands.
    func show(_ name: String, _ label: String? = nil) {
        title = name
        setAccessibilityLabel(label ?? name)
        cell?.setAccessibilityLabel(label ?? name)
        color()
    }
    private func color() {
        attributedTitle = NSAttributedString(string: title, attributes: [.font: NSFont.systemFont(ofSize: 11, weight: .medium), .foregroundColor: isHovered ? NSColor.labelColor : .secondaryLabelColor])
    }
    @objc private func press() { run() }
    // The same as for the tiles.
    override var acceptsFirstResponder: Bool { NSApp.currentEvent?.type != .leftMouseDown }
    override var canBecomeKeyView: Bool { !isHiddenOrHasHiddenAncestor && window != nil }
    override func keyDown(with event: NSEvent) { if event.charactersIgnoringModifiers == "\r" { run() } else { super.keyDown(with: event) } }
    override func becomeFirstResponder() -> Bool {
        scrollToVisible(bounds)
        return super.becomeFirstResponder()
    }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeInKeyWindow], owner: self))
    }
    override func mouseEntered(with event: NSEvent) { isHovered = true }
    override func mouseExited(with event: NSEvent) { isHovered = false }
}

/// A site as a tile with its name below, or a closed tab as a row.
final class HomeButton: NSButton {
    static let face: CGFloat = 48, tall: CGFloat = 70
    /// The height of a row. Its icon is as far from the top and bottom as from the side.
    static let line: CGFloat = 32
    var isRow = false
    /// What the last item of its menu says and does.
    var remove: (title: String, run: () -> Void)?
    var edit: (() -> Void)?
    /// Whether it stays in its place, and what changes that.
    var keep: (isOn: Bool, run: () -> Void)?
    /// By so many places.
    var move: ((Int) -> Void)?
    /// To this place in what it is in, or let go of.
    var drag: ((NSPoint?) -> Void)?
    /// Ends the editing.
    var finish: (() -> Void)?
    /// A click changes it instead of opening it.
    var isEditing = false { didSet { if isEditing != oldValue { showCross() } } }
    /// Removes it. Only there when it can be seen.
    private(set) var cross: IconButton?
    /// Where it was taken hold of, and whether it has moved since.
    private var grip: (at: NSPoint, hasMoved: Bool)?
    private var name = "", letter = ""
    private(set) var icon: NSImage?
    /// Told whether to open it in a new tab.
    private var open: (Bool) -> Void = { _ in }
    private var isHovered = false { didSet { needsDisplay = true; showCross() } }
    override var isHidden: Bool { didSet { if isHidden, isHovered { isHovered = false } } }

    init() {
        super.init(frame: .zero)
        (title, isBordered, target, action) = ("", false, self, #selector(press))
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }

    func show(_ name: String, letter: String, icon: NSImage?, help: String, open: @escaping (Bool) -> Void) {
        self.open = open
        guard name != self.name || icon !== self.icon || help != toolTip else { return }
        (self.name, self.letter, self.icon, toolTip) = (name, letter.first { $0.isLetter || $0.isNumber }.map { $0.uppercased() } ?? "", icon, help)
        // VoiceOver reads that of the cell, which has no title.
        setAccessibilityLabel(name)
        cell?.setAccessibilityLabel(name)
        needsDisplay = true
    }

    // MARK: Using it

    @objc private func press() { if isEditing { edit?() } else { open(NSApp.currentEvent?.modifierFlags.contains(.command) == true) } }
    override func otherMouseDown(with event: NSEvent) { if event.buttonNumber != 2 { super.otherMouseDown(with: event) } }
    override func otherMouseUp(with event: NSEvent) {
        guard event.buttonNumber == 2 else { return super.otherMouseUp(with: event) }
        if bounds.contains(convert(event.locationInWindow, from: nil)) { open(true) }
    }
    override func menu(for event: NSEvent) -> NSMenu? {
        guard let remove else { return super.menu(for: event) }
        var items: [NSMenuItem] = [.action(String(localized: "Open")) { [weak self] in self?.open(false) }]
        // A closed tab comes back as it was.
        if !isRow { items.append(.action(String(localized: "Open in New Tab")) { [weak self] in self?.open(true) }) }
        items.append(.separator())
        if let edit { items.append(.action(String(localized: "Edit…"), edit)) }
        if let keep {
            let item = NSMenuItem.action(String(localized: "Keep in Place"), keep.run)
            item.state = keep.isOn ? .on : .off
            items.append(item)
        }
        return NSMenu(items + [.action(remove.title, remove.run)])
    }
    /// What the menu and the pointer can do, for VoiceOver.
    override func accessibilityCustomActions() -> [NSAccessibilityCustomAction]? {
        func act(_ name: String, _ run: (() -> Void)?) -> [NSAccessibilityCustomAction] { run.map { run in [NSAccessibilityCustomAction(name: name) { run(); return true }] } ?? [] }
        return act(String(localized: "Edit"), edit) + (remove.map { act($0.title, $0.run) } ?? [])
            + act(String(localized: "Move Back"), move.map { move in { move(-1) } }) + act(String(localized: "Move Forward"), move.map { move in { move(1) } })
    }

    private func showCross() {
        guard let remove, isRow ? isHovered : isEditing else { cross?.removeFromSuperview(); return cross = nil }
        guard cross == nil else { return }
        let new = IconButton("xmark", remove.title, size: 9)
        if !isRow { new.show(Self.badge, remove.title) }
        (new.target, new.action, new.refusesFirstResponder) = (self, #selector(removeIt), true)
        // It is among the actions of the button it lies on.
        new.setAccessibilityElement(false)
        new.cell?.setAccessibilityElement(false)
        addSubview(new)
        cross = new
        needsLayout = true
    }
    @objc private func removeIt() { remove?.run() }
    private static let badge = NSImage(systemSymbolName: "xmark.circle.fill", accessibilityDescription: nil)!
        .withSymbolConfiguration(.init(pointSize: 15, weight: .medium).applying(.init(paletteColors: [.white, .systemGray])))!
    override func layout() {
        super.layout()
        guard let cross else { return }
        if isRow { lay(cross, bounds.width - 26, (bounds.height - 20) / 2, 20, 20) } else { lay(cross, ((bounds.width - Self.face) / 2).rounded() - 7, -6, 20, 20) }
    }

    // MARK: Moving it

    override func mouseDown(with event: NSEvent) {
        guard isEditing, !event.modifierFlags.contains(.control) else { return super.mouseDown(with: event) }
        grip = (convert(event.locationInWindow, from: nil), false)
    }
    override func mouseDragged(with event: NSEvent) {
        guard let grip, let superview else { return super.mouseDragged(with: event) }
        let at = superview.convert(event.locationInWindow, from: nil), corner = NSPoint(x: at.x - grip.at.x, y: at.y - grip.at.y)
        // A hand is never quite still.
        guard grip.hasMoved || hypot(corner.x - frame.minX, corner.y - frame.minY) > 4 else { return }
        self.grip?.hasMoved = true
        drag?(corner)
    }
    override func mouseUp(with event: NSEvent) {
        guard let grip else { return super.mouseUp(with: event) }
        self.grip = nil
        if grip.hasMoved { drag?(nil) } else if bounds.contains(convert(event.locationInWindow, from: nil)) { edit?() }
    }
    /// With the Tab key, whatever macOS is set to. A click leaves the address field ready for typing.
    override var acceptsFirstResponder: Bool { NSApp.currentEvent?.type != .leftMouseDown }
    override var canBecomeKeyView: Bool { !isHiddenOrHasHiddenAncestor && window != nil }
    override func keyDown(with event: NSEvent) {
        switch event.specialKey {
        case .carriageReturn?: if isEditing { edit?() } else { open(event.modifierFlags.contains(.command)) }
        case .delete? where isRow || isEditing, .deleteForward? where isRow || isEditing: remove?.run()
        case .leftArrow? where isEditing: move?(isMirrored ? 1 : -1)
        case .rightArrow? where isEditing: move?(isMirrored ? -1 : 1)
        default: if isEditing, event.keyCode == 53 { finish?() } else { super.keyDown(with: event) }
        }
    }
    override func becomeFirstResponder() -> Bool {
        scrollToVisible(bounds)
        return super.becomeFirstResponder()
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeInKeyWindow], owner: self))
    }
    override func mouseEntered(with event: NSEvent) { isHovered = true }
    override func mouseExited(with event: NSEvent) { isHovered = false }

    // MARK: Drawing

    /// Drawn by hand, it would not get the colour that suits light or dark by itself.
    private static let globe = Look.symbol("globe", "").withSymbolConfiguration(.init(paletteColors: [.secondaryLabelColor]))!
    private var box: NSRect { isRow ? bounds : NSRect(x: ((bounds.width - Self.face) / 2).rounded(), y: 0, width: Self.face, height: Self.face) }
    private var shape: NSBezierPath { NSBezierPath(roundedRect: box, xRadius: isRow ? Look.corner : 12, yRadius: isRow ? Look.corner : 12) }
    override var focusRingMaskBounds: NSRect { box }
    override func drawFocusRingMask() { shape.fill() }

    override func draw(_ dirtyRect: NSRect) {
        if !isRow { Look.fill.setFill(); shape.fill() }
        if isHovered || isHighlighted {
            NSColor.labelColor.withAlphaComponent(isHighlighted ? 0.12 : 0.06).setFill()
            shape.fill()
        }
        let box = box
        if isRow {
            (icon ?? Self.globe).draw(in: NSRect(x: isMirrored ? bounds.width - 24 : 8, y: (bounds.height - 16) / 2, width: 16, height: 16), from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            // Room for the cross, whether it is there or not, so that the name never changes.
            write(name, 12, .labelColor, isMirrored ? .right : .left, NSRect(x: isMirrored ? 28 : 32, y: (bounds.height - 16) / 2, width: bounds.width - 60, height: 16))
            return
        }
        if let icon {
            let size: CGFloat = 20
            icon.draw(in: NSRect(x: box.midX - size / 2, y: box.midY - size / 2, width: size, height: size), from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high.rawValue])
        } else { write(letter, 20, .secondaryLabelColor, .center, NSRect(x: box.minX, y: box.midY - 12.5, width: box.width, height: 25)) }
        write(name, 11, .labelColor, .center, NSRect(x: 4, y: Self.face + 7, width: bounds.width - 8, height: 15))
    }
    private func write(_ text: String, _ size: CGFloat, _ color: NSColor, _ alignment: NSTextAlignment, _ place: NSRect) {
        let style = NSMutableParagraphStyle()
        (style.alignment, style.lineBreakMode) = (alignment, .byTruncatingTail)
        let font = NSFont.systemFont(ofSize: size, weight: size > 16 ? .medium : .regular)
        NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color, .paragraphStyle: style]).draw(with: place, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
    }
}

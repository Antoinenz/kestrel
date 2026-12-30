import AppKit
import BrowserCore

/// The bookmarks and folders that are in no folder, in a row below the toolbar, in the order in which they were added.
/// What does not fit is in the menu at the end.
final class BookmarksBar: NSView {
    private weak var browser: BrowserWindow?
    private enum Entry { case page(KeptPage), folder(String) }
    private var entries: [Entry] = []
    private var all: [KeptPage] = []
    private var buttons: [BookmarkButton] = []
    private let more = IconButton("chevron.forward.2", String(localized: "More Bookmarks"), size: 11)
    private static let widest: CGFloat = 170

    init(browser: BrowserWindow) {
        self.browser = browser
        super.init(frame: .zero)
        wantsLayer = true
        more.opensMenu(self, #selector(openMore))
        addSubview(more)
        setAccessibilityRole(.toolbar)
        setAccessibilityLabel(String(localized: "Bookmarks"))
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    @objc(_opaqueRectForWindowMoveWhenInTitlebar) func holdsWindow() -> NSRect { bounds }
    override func mouseDown(with event: NSEvent) { WindowMove.start(window, event) }

    var isEmpty: Bool { entries.isEmpty }
    /// Reads the bookmarks again.
    func reload() {
        guard let browser else { return }
        all = browser.profile.marks.bookmarks()
        var seen: Set<String> = []
        entries = all.compactMap { page in
            guard let top = Shelf.names(page.folder).first else { return .page(page) }
            return seen.insert(top).inserted ? .folder(top) : nil
        }
        buttons.forEach { $0.removeFromSuperview() }
        buttons = []
        needsLayout = true
    }
    private func icons() {
        guard let browser else { return }
        let bare = entries.prefix(buttons.count).compactMap { entry in
            if case .page(let page) = entry, let url = URL(string: page.url), browser.profile.icons.icon(for: url) == nil { url } else { nil }
        }
        browser.profile.icons.fetch(bare) { [weak self] in self?.reload() }
    }

    /// Buttons are only made for what there is room for.
    override func layout() {
        super.layout()
        var x: CGFloat = 0, shown = 0
        let end: CGFloat = 28
        for (i, entry) in entries.enumerated() {
            if i == buttons.count {
                let button = make(entry)
                buttons.append(button)
                addSubview(button)
            }
            let button = buttons[i], width = min(Self.widest, button.width)
            // The last one needs no room for the menu after it.
            if x + width > bounds.width - (i == entries.count - 1 ? 0 : end) { break }
            lay(button, x, 2, width, bounds.height - 4)
            x += width + 2
            shown += 1
        }
        for (i, button) in buttons.enumerated() { button.isHidden = i >= shown }
        more.isHidden = shown == entries.count
        lay(more, bounds.width - end + 2, 2, end - 4, bounds.height - 4)
        icons()
    }

    private func make(_ entry: Entry) -> BookmarkButton {
        switch entry {
        case .page(let page):
            let url = URL(string: page.url)
            let button = BookmarkButton(name(page), url.flatMap { browser?.profile.icons.icon(for: $0) } ?? BookmarkButton.symbol("globe"))
            button.toolTip = page.title.isEmpty ? page.url : "\(page.title)\n\(page.url)"
            button.open = { [weak self] in self?.go(page.url, inNewTab: $0) }
            button.makeMenu = { [weak self] in self?.menu(for: page) }
            return button
        case .folder(let name):
            let button = BookmarkButton(name, BookmarkButton.symbol("folder"))
            button.toolTip = name
            button.opensMenu(self, #selector(openFolder))
            button.folder = name
            button.makeMenu = { [weak self] in self?.folderMenu(name) }
            return button
        }
    }
    private func name(_ page: KeptPage) -> String { page.title.isEmpty ? URL(string: page.url)?.host() ?? page.url : page.title }

    // MARK: Menus

    @objc private func openFolder(_ button: BookmarkButton) { button.open(NSMenu(items(in: button.folder))) }
    @objc private func openMore() {
        let shown = buttons.filter { !$0.isHidden }.count
        more.open(NSMenu(entries.dropFirst(shown).map { entry in
            switch entry {
            case .page(let page): item(page)
            case .folder(let name): .late(name, "folder") { [weak self] in self?.items(in: name) ?? [] }
            }
        }))
    }
    /// What is in a folder, with its folders as submenus.
    private func items(in folder: String) -> [NSMenuItem] {
        let inside = all.filter { $0.folder == folder || $0.folder.hasPrefix(folder + "\n") }
        var seen: Set<String> = [], items: [NSMenuItem] = []
        for page in inside {
            if page.folder == folder { items.append(item(page)); continue }
            let next = Shelf.names(page.folder)[Shelf.names(folder).count], path = Shelf.join(folder, next)
            if seen.insert(path).inserted { items.append(.late(next, "folder") { [weak self] in self?.items(in: path) ?? [] }) }
        }
        return items
    }
    private func item(_ page: KeptPage) -> NSMenuItem {
        let title = name(page), short = title.count > 60 ? title.prefix(59) + "…" : title
        let item = NSMenuItem.action(String(short)) { [weak self] in self?.go(page.url, inNewTab: NSApp.currentEvent?.modifierFlags.contains(.command) == true) }
        let icon = URL(string: page.url).flatMap { browser?.profile.icons.icon(for: $0) }?.copy() as? NSImage
        icon?.size = NSSize(width: 16, height: 16)
        item.image = icon ?? .menu("globe")
        item.toolTip = page.url
        return item
    }
    private func go(_ address: String, inNewTab: Bool) {
        guard let browser, let url = URL(string: address) else { return }
        if inNewTab { browser.open(URLRequest(url: url), from: browser.selected, select: false) } else { browser.go(to: url) }
    }

    private func menu(for page: KeptPage) -> NSMenu {
        NSMenu([
            .action(String(localized: "Open in New Tab")) { [weak self] in self?.go(page.url, inNewTab: true) },
            .action(String(localized: "Open in New Window")) { [weak self] in
                guard let browser = self?.browser, let url = URL(string: page.url) else { return }
                browser.session.newWindow(isPrivate: browser.profile.id == nil).go(to: url)
            },
            .action(String(localized: "Open in Private Window")) { [weak self] in
                if let url = URL(string: page.url) { self?.browser?.session.newWindow(isPrivate: true).go(to: url) }
            },
            .separator(),
            .action(String(localized: "Copy Link")) { [weak self] in self?.browser?.copy(URL(string: page.url)) },
            .action(String(localized: "Rename…")) { [weak self] in self?.rename(page) },
            .action(String(localized: "Delete")) { [weak self] in
                self?.browser?.profile.marks.forgetBookmark(url: page.url, folder: page.folder)
                self?.browser?.session.bookmarksChanged()
            },
            .separator(),
        ] + ownItems())
    }
    private func folderMenu(_ name: String) -> NSMenu {
        NSMenu([
            .action(String(localized: "Open All in New Tabs")) { [weak self] in
                guard let self else { return }
                for page in all where page.folder == name || page.folder.hasPrefix(name + "\n") { go(page.url, inNewTab: true) }
            },
            .separator(),
        ] + ownItems())
    }
    /// About the bar itself.
    private func ownItems() -> [NSMenuItem] {
        guard let browser else { return [] }
        return [Command.bookmarks.item(for: browser), Command.bookmarksBar.item(for: browser)]
    }
    override func menu(for event: NSEvent) -> NSMenu? { NSMenu(ownItems()) }

    private func rename(_ page: KeptPage) {
        guard let window = browser?.window else { return }
        let field = NSTextField(string: page.title)
        field.frame = NSRect(x: 0, y: 0, width: 260, height: 24)
        let alert = NSAlert()
        alert.messageText = String(localized: "Rename Bookmark")
        alert.accessoryView = field
        alert.window.initialFirstResponder = field
        alert.addButton(withTitle: String(localized: "Rename"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        Task {
            guard await alert.beginSheetModal(for: window) == .alertFirstButtonReturn else { return }
            browser?.profile.marks.changeBookmark(page: page, title: field.stringValue, folder: page.folder)
            browser?.session.bookmarksChanged()
        }
    }
}

/// A bookmark or folder in the bar: its picture and its name.
final class BookmarkButton: IconButton {
    var folder = ""
    /// A click opens, and with Command or the middle button in a new tab.
    var open: (_ inNewTab: Bool) -> Void = { _ in }
    var makeMenu: () -> NSMenu? = { nil }

    /// The same on both sides, also when the name is cut off.
    private static let edge: CGFloat = 8, side: CGFloat = 14, space: CGFloat = 6
    private let picture: NSImage?, text: NSAttributedString
    var width: CGFloat { Self.edge * 2 + Self.side + Self.space + text.size().width.rounded(.up) }

    /// Drawn by hand, a symbol would not get the colour that suits light or dark by itself.
    static func symbol(_ name: String) -> NSImage? { .menu(name)?.withSymbolConfiguration(.init(paletteColors: [.secondaryLabelColor])) }

    init(_ name: String, _ picture: NSImage?) {
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byTruncatingTail
        (self.picture, text) = (picture, NSAttributedString(string: name, attributes: [.font: NSFont.systemFont(ofSize: 12), .foregroundColor: NSColor.labelColor, .paragraphStyle: style]))
        super.init("", name, size: 11)
        setAccessibilityLabel(name)
        (target, action) = (self, #selector(clicked))
    }
    required init?(coder: NSCoder) { fatalError() }
    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let (edge, side, height) = (Self.edge, Self.side, text.size().height.rounded(.up))
        picture?.draw(in: NSRect(x: isMirrored ? bounds.width - edge - side : edge, y: (bounds.height - side) / 2, width: side, height: side),
                      from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high.rawValue])
        let room = bounds.width - edge * 2 - side - Self.space
        text.draw(with: NSRect(x: isMirrored ? edge : edge + side + Self.space, y: (bounds.height - height) / 2, width: room, height: height),
                  options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
    }
    @objc private func clicked() { open(NSApp.currentEvent?.modifierFlags.contains(.command) == true) }
    override func otherMouseUp(with event: NSEvent) {
        if event.buttonNumber == 2, folder.isEmpty, bounds.contains(convert(event.locationInWindow, from: nil)) { open(true) }
    }
    override func menu(for event: NSEvent) -> NSMenu? { makeMenu() }
}

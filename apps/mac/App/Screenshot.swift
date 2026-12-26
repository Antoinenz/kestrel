import AppKit
import WebKit

/// Pictures of a page, sharper than the screen shows it. WebKit draws the page again for each at the size that is asked for, so
/// text and lines have as many pixels as the picture. It only draws what is in view, so a long page is scrolled and put together.
/// Made taller instead, a page would have other sizes (100vh), and take gigabytes.
final class Screenshot {
    enum Kind: Int, CaseIterable { case area, element, visible, page }
    enum Problem: Error { case page, room, file }

    private let browser: BrowserWindow, tab: Tab, view: WKWebView
    private let picker: ScreenshotPicker
    private var work: Task<Void, Never>?
    private var isOver = false

    /// Pixels for each point of the page.
    static func scale(for size: CGSize) -> CGFloat {
        let points = size.width * size.height
        return points * 16 <= min(64_000_000, most) ? 4 : points * 9 <= min(100_000_000, most) ? 3 : 2
    }
    /// The most a picture may have. As a file of raw pixels, that is 1.2 GB for the time it takes.
    static var most: CGFloat = 300_000_000

    init?(_ kind: Kind, in browser: BrowserWindow) {
        guard let tab = browser.selected, Self.can(kind, tab), let view = tab.webView, let picker = ScreenshotPicker(over: browser.area, page: view) else { return nil }
        (self.browser, self.tab, self.view, self.picker) = (browser, tab, view, picker)
        browser.find.close()
        browser.omnibox.dismiss()
        ScreenshotNotice.hide()
        picker.canPick = { Self.can($0, tab) }
        picker.onCancel = { [weak self] in self?.end() }
        picker.onKind = { [weak self] in self?.choose($0) }
        picker.onTake = { [weak self] in self?.take($0, box: $1) }
        choose(kind)
    }
    /// A PDF is not a page that can be asked anything.
    static func can(_ kind: Kind, _ tab: Tab?) -> Bool {
        guard let tab, tab.webView != nil, tab.trouble == nil, tab.isReady, tab.url != nil else { return false }
        return !tab.isDocument || kind == .visible || kind == .area
    }

    private func choose(_ kind: Kind) {
        guard kind == .area || kind == .element else { return take(kind, box: nil) }
        picker.pick(kind)
        browser.window.makeFirstResponder(picker)
    }

    /// Also when the user goes to another tab. The page is put back before anything else is asked of it.
    func end() {
        guard !isOver else { return }
        isOver = true
        work?.cancel()
        ScreenshotPage.end(view)
        let hadKeys = browser.window.firstResponder === picker
        picker.leave()
        if browser.shot === self { browser.shot = nil }
        if hadKeys, browser.selected === tab { browser.window.makeFirstResponder(view) }
    }

    private func take(_ kind: Kind, box: NSRect?) {
        guard work == nil, !isOver else { return }
        let title = tab.title
        work = Task {
            do {
                let (canvas, scale, isCut) = kind == .page || kind == .element ? try await long(kind) : try await seen(box)
                guard !isOver else { return }
                picker.say(String(localized: "Saving…"))
                let file = try await save(canvas, scale, title)
                // Once it is written it is there, whatever happened meanwhile.
                let isHere = browser.selected === tab
                end()
                if isHere, let page = browser.area.superview { ScreenshotNotice.show(file, canvas, isCut: isCut, over: browser.area, in: page) }
            } catch {
                guard !isOver else { return }
                end()
                Trail.add("screenshot failed", error)
                let alert = NSAlert()
                alert.messageText = String(localized: "The screenshot could not be saved")
                alert.informativeText = switch error {
                case Problem.page: String(localized: "The page did not answer, or changed in the meantime.")
                case Problem.room: String(localized: "There is not enough free space for it on this Mac.")
                case Problem.file: String(localized: "It could not be written to the folder “\(FileManager.default.displayName(atPath: browser.session.downloads.folder.path))”.")
                default: error.localizedDescription
                }
                if !Session.isCheck { _ = await alert.beginSheetModal(for: browser.window) }
            }
        }
    }

    // MARK: Drawing

    /// One part of the view, as it is now. It may be a point wider or higher than asked for, which falls off the canvas.
    private func draw(_ rect: NSRect, _ scale: CGFloat) async throws -> CGImage {
        let screen = view.window?.backingScaleFactor ?? 2
        // WebKit makes whole pixels of the screen and rounds down what falls between two. Stretched back to size, all of
        // the picture would be soft. So the part is made a little larger where it has to be.
        func fitting(_ length: CGFloat) -> CGFloat {
            var length = length.rounded(.up)
            while (length * scale).truncatingRemainder(dividingBy: screen) != 0 { length += 1 }
            return length
        }
        let rect = NSRect(origin: rect.origin, size: NSSize(width: fitting(rect.width), height: fitting(rect.height)))
        let c = WKSnapshotConfiguration()
        c.rect = rect
        c.afterScreenUpdates = false
        // WebKit multiplies this by what the screen has.
        c.snapshotWidth = NSNumber(value: rect.width * scale / screen)
        var image: CGImage?
        await within(.seconds(20)) { [view] in image = try? await view.takeSnapshot(configuration: c).cgImage(forProposedRect: nil, context: nil, hints: nil) }
        guard let image else { throw Problem.page }
        return image
    }

    private func seen(_ box: NSRect?) async throws -> (ScreenshotCanvas, CGFloat, Bool) {
        var rect = view.bounds
        // Where a scrollbar takes room, there would be nothing in the picture.
        if !tab.isDocument, await ScreenshotPage.install(in: view), let size = await ScreenshotPage.ask(view, "view()") {
            rect.size = NSSize(width: min(rect.width, (size[0] * tab.zoom).rounded()), height: min(rect.height, (size[1] * tab.zoom).rounded()))
        }
        if let box { rect = box.intersection(rect).isEmpty ? box : box.intersection(rect) }
        let scale = Self.scale(for: rect.size), image = try await draw(rect, scale)
        guard let canvas = ScreenshotCanvas(width: Int(rect.width * scale), height: Int(rect.height * scale)) else { throw Problem.room }
        canvas.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return (canvas, scale, false)
    }

    /// The whole page or one element, however far it goes beyond the view.
    private func long(_ kind: Kind) async throws -> (ScreenshotCanvas, CGFloat, Bool) {
        // The user sees the page as it was, not how it moves.
        if let still = await Picture.take(of: view) { picker.cover(with: still) }
        let magnification = view.magnification
        if magnification != 1 { view.magnification = 1 }
        defer { if magnification != 1 { view.magnification = magnification } }
        guard await ScreenshotPage.install(in: view), var all = await ScreenshotPage.ask(view, "start(\(kind == .page))"), all.count == 8 else { throw Problem.page }
        let zoom = tab.zoom, step = CGSize(width: all[6], height: all[7])
        guard step.width >= 1, step.height >= 1 else { throw Problem.page }
        // At two pixels for each point, the least there is.
        func longest() -> CGFloat { Self.most / 4 / zoom / zoom / max(all[2], 1) }
        func starts(_ from: CGFloat, _ length: CGFloat, _ step: CGFloat) -> [CGFloat] { stride(from: 0, to: max(length - 0.5, 0.5), by: step).map { from + $0 } }

        // Pages load pictures, and add more of themselves, when these come into view.
        let first = starts(all[1], min(all[3], longest()), step.height)
        if first.count > 1 {
            for (i, y) in first.enumerated() {
                picker.say(String(localized: "Loading the page…"), Double(i) / Double(first.count) / 3)
                guard !isOver, await ScreenshotPage.ask(view, "go(\(all[0]), \(y), \(i == 0), \(i == first.count - 1), \(i == first.count - 1 ? 3000 : 250))") != nil else { throw Problem.page }
            }
            guard let now = await ScreenshotPage.ask(view, "measure()"), now.count == 8 else { throw Problem.page }
            all = now
        }

        let height = min(all[3], longest().rounded(.down)), isCut = height < all[3] - 1
        let size = CGSize(width: (all[2] * zoom).rounded(), height: (height * zoom).rounded()), scale = Self.scale(for: size)
        guard size.width >= 1, size.height >= 1 else { throw Problem.page }
        guard let canvas = ScreenshotCanvas(width: Int(size.width * scale), height: Int(size.height * scale)) else { throw Problem.room }
        let rows = starts(all[1], height, step.height), columns = starts(all[0], all[2], step.width)
        for (i, y) in rows.enumerated() {
            for x in columns {
                picker.say(String(localized: "Taking the screenshot…"), (rows.count > 1 ? 1 / 3 : 0) + Double(i) / Double(rows.count) * 2 / 3)
                guard !isOver, let at = await ScreenshotPage.ask(view, "go(\(x), \(y), \(i == 0), \(i == rows.count - 1), 1000)") else { throw Problem.page }
                // The part of the view with what is wanted, in points.
                let seen = CGRect(x: at[0], y: at[1], width: step.width, height: step.height).intersection(CGRect(x: all[0], y: all[1], width: all[2], height: height))
                guard !seen.isEmpty else { continue }
                let part = CGRect(x: (all[4] + seen.minX - at[0]) * zoom, y: (all[5] + seen.minY - at[1]) * zoom, width: seen.width * zoom, height: seen.height * zoom).whole
                let image = try await draw(part, scale)
                guard !isOver else { throw Problem.page }
                let place = CGPoint(x: ((seen.minX - all[0]) * zoom * scale).rounded(), y: ((seen.minY - all[1]) * zoom * scale).rounded())
                canvas.draw(image, in: CGRect(origin: place, size: CGSize(width: image.width, height: image.height)))
            }
        }
        return (canvas, scale, isCut)
    }

    // MARK: Saving

    /// Written elsewhere first, so there is never half a picture in the folder.
    private func save(_ canvas: ScreenshotCanvas, _ scale: CGFloat, _ title: String) async throws -> URL {
        let downloads = browser.session.downloads, name = Self.name(title, .now)
        let draft = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString + ".png")
        guard await Task.detached(operation: { canvas.write(to: draft, scale: scale) }).value else {
            try? FileManager.default.removeItem(at: draft)
            throw Problem.room
        }
        // Moving never replaces a file. If another one took the name just now, there is a next one.
        for _ in 0..<3 {
            let file = downloads.free(name)
            if await Task.detached(operation: { (try? FileManager.default.moveItem(at: draft, to: file)) != nil }).value { return file }
        }
        try? FileManager.default.removeItem(at: draft)
        throw Problem.file
    }
    /// Such as `A page 2026-12-27 at 14.05.09.png`.
    static func name(_ title: String, _ time: Date) -> String {
        let clean = String(title.map { "/:\\".contains($0) ? "-" : $0.isNewline || $0.unicodeScalars.contains { $0.properties.generalCategory == .control } ? " " : $0 })
        var words = clean.split(separator: " ").joined(separator: " ")
        words = String(words.drop { $0 == "." || $0 == " " })
        // A name can have 255 bytes.
        while words.utf8.count > 150 { words.removeLast() }
        let f = DateFormatter()
        (f.locale, f.dateFormat) = (Locale(identifier: "en_US_POSIX"), "yyyy-MM-dd 'at' HH.mm.ss")
        return (words.isEmpty ? String(localized: "Screenshot") : words.trimmingCharacters(in: .whitespaces)) + " " + f.string(from: time) + ".png"
    }
}

extension CGRect {
    /// On whole points, without the sliver of the neighbours that `integral` would add.
    var whole: CGRect {
        let x = minX.rounded(), y = minY.rounded()
        return CGRect(x: x, y: y, width: max(1, maxX.rounded() - x), height: max(1, maxY.rounded() - y))
    }
}

extension Screenshot.Kind {
    var command: Command {
        switch self {
        case .area: .shotArea
        case .element: .shotElement
        case .visible: .shotVisible
        case .page: .shotPage
        }
    }
}
extension Command {
    static var shotArea: Self { .init(title: String(localized: "Screenshot of an Area…"), symbol: "rectangle.dashed", action: #selector(BrowserWindow.shootArea), key: "s", flags: [.command, .shift]) }
    static var shotElement: Self { .init(title: String(localized: "Screenshot of an Element…"), symbol: "cursorarrow.rays", action: #selector(BrowserWindow.shootElement)) }
    static var shotVisible: Self { .init(title: String(localized: "Screenshot of the Visible Part"), symbol: "macwindow", action: #selector(BrowserWindow.shootVisible)) }
    static var shotPage: Self { .init(title: String(localized: "Screenshot of the Full Page"), symbol: "arrow.up.and.down.text.horizontal", action: #selector(BrowserWindow.shootPage)) }
    static var shots: [Self] { [shotVisible, shotPage, shotElement, shotArea] }
}

extension BrowserWindow {
    @objc func shootArea(_ sender: Any?) { shoot(.area) }
    @objc func shootElement(_ sender: Any?) { shoot(.element) }
    @objc func shootVisible(_ sender: Any?) { shoot(.visible) }
    @objc func shootPage(_ sender: Any?) { shoot(.page) }
    func shoot(_ kind: Screenshot.Kind) {
        shot?.end()
        shot = Screenshot(kind, in: self)
    }
    /// Nothing if the item is about something else.
    func canShoot(_ action: Selector?) -> Bool? { Screenshot.Kind.allCases.first { $0.command.action == action }.map { Screenshot.can($0, selected) } }
}

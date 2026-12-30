import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// The list of downloads, hanging on their button in the toolbar.
final class DownloadsPanel: NSObject, NSPopoverDelegate {
    private weak var browser: BrowserWindow?
    let downloads: Downloads
    private let popover = NSPopover()

    init(_ browser: BrowserWindow) {
        (self.browser, downloads) = (browser, browser.session.downloads)
    }
    func show(from button: NSView) {
        let host = NSHostingController(rootView: DownloadsView(panel: self))
        host.sizingOptions = .preferredContentSize
        (popover.contentViewController, popover.behavior, popover.delegate, popover.animates) = (host, .transient, self, Motion.amount == .all)
        popover.hang(from: button)
        // For the keyboard, but only if the window has it.
        if browser?.window.isKeyWindow == true { host.view.window?.makeKey() }
        downloads.looked()
    }
    /// AppKit only tells of it later.
    func close() {
        popover.close()
        closed()
    }
    /// The button lets go as the list starts to go. `popoverDidClose` only comes once it has faded.
    func popoverWillClose(_ notification: Notification) { browser?.downloadsPanelClosing(self) }
    func popoverDidClose(_ notification: Notification) { closed() }
    private func closed() { browser?.downloadsPanelClosed(self) }
    #if DEBUG
    var window: NSWindow? { popover.contentViewController?.view.window }
    /// As a click elsewhere closes it, with the fade.
    func fadeAway() { popover.performClose(nil) }
    #endif

    // MARK: What it can do

    func open(_ item: Downloads.Item) {
        guard item.state == .done, let file = item.file else { return }
        close()
        NSWorkspace.shared.open(file)
    }
    func reveal(_ item: Downloads.Item) {
        guard let file = item.file else { return }
        close()
        NSWorkspace.shared.activateFileViewerSelecting([file])
    }
    func openFolder() {
        close()
        NSWorkspace.shared.open(downloads.folder)
    }
    func copyLink(_ item: Downloads.Item) {
        guard let link = item.link else { return }
        BrowserWindow.clipboard.clearContents()
        BrowserWindow.clipboard.writeObjects([link as NSURL])
        // Download managers look for words.
        BrowserWindow.clipboard.setString(link.absoluteString, forType: .string)
    }
    func openPage(_ item: Downloads.Item) {
        guard let page = item.page else { return }
        close()
        browser?.open(URLRequest(url: page), from: nil, select: true)
    }
}

extension BrowserWindow {
    @objc func showDownloads(_ sender: Any?) {
        // The press that closed it is not for opening it again.
        if let downloadsPanel { return downloadsPanel.close() }
        if let closed = downloadsButton.closed, closed >= downloadsButton.pressed - 0.05 { return }
        omnibox.dismiss()
        // The panel hangs on a button, which hidden bars have taken away.
        root?.showBars()
        let panel = DownloadsPanel(self)
        downloadsPanel = panel
        // There is no button while there is nothing, but the menu opens the list then too.
        bar.showDownloads()
        window.layoutIfNeeded()
        downloadsButton.isOpen = true
        panel.show(from: bar.anchor(downloadsButton))
    }
    /// An arrow drops from the pointer into the button, so that a download is seen to begin.
    func showDownloadStart() {
        bar.showDownloads()
        guard Motion.amount == .all, let root else { return }
        window.layoutIfNeeded()
        let button = bar.anchor(downloadsButton)
        guard button.window === window, !button.isHiddenOrHasHiddenAncestor else { return }
        let end = root.convert(NSPoint(x: button.bounds.midX, y: button.bounds.midY), from: button)
        var start = root.convert(window.mouseLocationOutsideOfEventStream, from: nil)
        if !root.bounds.contains(start) { start = NSPoint(x: root.bounds.midX, y: root.bounds.midY) }
        let side: CGFloat = 24
        let flyer = NSImageView(frame: NSRect(x: end.x - side / 2, y: end.y - side / 2, width: side, height: side))
        (flyer.image, flyer.contentTintColor, flyer.wantsLayer) = (Look.symbol("arrow.down.circle.fill", "", size: 20), .controlAccentColor, true)
        flyer.setAccessibilityElement(false)
        root.addSubview(flyer)
        let away = NSPoint(x: start.x - end.x, y: start.y - end.y)
        CATransaction.begin()
        CATransaction.setCompletionBlock { flyer.removeFromSuperview() }
        let flight = CAKeyframeAnimation(keyPath: "position")
        // It rises to the bar before it goes across, like something thrown.
        flight.values = [away, NSPoint(x: away.x * 0.55, y: away.y * 0.15), .zero].map { NSValue(point: $0) }
        (flight.isAdditive, flight.calculationMode) = (true, .cubic)
        let going = CAKeyframeAnimation(keyPath: "opacity")
        going.values = [0, 1, 1, 0.3]
        going.keyTimes = [0, 0.15, 0.8, 1]
        for one in [flight, going] {
            (one.duration, one.timingFunction, one.fillMode, one.isRemovedOnCompletion) = (0.55, CAMediaTimingFunction(name: .easeInEaseOut), .forwards, false)
            flyer.layer?.add(one, forKey: one.keyPath)
        }
        CATransaction.commit()
    }
    func downloadsPanelClosing(_ panel: DownloadsPanel) {
        if downloadsPanel === panel { downloadsButton.isOpen = false }
    }
    func downloadsPanelClosed(_ panel: DownloadsPanel) {
        guard downloadsPanel === panel else { return }
        (downloadsPanel, downloadsButton.isOpen, downloadsButton.closed) = (nil, false, ProcessInfo.processInfo.systemUptime)
        bar.showDownloads()
    }
}

// MARK: - Layout

struct DownloadsView: View {
    let panel: DownloadsPanel
    static let width: CGFloat = 360
    #if DEBUG
    /// The checks have no pointer of their own: the file with this name is shown as if it were under it.
    static var underPointer: String?
    #endif
    private static let row: CGFloat = 54

    var body: some View {
        let items = panel.downloads.items
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Text("Downloads").font(.headline).accessibilityAddTraits(.isHeader)
                Spacer()
                if items.contains(where: { $0.state != .running }) { Button("Clear", action: panel.downloads.clear).buttonStyle(.link).help("Remove finished downloads from the list. The files are kept.") }
                Button(action: panel.openFolder) { Image(systemName: "folder") }.buttonStyle(.borderless).help("Open Downloads Folder").accessibilityLabel("Open Downloads Folder")
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            Divider()
            if items.isEmpty {
                Text("Nothing downloaded since you opened the browser.").font(.callout).foregroundStyle(.secondary).padding(20)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) { ForEach(items) { DownloadRow(panel: panel, item: $0).frame(height: Self.row) } }.padding(6)
                }
                .frame(height: min(7.5 * Self.row, CGFloat(items.count) * Self.row + 12))
            }
        }
        .frame(width: Self.width)
        .fixedSize()
        .onExitCommand(perform: panel.close)
    }
}

private struct DownloadRow: View {
    let panel: DownloadsPanel
    let item: Downloads.Item
    @State private var isUnder = false

    /// Moved or deleted since.
    private var isGone: Bool { item.state == .done && item.file.map { !FileManager.default.fileExists(atPath: $0.path) } == true }

    var body: some View {
        HStack(spacing: 10) {
            picture.frame(width: 40, height: 40).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: item.name).lineLimit(1).truncationMode(.middle).strikethrough(isGone).foregroundStyle(isGone ? AnyShapeStyle(.secondary) : AnyShapeStyle(.primary))
                Text(verbatim: detail).font(.caption).lineLimit(1).foregroundStyle(isBad ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary)).monospacedDigit()
                if item.state == .running { ProgressView(value: item.fraction).progressViewStyle(.linear).controlSize(.small) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            action
        }
        .padding(.horizontal, 8)
        .frame(maxHeight: .infinity)
        .background { if isUnder { highlight } }
        .contentShape(.rect)
        .onHover { isUnder = $0 }
        .onTapGesture { if !isGone { panel.open(item) } }
        .onDrag { item.state == .done ? item.file.flatMap { NSItemProvider(contentsOf: $0) } ?? NSItemProvider() : NSItemProvider() }
        .contextMenu { menu }
        .help(item.state == .done && !isGone ? item.name : "")
        .accessibilityElement(children: .contain)
        #if DEBUG
        .onAppear { if item.name == DownloadsView.underPointer { isUnder = true } }
        #endif
    }

    /// Where it comes near a corner of the list, it curves as that does.
    @ViewBuilder private var highlight: some View {
        let fill = AnyShapeStyle(.quaternary.opacity(0.6))
        if #available(macOS 26, *) {
            ConcentricRectangle(corners: .concentric(minimum: 8), isUniform: false).fill(fill)
        } else {
            RoundedRectangle(cornerRadius: 8).fill(fill)
        }
    }

    @ViewBuilder private var picture: some View {
        if item.state == .done, !isGone, let preview = item.preview {
            Image(nsImage: preview).resizable().scaledToFit().clipShape(.rect(cornerRadius: 4)).overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(.separator))
        } else {
            Image(nsImage: icon).resizable().frame(width: 34, height: 34).opacity(item.state == .done && !isGone ? 1 : 0.5)
        }
    }

    @ViewBuilder private var action: some View {
        switch item.state {
        case .running: button("xmark.circle.fill", "Cancel Download") { panel.downloads.cancel(item) }
        case .done: if !isGone { button("magnifyingglass.circle", "Show in Finder") { panel.reveal(item) } }
        case .stopped, .failed: if item.canRetry { button("arrow.clockwise.circle", "Try Again") { panel.downloads.retry(item) } }
        }
    }
    private func button(_ symbol: String, _ name: LocalizedStringKey, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol).font(.system(size: 17)).foregroundStyle(.secondary) }
            .buttonStyle(.borderless).help(name).accessibilityLabel(name)
    }
    @ViewBuilder private var menu: some View {
        if item.state == .done, !isGone {
            Button("Open") { panel.open(item) }
            Button("Show in Finder") { panel.reveal(item) }
        }
        if item.state == .running { Button("Cancel Download") { panel.downloads.cancel(item) } }
        if item.link != nil { Button("Copy Download Link") { panel.copyLink(item) } }
        if item.page?.scheme?.hasPrefix("http") == true { Button("Open Page") { panel.openPage(item) } }
        if item.state != .running {
            Divider()
            if item.state == .done, !isGone { Button("Move to Trash") { panel.downloads.trash(item) } }
            Button("Remove from List") { panel.downloads.remove(item) }
        }
    }

    private var icon: NSImage {
        if item.state == .done, !isGone, let file = item.file { return NSWorkspace.shared.icon(forFile: file.path) }
        return NSWorkspace.shared.icon(for: UTType(filenameExtension: item.file?.pathExtension ?? "") ?? .data)
    }
    private var isBad: Bool { if case .failed = item.state { true } else { false } }
    private var detail: String {
        func bytes(_ count: Int64) -> String { count.formatted(.byteCount(style: .file)) }
        switch item.state {
        case .running:
            var parts = [item.total > 0 ? String(localized: "\(bytes(item.received)) of \(bytes(item.total))") : bytes(item.received)]
            if let rate = item.rate, rate >= 1 {
                parts.append(String(localized: "\(bytes(Int64(rate)))/s"))
                if item.total > item.received {
                    let left = Duration.seconds((Double(item.total - item.received) / rate).rounded(.up))
                    parts.append(String(localized: "\(left.formatted(.units(allowed: [.hours, .minutes, .seconds], width: .narrow, maximumUnitCount: 2))) left"))
                }
            }
            return parts.joined(separator: " · ")
        case .done:
            if isGone { return String(localized: "Moved or deleted") }
            return [bytes(item.total), item.source?.host()].compactMap(\.self).joined(separator: " · ")
        case .stopped: return String(localized: "Cancelled")
        case .failed(let reason): return reason
        }
    }
}

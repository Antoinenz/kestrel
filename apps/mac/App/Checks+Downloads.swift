#if DEBUG
import AppKit

/// The list of downloads and their button.
extension Checks {
    func downloadsList() async {
        defer { try? FileManager.default.removeItem(at: folder); BrowserWindow.clipboard.releaseGlobally() }
        let (window, board) = windowForClicks(), downloads = session.downloads
        downloads.elsewhere = folder.appending(path: "Downloads")
        try! FileManager.default.createDirectory(at: downloads.folder, withIntermediateDirectories: true)
        window.window.layoutIfNeeded()
        let button = window.downloadsButton
        func isThere(_ name: String) -> Bool { FileManager.default.fileExists(atPath: downloads.folder.appending(path: name).path) }
        await load("article", "Article", in: window)
        expect(button.isHidden, "there is no button while nothing was downloaded")

        _ = await js(window.selected!, "document.querySelector('#file').click()")
        await until("a file arrives") { downloads.items.first?.state == .done }
        let done = downloads.items[0]
        expect(done.received == 10 && done.total == 10 && done.source?.path() == "/notes", "with its size and where it came from: \(done.received) of \(done.total)")
        expect(done.link == done.source && done.page?.path() == "/article", "and the page it was on: \(done.page as Any)")
        expect(!button.isHidden && button.progress == nil && button.contentTintColor == .controlAccentColor, "the button shows that there is something new")

        window.go(to: site.appending(path: "big"))
        await until("a large one is on its way") { downloads.items.first?.state == .running && downloads.items[0].received > 0 }
        let big = downloads.items[0]
        await until("the button shows how far it is") { button.progress.map { $0 > 0.2 && $0 < 0.3 } ?? false }
        expect(big.total == 4_000_000 && downloads.isRunning && isThere("big.bin"), "of a known size: \(big.received) of \(big.total)")
        expect(button.isRunning && button.image?.accessibilityDescription == String(localized: "Downloads"), "with a ring around the arrow")
        await picture(window, "96-downloads-ring")

        window.showDownloads(nil)
        guard let panel = window.downloadsPanel else { return expect(false, "the list opens") }
        expect(button.isOpen && !downloads.hasNews && button.contentTintColor == nil, "looking at it is enough to have seen what is new")
        expect(!NSApp.isActive, "without taking the keyboard from another app")
        await until("it shows how fast it comes") { big.rate != nil }
        for look in [NSAppearance.Name.aqua, .darkAqua] {
            NSApp.appearance = NSAppearance(named: look)
            try? await Task.sleep(for: .milliseconds(600))
            await picture(panel.window!, "96-downloads-\(look == .aqua ? "light" : "dark")")
        }
        await picture(window, "96-downloads-window")
        panel.copyLink(done)
        expect(board.string(forType: .URL) == done.link?.absoluteString && board.string(forType: .string) == done.link?.absoluteString, "the link can be copied")

        downloads.cancel(big)
        await until("cancelling stops it, and what is left of it goes") { big.state == .stopped && !isThere("big.bin") && !downloads.isRunning }
        expect(downloads.items.count == 2 && button.progress == nil, "and it stays in the list")
        expect(big.canRetry, "from where it can be tried again")
        downloads.retry(big)
        await until("which starts it anew, under its own name") { downloads.items.first?.state == .running && downloads.items.count == 2 && isThere("big.bin") }
        downloads.cancel(downloads.items[0])

        window.go(to: site.appending(path: "broken"))
        await until("one that breaks off says so, and leaves nothing behind") {
            if case .failed? = downloads.items.first?.state { !isThere("broken.bin") } else { false }
        }
        await picture(panel.window!, "96-downloads-ended")

        downloads.remove(done)
        expect(downloads.items.count == 2 && isThere("notes.txt"), "taking one off the list leaves the file")
        downloads.clear()
        expect(downloads.items.isEmpty && !button.isHidden, "a cleared list is still there while it is open")

        window.window.makeFirstResponder(nil)
        window.downloadsPanel?.close()
        let tabs = window.tabs.count
        panel.openPage(done)
        await until("the page a download came from can be opened") { window.tabs.count == tabs + 1 && window.selected?.title == "Article" }
        window.close(window.selected!)

        // Asked for from outside the frame that holds it, WebKit at times says nothing at all, neither yes nor no.
        downloads.patience = 1.5
        window.window.makeFirstResponder(nil)
        window.downloadsPanel?.close()
        window.go(to: site.appending(path: "framed"))
        await until("a page with a shut-off frame") { window.selected?.title == "Framed" && window.selected?.isLoading == false }
        var held: URL?
        await until("which holds a picture") {
            held = (await js(window.selected!, "return window.held ?? ''") as? String).flatMap(URL.init(string:))
            return held?.scheme == "blob"
        }
        if let held { window.download(held) }
        await until("asked for from outside, it arrives or says that it can’t, and does not wait for ever") {
            guard let first = downloads.items.first, first.source == held else { return false }
            return first.state != .running
        }
        downloads.clear()
        downloads.patience = 10

        // What a file looks like
        window.window.makeFirstResponder(nil)
        window.downloadsPanel?.close()
        window.go(to: site.appending(path: "article"))
        await until("a page is there") { window.selected?.title == "Article" && window.selected?.isLoading == false }
        _ = await js(window.selected!, """
            const c = document.createElement('canvas'); [c.width, c.height] = [320, 200];
            const g = c.getContext('2d'); g.fillStyle = '#1565c0'; g.fillRect(0, 0, 320, 200); g.fillStyle = '#ffca28'; g.fillRect(40, 40, 140, 120);
            const a = document.createElement('a'); a.href = c.toDataURL(); a.download = 'photo.png'; document.body.append(a); a.click()
            """)
        await until("a picture that arrives is shown as it looks") { downloads.items.first?.preview != nil }
        let shown = downloads.items.first?.preview?.size ?? .zero
        expect(shown.width == 40 && shown.height == 25, "in its own shape: \(shown)")
        DownloadsView.underPointer = "photo.png"
        window.showDownloads(nil)
        try? await Task.sleep(for: .milliseconds(700))
        await picture(window, "96-downloads-preview")
        DownloadsView.underPointer = nil
        window.downloadsPanel?.close()
        downloads.clear()
        window.showDownloads(nil)
        try? await Task.sleep(for: .milliseconds(300))
        await picture(panel.window!, "96-downloads-empty")
        window.showDownloads(nil)
        expect(window.downloadsPanel == nil && !button.isOpen && button.isHidden, "asking again closes it, and the button goes")
        window.showDownloads(nil)
        expect(window.downloadsPanel != nil && !button.isHidden, "the menu can open it with nothing in it")
        window.downloadsPanel?.fadeAway()
        expect(window.downloadsPanel != nil && !button.isOpen, "the button lets go while the list still fades")
        await until("and then it is gone") { window.downloadsPanel == nil }
        NSApp.appearance = nil
        print(failures == 0 ? "All fine" : "\(failures) wrong")
    }
}
#endif

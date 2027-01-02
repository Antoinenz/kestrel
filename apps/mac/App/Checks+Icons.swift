#if DEBUG
import AppKit

/// A site's picture, the pages that have another, and getting it anew.
extension Checks {
    func pageIcons() async {
        defer { try? FileManager.default.removeItem(at: folder) }
        AppDelegate.shared!.useForChecks(session)
        func solid(_ color: NSColor) -> Data {
            let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 32, pixelsHigh: 32, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
            NSGraphicsContext.saveGraphicsState()
            defer { NSGraphicsContext.restoreGraphicsState() }
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
            color.setFill()
            NSRect(x: 0, y: 0, width: 32, height: 32).fill()
            return bitmap.representation(using: .png, properties: [:])!
        }
        /// The colour in the middle of what is shown for this address.
        func shown(_ path: String, _ icons: Icons) -> String {
            guard let data = icons.icon(for: site.appending(path: path))?.tiffRepresentation, let bitmap = NSBitmapImageRep(data: data),
                  let c = bitmap.colorAt(x: bitmap.pixelsWide / 2, y: bitmap.pixelsHigh / 2)?.usingColorSpace(.sRGB) else { return "none" }
            switch (c.redComponent > 0.5, c.greenComponent > 0.5, c.blueComponent > 0.5) {
            case (true, false, false): return "red"
            case (false, true, false): return "green"
            case (false, false, true): return "blue"
            case (true, true, false): return "yellow"
            default: return "other"
            }
        }
        for (name, color) in [("main", NSColor.red), ("docs", .blue)] {
            TestSite.files["/\(name).png"] = solid(color)
            // Kept for long, so that only asking anew finds a new one.
            TestSite.rules["/\(name).png"] = "max-age=9999"
        }
        for (path, icon) in [("one", "main"), ("two", "docs"), ("three", "main")] {
            TestSite.files["/\(path)"] = Data("<title>\(path)</title><link rel=icon href=/\(icon).png><p>\(path)".utf8)
        }

        let window = session.newWindow(), icons = window.profile.icons
        window.go(to: site.appending(path: "one"))
        let one = window.selected!
        await until("a page has its icon") { shown("one", icons) == "red" }
        window.newTab(nil)
        window.go(to: site.appending(path: "two"))
        let two = window.selected!
        await until("another page of the site has its own") { shown("two", icons) == "blue" }
        expect(shown("one", icons) == "red" && shown("never", icons) == "red", "the first keeps its one, which is also for pages not seen yet")
        window.go(to: site.appending(path: "three"))
        await until("a page with the site's icon shows that") { two.title == "three" && !two.isLoading && shown("three", icons) == "red" }
        window.go(to: site.appending(path: "two"))
        await until("and back") { two.title == "two" && !two.isLoading }

        let folder = icons.folder!, again = Icons(folder: folder)
        expect(shown("one", again) == "red" && shown("two", again) == "blue", "all of it is still there after a restart")
        let list = (try? String(contentsOf: folder.appending(path: "pages.txt"), encoding: .utf8)) ?? ""
        expect(!list.isEmpty && !list.contains("two") && !list.contains("127.0.0.1"), "without a list of addresses on disk")

        // The site changes its pictures.
        TestSite.files["/main.png"] = solid(.green)
        TestSite.files["/docs.png"] = solid(.yellow)
        func reload(_ tab: Tab, _ path: String, fresh: Bool) async {
            window.select(tab)
            let asked = TestSite.asked["/\(path)"] ?? 0
            if fresh { window.reloadFresh(nil) } else { window.reloadPage(nil) }
            await until("\(path) is loaded again\(fresh ? ", without cache" : "")") { TestSite.asked["/\(path)"] == asked + 1 && !tab.isLoading }
            try? await Task.sleep(for: .milliseconds(700))
        }
        await reload(one, "one", fresh: false)
        expect(shown("one", icons) == "red" && TestSite.asked["/main.png"] == 1, "a plain reload keeps the picture that is here")
        await reload(one, "one", fresh: true)
        expect(shown("one", icons) == "green", "a reload without cache gets the new one")
        expect(shown("never", icons) == "green" && shown("three", icons) == "green", "for every page that showed the old one")
        expect(shown("two", icons) == "blue", "and leaves the page with its own alone")
        await reload(two, "two", fresh: true)
        expect(shown("two", icons) == "yellow", "which gets its new one when it is reloaded so")
        expect(shown("one", icons) == "green" && shown("three", icons) == "green", "leaving the other pages theirs")
        expect(shown("never", icons) == "yellow", "while pages not seen yet show what was reloaded last")
        expect(shown("one", Icons(folder: folder)) == "green" && shown("two", Icons(folder: folder)) == "yellow", "and that is kept")

        await reload(one, "one", fresh: true)
        expect(shown("never", icons) == "green", "a reload makes the page's picture the site's again, also if it is the same as before")
        icons.forget(page: site.appending(path: "two"))
        expect(shown("two", icons) == "green" && shown("two", Icons(folder: folder)) == "green", "a page taken out of the history has nothing of its own left")
        await reload(two, "two", fresh: false)
        expect(shown("two", icons) == "yellow" && shown("never", icons) == "green", "until it is seen again")
        await window.profile.delete(since: .distantPast, history: true, sites: false, files: false)
        expect(shown("two", icons) == "green" && !FileManager.default.fileExists(atPath: folder.appending(path: "pages.txt").path), "nor after deleting the history")

        // A private window writes nothing.
        let hidden = session.newWindow(isPrivate: true)
        hidden.go(to: site.appending(path: "two"))
        await until("a private window shows icons too") { shown("two", hidden.profile.icons) == "yellow" }
        expect(hidden.profile.icons.folder == nil, "from memory only")
        print(failures == 0 ? "All fine" : "\(failures) wrong")
    }
}
#endif

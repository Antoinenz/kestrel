#if DEBUG
import AppKit
import WebKit

/// Where the bars and the page are.
extension Checks {
    func layout() async {
        defer { try? FileManager.default.removeItem(at: folder) }
        let window = windowForClicks().0
        window.window.setContentSize(NSSize(width: 1240, height: 820))
        await load("article", "Article", in: window)
        await squarePage(window)
        print(failures == 0 ? "All fine" : "\(failures) wrong")
    }
    /// Only for this run. Nothing is written.
    private func set(_ values: [String: Any], _ window: BrowserWindow) {
        UserDefaults.standard.register(defaults: values)
        session.followSettings()
        window.root!.layoutSubtreeIfNeeded()
    }

    private func squarePage(_ window: BrowserWindow) async {
        let area = window.area, root = window.root!, before = area.frame
        set(["roundsPage": false], window)
        expect(area.frame == NSRect(x: 0, y: Look.header, width: root.bounds.width, height: root.bounds.height - Look.header), "a square page reaches the edges \(area.frame)")
        expect(area.layer?.cornerRadius == 0 && area.layer?.borderWidth == 0, "and has no corners of its own")
        if #available(macOS 27, *) {
            window.window.displayIfNeeded()
            let all = window.selected!.webView!.effectiveCornerRadii
            expect(all?.topLeft == 0 && all?.bottomRight ?? 0 > 0, "its scrollbar still ends where the window curves \(all?.topLeft ?? -1) \(all?.bottomRight ?? -1)")
        }
        await picture(window, "200-square")
        set(["showsOutline": false], window)
        await picture(window, "201-square-no-line")
        set(["tabsAtSide": true, "showsOutline": true], window)
        expect(area.frame.maxX == root.bounds.width && area.frame.maxY == root.bounds.height && area.frame.minX == Look.gap * 2 + 200, "also beside the tabs \(area.frame)")
        area.pointer = { NSPoint(x: 400, y: 100) }
        area.showLink(URL(string: "https://example.com/a/link"))
        await picture(window, "202-square-side")
        area.showLink(nil)
        set(["tabsAtSide": false, "roundsPage": true], window)
        expect(area.frame == before && area.layer?.cornerRadius ?? 0 > 0 && area.layer?.borderWidth == 1, "and round again")
    }
}
#endif

#if DEBUG
import AppKit
import BrowserCore
import WebKit

extension Checks {
    /// How much is kept on disk, and how readily it is used. Checks otherwise keep nothing, so this uses a profile of
    /// its own and deletes it.
    func caching() async {
        defer { try? FileManager.default.removeItem(at: folder); UserDefaults.standard.removeObject(forKey: "caching") }
        UserDefaults.standard.removeObject(forKey: "caching")
        expect(Caching.model == 2, "WebKit keeps what a browser does (\(Caching.model.map(String.init) ?? "it does not say"))")
        Caching.less.apply()
        expect(Caching.model == 1, "or less, when told to")
        Caching.standard.apply()

        let info = try! session.profiles.add("Cache"), uuid = UUID(uuidString: info.data)!
        var window: BrowserWindow? = session.newWindow(in: info)
        func load(_ path: String, _ title: String) async {
            window!.go(to: site.appending(path: path))
            await until("\(path) shows “\(title)”") { window?.selected?.title == title && window?.selected?.isLoading == false }
        }
        TestSite.files["/large"] = Data(("<title>Large</title>" + String(repeating: "<!-- kept -->", count: 40_000)).utf8)
        TestSite.rules["/large"] = "max-age=9999"
        await load("large", "Large")
        let store = window!.profile.store
        await until("what is kept is listed with its size") { (await store.cachedSites())?.first { $0.name == "127.0.0.1" }.map { $0.bytes > 400_000 } == true }
        print("      ", (await store.cachedSites() ?? []).map { "\($0.name) \($0.bytes)" })

        let app = AppDelegate.shared!
        app.useForChecks(session)
        app.openSettings(.storage)
        try? await Task.sleep(for: .milliseconds(900))
        await picture(app.panels.window("Settings")!, "90-storage")
        app.panels.close("Settings")

        // Heavy caching
        TestSite.files["/news"] = Data("<title>Monday</title>".utf8)
        TestSite.rules["/news"] = "no-cache"
        await load("news", "Monday")
        await load("article", "Article")
        TestSite.files["/news"] = Data("<title>Tuesday</title>".utf8)
        await load("news", "Tuesday")
        await load("article", "Article")
        TestSite.files["/news"] = Data("<title>Wednesday</title>".utf8)
        UserDefaults.standard.set("heavy", forKey: "caching")
        let asked = TestSite.asked["/news"]
        await load("news", "Tuesday")
        expect(TestSite.asked["/news"] == asked, "with heavy caching the site is not asked")
        window!.selected!.reload()
        await until("but Reload asks") { window?.selected?.title == "Wednesday" && window?.selected?.isLoading == false }
        UserDefaults.standard.removeObject(forKey: "caching")
        // What has just arrived is written to disk a moment later, and would be back after deleting.
        try? await Task.sleep(for: .seconds(1))

        if let kept = await store.cachedSites()?.first(where: { $0.name == "127.0.0.1" }) { await store.removeFiles(of: kept) }
        await until("a site’s files can be deleted") { (await store.cachedSites())?.contains { $0.name == "127.0.0.1" } == false }

        // WebKit only deletes a store that nothing uses.
        window!.selected!.drop()
        window!.window.close()
        window = nil
        try? await Task.sleep(for: .seconds(1))
        try? await WKWebsiteDataStore.remove(forIdentifier: uuid)
        print(failures == 0 ? "All fine" : "\(failures) wrong")
    }
}
#endif

#if DEBUG
import AppKit
import BrowserCore
import CryptoKit
import WebKit

/// The Chrome Web Store, with a store and packages of the checks' own, and the adverts on Google's pages, with pages
/// that stand for them.
extension Checks {
    func chromeStore() async {
        defer { try? FileManager.default.removeItem(at: folder) }
        // The same server under another name, so that it is another site.
        let other = URL(string: "http://localhost:\(site.port!)")!
        (ChromeStore.host, ChromeStore.scheme) = ("localhost", "http")
        ChromeStore.package = { [site] in site.appending(path: "store/\($0).crx") }
        ChromeStore.newer = { [site] _, _ in site.appending(path: "store/update") }
        TestSite.files["/store/page"] = Data("<title>Store</title>An extension".utf8)

        let key = P256.Signing.PrivateKey(), publicKey = key.publicKey.derRepresentation
        let hash = Data(SHA256.hash(data: publicKey).prefix(16))
        let id = String(hash.flatMap { [$0 >> 4, $0 & 15] }.map { Character(UnicodeScalar(UInt8(ascii: "a") + $0)) })
        /// A package as the store would hand it out.
        func publish(_ version: String, also more: String = "") {
            let source = folder.appending(path: "source-\(version)"), zip = folder.appending(path: "source-\(version).zip")
            try! FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
            let manifest = """
                {"manifest_version": 3, "name": "Stamp", "version": "\(version)", "description": "Marks every page it can read with its version.",
                 "content_scripts": [{"matches": ["*://127.0.0.1/*"], "js": ["content.js"]}]\(more)}
                """
            try! Data(manifest.utf8).write(to: source.appending(path: "manifest.json"))
            try! Data("document.documentElement.dataset.stamp = '\(version)'".utf8).write(to: source.appending(path: "content.js"))
            let zipping = Process()
            (zipping.executableURL, zipping.currentDirectoryURL, zipping.arguments) = (URL(filePath: "/usr/bin/zip"), source, ["-qr", zip.path, "."])
            try! zipping.run()
            zipping.waitUntilExit()

            func number(_ n: Int) -> Data { withUnsafeBytes(of: UInt32(n).littleEndian) { Data($0) } }
            func field(_ tag: Int, _ value: Data) -> Data {
                var bytes = Data()
                for var n in [tag << 3 | 2, value.count] {
                    while n > 127 { (n, _) = (n >> 7, bytes.append(UInt8(n & 127 | 128))) }
                    bytes.append(UInt8(n))
                }
                return bytes + value
            }
            let files = try! Data(contentsOf: zip), signed = field(1, hash)
            let signature = try! key.signature(for: Data("CRX3 SignedData\0".utf8) + number(signed.count) + signed + files).derRepresentation
            let header = field(3, field(1, publicKey) + field(2, signature)) + field(10000, signed)
            TestSite.files["/store/\(id).crx"] = Data("Cr24".utf8) + number(3) + number(header.count) + header + files
            TestSite.files["/store/update"] = Data(#"<gupdate><app appid="\#(id)"><updatecheck status="ok" version="\#(version)"/></app></gupdate>"#.utf8)
        }

        let (window, _) = windowForClicks(), all = window.profile.extensions!
        let tab = window.selected!
        func open(_ address: URL, _ title: String) async {
            window.go(to: address)
            await until("\(title) loads") { tab.title == title && !tab.isLoading }
        }
        func text(_ script: String) async -> String { await js(tab, script) as? String ?? "nothing" }

        // What each site is told
        await open(site.appending(path: "article"), "Article")
        expect(await text("return `${navigator.userAgent.includes('Chrome/')} ${typeof window.chrome}`") == "false undefined", "other sites hear nothing of Chrome")
        await open(other.appending(path: "store/page"), "Store")
        let told = await text("return `${navigator.userAgent.includes('Chrome/1')} ${typeof chrome.webstorePrivate} ${navigator.userAgentData.brands.map(b => b.brand)}`")
        expect(told == "true object Chromium,Google Chrome", "the store is told that it talks to Chrome: \(told)")
        await open(site.appending(path: "article"), "Article")
        expect(await text("return `${navigator.userAgent.includes('Chrome/')} ${typeof navigator.userAgentData}`") == "false undefined", "and the next site is not")
        await open(other.appending(path: "store/page"), "Store")

        publish("1.0")
        func status() async -> String { await text("return await chrome.webstorePrivate.getExtensionStatus('\(id)')") }
        expect(await status() == "installable", "it can be added")

        // What the store's button does
        func press() async {
            _ = await js(tab, """
                window.answer = undefined
                chrome.webstorePrivate.beginInstallWithManifest3({ id: '\(id)' }, r => { window.answer = `${r}|${chrome.runtime.lastError?.message ?? ''}` })
                """)
        }
        func isRead() -> Bool { if case .read? = StoreQuestion.current?.state { window.window.attachedSheet != nil } else { false } }
        func hasFailed() -> Bool { if case .failed? = StoreQuestion.current?.state { window.window.attachedSheet != nil } else { false } }
        func answered() async -> String {
            await until("the store gets its answer") { await js(tab, "return window.answer ?? null") as? String != nil && window.window.attachedSheet == nil }
            return await text("return window.answer")
        }
        func versions() -> [String] { (try? FileManager.default.contentsOfDirectory(atPath: all.packages.appending(path: id).path)) ?? [] }

        await press()
        await until("it asks, with what arrived") { isRead() }
        if let sheet = window.window.attachedSheet { await picture(sheet, "97-store-ask") }
        expect(all.known.isEmpty, "and nothing is added before the answer")
        StoreQuestion.current?.press(.cancel)
        let no = await answered()
        expect(no == "user_cancelled|user_cancelled" && all.known.isEmpty && versions().isEmpty, "saying no adds nothing and leaves nothing behind: \(no) \(versions())")

        await press()
        await until("it asks again") { isRead() }
        StoreQuestion.current?.press(.add)
        let yes = await answered()
        expect(yes == "|" && all.running.count == 1 && all.troubles.isEmpty, "saying yes adds it: \(yes) \(all.troubles)")
        expect(all.known.first.map { $0.store == id && $0.version == "1.0" && $0.name == "Stamp" && $0.isOn } == true, "under its id from the store")
        expect(await status() == "enabled", "the store sees that it is here")
        let listed = await text("return (await chrome.management.getAll()).map(e => `${e.name} ${e.version} ${e.enabled}`).join()")
        expect(listed == "Stamp 1.0 true", "and lists it: \(listed)")
        func stamp(_ version: String, _ what: String) async {
            await open(site.appending(path: "article"), "Article")
            await until(what) { await js(tab, "return document.documentElement.dataset.stamp ?? null") as? String == version }
        }
        await stamp("1.0", "it runs in pages")

        // Newer versions
        publish("1.1")
        await all.update()
        expect(all.known.first?.version == "1.1" && versions() == ["1.1"], "a newer version that asks for no more takes its place: \(versions())")
        await stamp("1.1", "and runs")
        publish("1.2", also: #", "permissions": ["tabs", "offscreen"]"#)
        await all.update()
        expect(all.known.first?.version == "1.1" && all.known.first?.waiting == "1.2" && versions() == ["1.1"], "one that asks for more waits to be allowed: \(versions())")
        Task { await all.addFromStore(id, in: window.window) }
        await until("asking about it") { isRead() && StoreQuestion.current?.isUpdate == true }
        if let sheet = window.window.attachedSheet { await picture(sheet, "97-store-update") }
        if case .read(let package)? = StoreQuestion.current?.state { expect(package.missing == ["offscreen"], "and says what will not be there: \(package.missing)") }
        StoreQuestion.current?.press(.add)
        await until("after which it is here") { all.known.first?.version == "1.2" && all.known.first?.waiting == nil && all.running.count == 1 && versions() == ["1.2"] }

        // Removing, from the store's page
        await open(other.appending(path: "store/page"), "Store")
        _ = await js(tab, "window.gone = false; chrome.management.uninstall('\(id)', () => { window.gone = !chrome.runtime.lastError })")
        await until("removing asks") { window.window.attachedSheet != nil }
        if let sheet = window.window.attachedSheet { window.window.endSheet(sheet, returnCode: .alertFirstButtonReturn) }
        await until("and removes it, with its files") { await js(tab, "return window.gone") as? Bool == true && all.known.isEmpty && !FileManager.default.fileExists(atPath: all.packages.appending(path: id).path) }

        // Only saving it
        await press()
        await until("it asks") { isRead() }
        StoreQuestion.current?.press(.zip)
        let saved = await answered()
        let zip = session.downloads.items.first?.file
        let start = zip.flatMap { try? Data(contentsOf: $0).prefix(2) }
        expect(zip?.lastPathComponent == "Stamp 1.2.zip" && start == Data("PK".utf8), "the ZIP can be saved to the downloads: \(zip?.lastPathComponent ?? "none")")
        expect(saved == "user_cancelled|user_cancelled" && all.known.isEmpty && versions().isEmpty, "without adding it")
        expect(session.downloads.items.first?.state == .done && session.downloads.items.first?.total ?? 0 > 0, "and is in the list of downloads")

        // Packages that will not do
        var tampered = TestSite.files["/store/\(id).crx"]!
        tampered[tampered.count - 30] ^= 1
        TestSite.files["/store/\(id).crx"] = tampered
        await press()
        await until("one that was changed on the way is refused") { hasFailed() }
        if let sheet = window.window.attachedSheet { await picture(sheet, "97-store-refused") }
        StoreQuestion.current?.press(.cancel)
        _ = await answered()
        TestSite.files["/store/\(id).crx"] = nil
        await press()
        await until("and so is one the store does not send") { hasFailed() }
        StoreQuestion.current?.press(.cancel)
        _ = await answered()
        expect(all.known.isEmpty && versions().isEmpty, "and nothing is left of either: \(versions())")

        // Private windows
        let hidden = session.newWindow(isPrivate: true)
        hidden.go(to: other.appending(path: "store/page"))
        await until("the store loads in a private window") { hidden.selected?.title == "Store" && hidden.selected?.isLoading == false }
        let inPrivate = await js(hidden.selected, "return await chrome.webstorePrivate.isInIncognitoMode()") as? Bool
        let refused = await js(hidden.selected, "return await chrome.webstorePrivate.beginInstallWithManifest3({ id: '\(id)' })") as? String
        expect(inPrivate == true && refused == "user_cancelled" && hidden.window.attachedSheet == nil, "nothing is added from there")
        hidden.window.close()

        await adverts(window, other)
        print(failures == 0 ? "All fine" : "\(failures) wrong")
    }

    private func adverts(_ window: BrowserWindow, _ other: URL) async {
        let advert = "https://www.google.com/chrome/?brand=TEST&utm_source=here"
        TestSite.files["/adverts/notice"] = Data("<a href='\(advert)'>Yes</a>".utf8)
        TestSite.files["/adverts/frame"] = Data("Something else".utf8)
        let body = """
            <title>Search</title><a id=result href="https://www.google.com/chrome/">A result</a><p id=text>Words</p>
            <div id=card role=dialog>Switch? <a href="\(advert)">Yes</a></div>
            <div id=box><iframe src="\(site.absoluteString)/adverts/notice"></iframe></div>
            <div id=kept><iframe src="\(site.absoluteString)/adverts/frame"></iframe></div>
            """
        TestSite.files["/adverts/page"] = Data(body.utf8)
        TestSite.files["/chrome/page"] = Data(body.replacingOccurrences(of: "Search", with: "About").utf8)
        // Web views made from here on know these as Google's.
        (Adverts.sites, Adverts.notices) = (#"^(localhost|127\.0\.0\.1)$"#, site.absoluteString)
        window.profile.dropSpare()
        let shown = "return ['result', 'text', 'card', 'box', 'kept'].filter(id => document.getElementById(id).checkVisibility()).join()"
        let tab = window.open(URLRequest(url: other.appending(path: "adverts/page")), from: nil, select: true)
        await until("a page with adverts loads") { tab.title == "Search" && !tab.isLoading }
        await until("the card and the box around the frame go") { await js(tab, shown) as? String == "result,text,kept" }
        await picture(window, "97-adverts")
        tab.webView?.load(URLRequest(url: other.appending(path: "chrome/page")))
        await until("the page about that browser loads") { tab.title == "About" && !tab.isLoading }
        try? await Task.sleep(for: .seconds(1))
        expect(await js(tab, shown) as? String == "result,text,card,box,kept", "and is left as it is")
    }
}
#endif

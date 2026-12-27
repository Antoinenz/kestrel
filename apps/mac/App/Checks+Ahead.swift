#if DEBUG
import AppKit
import BrowserCore
import WebKit

extension Checks {
    /// The site the address field completes to is loaded before Return is pressed.
    func loadingAhead() async {
        defer { try? FileManager.default.removeItem(at: folder); UserDefaults.standard.removeObject(forKey: "preloadsTopHit") }
        let window = session.newWindow(), box = window.omnibox, core = window.profile.core
        window.window.setContentSize(NSSize(width: 1240, height: 820))
        box.isOffline = true
        var editor: NSTextView? { box.field.currentEditor() as? NSTextView }
        func type(_ text: String) { for letter in text { editor?.insertText(String(letter), replacementRange: NSRange(location: NSNotFound, length: 0)) } }
        func press(_ key: Selector) { editor?.doCommand(by: key) }
        let host = site.host()! + ":\(site.port!)"
        /// The history learns the page's title from a visit.
        func isVisited() -> Bool { core.recentPages(text: "", limit: 50).contains { $0.title == "Home" } }
        /// A new tab with the start of the address typed in it.
        func start(_ path: String) async -> Tab {
            window.newTab(nil)
            type(host + path)
            let tab = window.selected!
            await until("the field completes to it: \(box.field.stringValue)") { box.list.rows.first?.kind == .site }
            return tab
        }
        func settle() async { try? await Task.sleep(for: .milliseconds(900)) }

        let front = URL(string: site.absoluteString + "/")!
        // A page that wants the keyboard as soon as it is there
        TestSite.files["/"] = Data("<title>Home</title><input id=i autofocus><script>window.focus(); i.focus()</script>Home".utf8)
        TestSite.rules["/"] = "max-age=0"
        for _ in 0..<3 { core.recordVisit(url: site.absoluteString, title: "Before") }
        var asked = 0
        window.newTab(nil)
        var tab = window.selected!
        type("12")
        await until("a new tab loads the site before Return") { tab.ahead?.title == "Home" && tab.ahead?.isLoading == false }
        await settle()
        expect(tab.webView == nil && tab.url == nil && tab.title == "New Tab", "and looks as empty as before [\(tab.title)]")
        expect(window.window.firstResponder === editor, "the page does not take the keyboard")
        expect(box.field.stringValue == host, "nor change what is typed [\(box.field.stringValue)]")
        expect(!isVisited(), "it is not in the history")
        await picture(window, "91-ahead")
        // The icon of a site that was never opened may be fetched from its front page too.
        asked = TestSite.asked["/"] ?? 0
        press(#selector(NSResponder.insertNewline))
        expect(tab.ahead == nil && tab.webView?.title == "Home" && window.window.firstResponder === tab.webView, "Return shows it at once, with the keyboard")
        expect(await js(tab, "return document.activeElement.id") as? String == "i", "in the field the page chose")
        await picture(window, "92-taken")
        await until("and then it is in the history") { isVisited() }
        await settle()
        expect(TestSite.asked["/"] == asked, "without asking for it again (\(TestSite.asked["/"] ?? 0), \(asked))")
        expect(tab.url == front && tab.title == "Home", "the tab says where it is [\(tab.url?.absoluteString ?? "") \(tab.title)]")

        // Not wanted after all
        let loaded = tab
        tab = await start("")
        await until("loading ahead") { tab.ahead != nil }
        press(#selector(NSResponder.cancelOperation))
        expect(tab.ahead == nil && tab.webView == nil, "Escape gives it up")
        type("7")
        tab = await start("")
        await until("loading ahead") { tab.ahead != nil }
        window.select(loaded)
        expect(tab.ahead == nil, "so does another tab")
        window.openLocation(nil)
        editor?.selectAll(nil)
        asked = TestSite.asked["/"] ?? 0
        type(host)
        await settle()
        expect(loaded.ahead == nil && loaded.url == front && TestSite.asked["/"] ?? 0 == asked, "a tab with a page only connects")

        // What wants the user waits for Return
        for (path, page) in [("/ask", "<script>alert('Hello')</script>"),
                                   ("/mail", "<script>location.href='mailto:kea@example.com'</script>")] {
            TestSite.files[path] = Data("<title>Asks</title>\(page)".utf8)
            for _ in 0..<2 { core.recordVisit(url: site.appending(path: String(path.dropFirst())).absoluteString, title: "") }
        }
        for _ in 0..<2 { core.recordVisit(url: site.appending(path: "secret").absoluteString, title: "") }
        for _ in 0..<2 { core.recordVisit(url: site.appending(path: "notes").absoluteString, title: "") }
        for (path, what) in [("/ask", "a message"), ("/mail", "another app"), ("/secret", "a password"), ("/notes", "a file")] {
            let before = TestSite.asked[path] ?? 0
            tab = await start(path)
            await until("\(what): given up") { (TestSite.asked[path] ?? 0) > before || path == "/secret" ? tab.ahead == nil : false }
            await settle()
            expect(tab.ahead == nil && tab.webView == nil && window.window.attachedSheet == nil, "\(what): nothing is shown")
        }
        expect((try? FileManager.default.contentsOfDirectory(atPath: session.downloads.folder.path))?.isEmpty == true, "and nothing is downloaded")

        // A page with something to play is loaded anew
        for _ in 0..<2 { core.recordVisit(url: site.appending(path: "player").absoluteString, title: "") }
        tab = await start("/player")
        await until("loading ahead") { tab.hasMedia && tab.ahead?.isLoading == false }
        asked = TestSite.asked["/player"] ?? 0
        press(#selector(NSResponder.insertNewline))
        await until("a page with sound is loaded again") { tab.webView?.title == "Player" && tab.webView?.isLoading == false && TestSite.asked["/player"] == asked + 1 }
        await until("and plays") { await js(tab, "return document.getElementById('a').paused") as? Bool == false }

        // Switched off
        UserDefaults.standard.set(false, forKey: "preloadsTopHit")
        tab = await start("")
        await settle()
        expect(tab.ahead == nil, "and it can be switched off")

        // A search, with a search engine of our own
        UserDefaults.standard.register(defaults: ["searchEngine": "custom", "searchAddress": site.absoluteString + "/search?q=%s", "suggestionsAddress": ""])
        Settings.chooseEngine()
        session.followSettings()
        TestSite.files["/search"] = Data("<title>Results</title><input autofocus>Found".utf8)
        func found() -> Int { TestSite.asked["/search"] ?? 0 }
        window.newTab(nil)
        tab = window.selected!
        type("ke")
        await settle()
        expect(tab.ahead == nil && found() == 0, "two letters send nothing")
        type("a parrot")
        await until("results load while typing pauses") { tab.ahead?.title == "Results" && tab.ahead?.isLoading == false }
        expect(tab.webView == nil && window.window.firstResponder === editor && found() == 1, "out of sight, asked for once \(found())")
        press(#selector(NSResponder.insertNewline))
        await settle()
        expect(tab.webView?.title == "Results" && found() == 1 && tab.url?.query() == "q=kea+parrot", "Return shows them without asking again \(found()) \(tab.url?.absoluteString ?? "")")
        window.newTab(nil)
        tab = window.selected!
        for letter in "quick brown fox" { type(String(letter)); try? await Task.sleep(for: .milliseconds(60)) }
        await until("loading ahead") { tab.ahead?.isLoading == false }
        expect(found() == 2, "typing without a pause sends it once, at the end \(found())")
        press(#selector(NSResponder.cancelOperation))
        for (key, what) in [("preloadsSearches", "it can be switched off"), ("suggestsSearches", "and is off when the words are not sent while typing")] {
            UserDefaults.standard.set(false, forKey: key)
            window.newTab(nil)
            tab = window.selected!
            type("kakapo")
            await settle()
            expect(tab.ahead == nil && found() == 2, what)
            UserDefaults.standard.removeObject(forKey: key)
        }

        // A link under the pointer
        let elsewhere = URL(string: site.absoluteString.replacingOccurrences(of: "127.0.0.1", with: "localhost") + "/other")!
        window.go(to: site.appending(path: "article"))
        await until("a page loads") { window.selected?.title == "Article" && window.selected?.isLoading == false }
        await settle()
        let page = window.selected!.webView!, before = (TestSite.connections, TestSite.asked["/other"] ?? 0)
        window.reach(elsewhere, from: page)
        await settle()
        expect(TestSite.connections > before.0 && TestSite.asked["/other"] ?? 0 == before.1, "connects to its server, and asks for nothing \(TestSite.connections - before.0)")
        UserDefaults.standard.set(false, forKey: "preconnectsLinks")
        let after = TestSite.connections
        window.reach(elsewhere, from: page)
        await settle()
        expect(TestSite.connections == after, "which can be switched off")
        UserDefaults.standard.removeObject(forKey: "preconnectsLinks")
        print(failures == 0 ? "All fine" : "\(failures) wrong")
    }
}
#endif

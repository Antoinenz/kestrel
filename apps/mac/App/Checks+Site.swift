#if DEBUG
import AppKit
import AVFoundation
import SwiftUI
import WebKit

/// What is said about a site, and what it may do.
extension Checks {
    func sitePanel() async {
        defer { try? FileManager.default.removeItem(at: folder); BrowserWindow.clipboard.releaseGlobally() }
        let (window, board) = windowForClicks(), profile = window.profile, key = site.siteKey!
        window.window.setContentSize(NSSize(width: 1240, height: 820))
        let elsewhere = await TestSite.start()
        TestSite.files["/many"] = Data("""
            <title>Many</title><style>body{font:16px system-ui;padding:20px}</style>Many things
            <script src=/kept.js></script><script>for (let i = 0; i < 300; i++) new Image().src = '/dot?' + i; new Image().src = '\(elsewhere)/dot'; window.ran = true</script>
            """.utf8)
        TestSite.files["/dot"] = Data("<svg xmlns='http://www.w3.org/2000/svg'/>".utf8)
        TestSite.files["/kept.js"] = Data("1".utf8)
        expect(Permission.allCases.allSatisfy { $0 == .location || Permission.offered.contains($0) }, "this WebKit leaves all of it to the app \(Permission.offered)")

        // The panel
        window.showSite(nil)
        expect(window.sitePanel == nil, "an empty tab has nothing to say")
        await load("many", "Many", in: window)
        let tab = window.selected!, start = CACurrentMediaTime()
        window.showSite(nil)
        guard let panel = window.sitePanel else { return expect(false, "the panel opens") }
        let took = CACurrentMediaTime() - start
        print("       it opens in \(Int(took * 1000)) ms the first time")
        expect(panel.name == key && panel.connection == .here && panel.certificate == nil && window.siteButton.isOpen, "with the name of the site, and where it comes from")
        await until("it learns what the page has loaded: \(panel.facts?.requests ?? 0)") { panel.facts.map { $0.requests > 250 && $0.time != nil } ?? false }
        if let facts = panel.facts {
            expect(facts.requests == 303 && facts.hosts.map(\.id) == [key, elsewhere.siteKey!] && facts.hosts[1].requests == 1, "every request, and from where \(facts.hosts)")
            expect(facts.bytes > 300 && facts.silent == 1 && !facts.isCut, "how much it was, and that one host keeps it to itself: \(facts.bytes), \(facts.silent)")
        }
        await until("and what it uses") { panel.megabytes > 0 && panel.load != nil }
        expect(!NSApp.isActive, "without taking the keyboard from another app")
        for look in [NSAppearance.Name.aqua, .darkAqua] {
            NSApp.appearance = NSAppearance(named: look)
            await picture(panel.window!, "95-site-\(look == .aqua ? "light" : "dark")")
        }
        await picture(window, "95-site-window")
        panel.showsHosts = true
        await picture(panel.window!, "95-site-hosts")
        window.siteButton.performClick(nil)
        await until("a second click closes it") { window.sitePanel == nil && !window.siteButton.isOpen }
        window.showSite(nil)
        window.sitePanel!.fadeAway()
        expect(window.sitePanel != nil && !window.siteButton.isOpen, "the button lets go while the panel still fades")
        await until("and then it is gone") { window.sitePanel == nil }

        // Choices that count at once
        let next = CACurrentMediaTime()
        window.showSite(nil)
        let later = CACurrentMediaTime() - next
        print("       and in \(Int(later * 1000)) ms the next time")
        window.sitePanel!.choose(.sound, .block)
        expect(tab.isSilent && profile.mutedSites == [key], "a site can be muted")
        window.sitePanel!.zoom(by: 1)
        expect(tab.zoom == 1.1 && tab.webView?.pageZoom == 1.1 && window.sitePanel!.zoom == 1.1, "and made larger")
        let second = window.open(URLRequest(url: site.appending(path: "other")), from: nil, select: false), foreign = window.open(URLRequest(url: elsewhere.appending(path: "other")), from: nil, select: false)
        await until("another tab of the site has the same size, one of another site has not") { second.webView?.pageZoom == 1.1 && !foreign.isLoading && foreign.webView?.pageZoom == 1 }
        window.setZoom(1.5, of: second)
        expect(tab.zoom == 1.5, "they keep it together")
        foreign.webView?.load(URLRequest(url: site.appending(path: "article")))
        await until("a tab that goes there takes it on") { foreign.title == "Article" && foreign.webView?.pageZoom == 1.5 }
        foreign.webView?.load(URLRequest(url: elsewhere.appending(path: "other")))
        await until("and leaves it behind") { foreign.title == "Other" && foreign.webView?.pageZoom == 1 }
        window.close(foreign)
        window.close(second)

        // Choices for the next time the page is loaded
        let current = window.sitePanel!
        current.choose(.scripts, .block)
        expect(current.needsReload, "the user is told when a choice needs the page to be loaded again")
        await picture(current.window!, "96-site-changed")
        current.reload()
        await until("without JavaScript the page's own script does not run") { !tab.isLoading && current.facts != nil && tab.webView?.title == "Many" && !current.needsReload }
        expect(await js(tab, "return window.ran") == nil, "it did not")
        await until("the browser can still look at the page") { (current.facts?.requests ?? 0) > 0 }
        current.choose(.scripts, nil)
        current.choose(.popups, .block)
        current.reload()
        await until("it runs again") { await self.js(tab, "return window.ran") as? Bool == true }
        let click = "document.body.insertAdjacentHTML('beforeend', '<a id=a target=_blank href=/other>x</a>'); return true"
        _ = await js(tab, click)
        /// As if after a click, which is when pages may open windows.
        func opens() async -> Bool { (try? await tab.webView?.evaluateJavaScript("window.open('/other') !== null")) as? Bool ?? false }
        let blocked = await opens()
        expect(!blocked && window.tabs.count == 1, "a page whose pop-ups are blocked opens none, not even after a click")
        do { _ = try await tab.webView!.evaluateJavaScript("document.querySelector('#a').click(); document.querySelectorAll('#a').length") } catch { print("       ", error) }
        await until("links for a new tab still work") { window.tabs.count == 2 }
        while window.tabs.count > 1 { window.close(window.tabs[1]) }
        for (choice, can) in [(Permission.Choice?.none, false), (.allow, true)] {
            window.choose(.popups, choice, at: key)
            tab.reload()
            await until("the page is there again") { !tab.isLoading && tab.rules[.popups] == choice }
            // By itself, long after any click.
            _ = await js(tab, "return await new Promise(done => setTimeout(() => { window.w = open('/other'); done(true) }, 1500))")
            try? await Task.sleep(for: .milliseconds(300))
            expect((window.tabs.count == 2) == can, "by itself it \(can ? "can open one if it is allowed to" : "opens none")")
            while window.tabs.count > 1 { window.close(window.tabs[1]) }
        }

        // Playing. Two seconds of silence, but with a sound track. macOS can interrupt what plays in a window that nobody sees,
        // which is not a refusal.
        TestSite.files["/play"] = Data("<title>Play</title><script>const a = new Audio('data:audio/wav;base64,\(Self.silence.base64EncodedString())'); a.loop = true; a.volume = 0.0001; a.play().then(() => document.title = 'Plays', e => document.title = e.name == 'NotAllowedError' ? 'Refused' : 'Plays')</script>".utf8)
        for (choice, title) in [(Permission.Choice.allow, "Plays"), (.block, "Refused")] {
            window.choose(.autoplay, choice, at: key)
            await load("play", title, in: window)
        }
        window.choose(.autoplay, .allow, at: key)
        let behind = window.open(URLRequest(url: site.appending(path: "play")), from: nil, select: false)
        await until("but nothing plays by itself in a tab that nobody has looked at") { behind.title == "Refused" }
        window.close(behind)

        await capture(window)
        if Permission.offered.contains(.location) {
            // Only refused here. An answer of yes would make macOS ask whoever uses this Mac.
            var asked = 0
            LocationQuestion.put = { asked += 1 }
            window.choose(.location, .block, at: key)
            let said = await js(tab, "return await new Promise(done => navigator.geolocation.getCurrentPosition(() => done('yes'), e => done(e.code + ' ' + e.message)))") as? String ?? "nothing"
            expect(said.hasPrefix("1 ") && asked == 0, "a page is refused the location without a question, also without one of macOS: \(said)")
        }

        // Kept, and taken back
        window.sitePanel?.close()
        await load("article", "Article", in: window)
        window.showSite(nil)
        expect(window.sitePanel!.choices[.sound] == .block && window.sitePanel!.zoom == 1.5, "the choices are for the whole site")
        session.storage.flush()
        let afterwards = try! Session(folder: folder), again = afterwards.profile(afterwards.current)
        expect(again.choice(.camera, at: key) == .allow && again.mutedSites == [key] && again.zoom(at: key) == 1.5, "they are there after a restart")
        let hidden = session.newWindow(isPrivate: true)
        hidden.go(to: site.appending(path: "article"))
        await until("a private page loads") { hidden.selected?.title == "Article" }
        hidden.showSite(nil)
        expect(hidden.sitePanel!.choices.isEmpty && hidden.sitePanel!.zoom == 1, "a private window knows nothing of them")
        hidden.sitePanel!.choose(.camera, .block)
        await picture(hidden.sitePanel!.window!, "97-site-private")
        session.storage.flush()
        expect(try! Session(folder: folder).profile(afterwards.current).choice(.camera, at: key) == .allow, "and what is chosen there stays there")
        hidden.window.close()
        window.sitePanel!.reset()
        expect(!window.sitePanel!.hasChoices && !tab.isSilent && tab.zoom == 1 && profile.mutedSites.isEmpty, "all of it can be taken back at once")
        window.sitePanel!.choose(.sound, .block)
        window.sitePanel!.zoom(by: 1)
        window.forgetChoices(since: .now.addingTimeInterval(3600))
        expect(tab.isSilent && tab.zoom == 1.1, "deleting browsing data leaves what was chosen before that time")
        window.forgetChoices(since: .now.addingTimeInterval(-3600))
        expect(!tab.isSilent && tab.zoom == 1 && profile.zoom(at: key) == nil, "and takes back what came later, in open tabs too")

        // The rest
        window.sitePanel!.copyLink()
        expect(board.string(forType: .string) == tab.url!.absoluteString && window.sitePanel == nil, "the link can be copied")
        window.showSite(nil)
        window.newTab(nil)
        expect(window.sitePanel == nil, "the panel goes when another tab is in front")
        window.close(window.selected!)
        let file = folder.appending(path: "page.html")
        try! Data("<title>File</title>Here".utf8).write(to: file)
        window.go(to: file)
        await until("a file opens") { tab.title == "File" && !tab.isLoading }
        window.showSite(nil)
        expect(window.sitePanel!.connection == .file && window.sitePanel!.permissions.isEmpty, "a file has nothing to be allowed")
        await picture(window.sitePanel!.window!, "98-site-file")
        window.go(to: URL(string: "http://127.0.0.1:1/")!)
        await until("a page that fails takes the panel away") { if case .failed = tab.trouble { window.sitePanel?.refresh(); return window.sitePanel == nil } else { return false } }
        window.showSite(nil)
        expect(window.sitePanel!.connection == .failed, "what is said about the next one is not about the page before it")
        window.sitePanel!.close()

        // From right to left
        await load("many", "Many", in: window)
        window.showSite(nil)
        await until("it is full") { window.sitePanel!.facts != nil }
        window.choose(.popups, .block, at: key)
        window.sitePanel!.refresh()
        let mirrored = NSWindow(contentViewController: NSHostingController(rootView: SiteView(panel: window.sitePanel!).environment(\.layoutDirection, .rightToLeft)))
        mirrored.isReleasedWhenClosed = false
        mirrored.orderBack(nil)
        await picture(mirrored, "99-site-mirrored")
        mirrored.close()
        print(failures == 0 ? "All fine" : "\(failures) wrong")
    }

    /// With WebKit's own stand-ins for camera and microphone, so macOS is never asked and nothing is recorded.
    private func capture(_ window: BrowserWindow) async {
        let tab = window.selected!, key = site.siteKey!
        guard let view = tab.webView, ["_setMockCaptureDevicesEnabled:", "_setMockCaptureDevicesPromptEnabled:"].allSatisfy({ view.configuration.preferences.responds(to: Selector(($0))) }) else { return print("       no stand-ins for the camera") }
        let preferences = view.configuration.preferences
        for name in ["mockCaptureDevicesEnabled", "mockCaptureDevicesPromptEnabled"] { preferences.setValue(true, forKey: name) }
        guard preferences.value(forKey: "mockCaptureDevicesEnabled") as? Bool == true else { return print("       no stand-ins for the camera") }
        await load("article", "Article", in: window)
        func ask(_ what: String) async -> String {
            await js(tab, "try { window.s = await navigator.mediaDevices.getUserMedia({ \(what): true }); return 'yes' } catch (e) { return e.name }") as? String ?? "nothing"
        }
        window.choose(.camera, .block, at: key)
        window.choose(.microphone, .block, at: key)
        for what in ["video", "audio"] { let said = await ask(what); expect(said == "NotAllowedError", "\(what) is refused without a question: \(said)") }
        window.choose(.camera, .allow, at: key)
        let said = await ask("video")
        expect(said == "yes", "and allowed without one: \(said)")
        await until("the panel knows that it is used") { tab.webView?.cameraCaptureState == .active }
        window.sitePanel?.close()
        window.showSite(nil)
        await until("it is marked there") { window.sitePanel?.inUse == [.camera] }
        await picture(window.sitePanel!.window!, "97-site-camera")
        window.sitePanel!.choose(.camera, .block)
        await until("taking it back stops it") { tab.webView?.cameraCaptureState == WKMediaCaptureState.none }
        let after = await ask("video")
        expect(after == "NotAllowedError", "and the page does not get it again: \(after)")
        window.sitePanel!.choose(.camera, .allow)
    }

    private static let silence: Data = {
        func number(_ n: Int, _ size: Int) -> Data { Data((0..<size).map { UInt8(n >> ($0 * 8) & 255) }) }
        let sound = Data((0..<16000).map { UInt8(128 + $0 % 2) })
        var file = Data("RIFF".utf8)
        file += number(36 + sound.count, 4)
        file += Data("WAVEfmt ".utf8)
        for (n, size) in [(16, 4), (1, 2), (1, 2), (8000, 4), (8000, 4), (1, 2), (8, 2)] { file += number(n, size) }
        file += Data("data".utf8)
        file += number(sound.count, 4)
        return file + sound
    }()
}
#endif

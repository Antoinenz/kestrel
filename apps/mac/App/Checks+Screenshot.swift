#if DEBUG
import AppKit
import WebKit

extension Checks {
    /// 100vh, sticky, fixed, lazy and hidden parts, and colours that say which part of a picture is which.
    private static let long = """
    <!doctype html><title>Long: a/b page</title><style>
    *{box-sizing:border-box} body{margin:0;font:16px system-ui} header{position:sticky;top:0;height:50px;background:#f00;z-index:2} .hero{height:100vh;background:#eef}
    .foot{position:fixed;bottom:0;left:0;right:0;height:40px;background:#00f;z-index:2} .chat{position:fixed;top:60px;right:10px;width:50px;height:50px;background:#0ff}
    .row{height:300px;border-bottom:1px solid #ccc;padding:20px} .late{content-visibility:auto;contain-intrinsic-size:auto 300px} img{width:60px;height:60px;display:block}
    #tall{height:2000px;background:linear-gradient(#ff0,#f0f)} #part{height:200px;width:300px;overflow:auto} #in{height:900px;background:linear-gradient(#0f0,#000)} #end{height:100px;background:#0a0;margin-bottom:40px}
    #small{width:200px;height:100px;background:#fa0;margin:20px}</style>
    <header></header><div class=foot></div><div class=chat></div><div class=hero><div id=small>Small</div><div id=part><div id=in></div></div><div id=host></div></div><div id=rows></div><div id=tall></div><div id=end></div>
    <script>for(let i=0;i<30;i++)rows.innerHTML+=`<div class="row ${i%2?'late':''}">Row ${i}<img loading=lazy src="/dot?${i}"></div>`;
    host.attachShadow({mode:'open'}).innerHTML='<b id=deep style="display:block;width:80px;height:30px;background:#123456"></b>'; scrollTo(0,0)</script>
    """
    private static let app = "<!doctype html><title>App</title><style>body{margin:0;height:100vh;display:flex;overflow:hidden}nav{width:150px;background:#333}main{flex:1;overflow:auto}</style><nav></nav><main><div style='height:3000px;background:#ff0'></div><div style='height:50px;background:#0a0'></div></main>"

    private struct Shot {
        let file: URL, image: CGImage
        private let pixels: [UInt8]
        init?(_ file: URL?) {
            guard let file, let source = CGImageSourceCreateWithURL(file as CFURL, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
            (self.file, self.image) = (file, image)
            var all = [UInt8](repeating: 0, count: image.width * image.height * 4)
            all.withUnsafeMutableBytes {
                CGContext(data: $0.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                          bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            }
            pixels = all
        }
        func at(_ x: Int, _ y: Int) -> Int {
            let x = x < 0 ? image.width + x : x, y = y < 0 ? image.height + y : y, i = (y * image.width + x) * 4
            guard x >= 0, y >= 0, x < image.width, y < image.height else { return -1 }
            return Int(pixels[i]) << 16 | Int(pixels[i + 1]) << 8 | Int(pixels[i + 2])
        }
        func isAt(_ x: Int, _ y: Int, _ color: Int) -> Bool { let c = at(x, y); return c >= 0 && [16, 8, 0].allSatisfy { abs((c >> $0 & 255) - (color >> $0 & 255)) < 6 } }
        /// How many rows of this column have the colour.
        func rows(_ x: Int, _ color: Int) -> Int { (0..<image.height).count { isAt(x, $0, color) } }
        var size: String { "\(image.width) × \(image.height)" }
    }
    private var saved: Set<URL> { Set((try? FileManager.default.contentsOfDirectory(at: session.downloads.folder, includingPropertiesForKeys: nil)) ?? []) }
    /// What arrives in the folder.
    private func shot(_ what: String, _ window: BrowserWindow, _ take: () async -> Void) async -> Shot? {
        let before = saved, start = ContinuousClock.now
        await take()
        await until(what) { window.shot == nil && !self.saved.subtracting(before).isEmpty }
        let file = saved.subtracting(before).first, shot = Shot(file)
        print("      ", shot?.size ?? "nothing", ContinuousClock.now - start, file?.lastPathComponent ?? "")
        if let file, let to = ProcessInfo.processInfo.environment["CHECK_PICTURES"] {
            let copy = URL(filePath: to).appending(path: "shot-\(what.replacing(" ", with: "-")).png")
            try? FileManager.default.removeItem(at: copy)
            try? FileManager.default.copyItem(at: file, to: copy)
        }
        return shot
    }

    func screenshots() async {
        defer { try? FileManager.default.removeItem(at: folder); BrowserWindow.clipboard.releaseGlobally() }
        TestSite.files["/long"] = Data(Self.long.utf8)
        let dot = NSImage(size: NSSize(width: 8, height: 8), flipped: false) { NSColor(srgbRed: 1, green: 0, blue: 1, alpha: 1).setFill(); $0.fill(); return true }
        TestSite.files["/dot"] = Picture.pack(dot.cgImage(forProposedRect: nil, context: nil, hints: nil)!, as: .png, quality: 1)
        TestSite.files["/app2"] = Data(Self.app.utf8)
        let (window, clipboard) = windowForClicks()
        expect(!window.validateMenuItem(Command.screenshot.item), "there is nothing to take in an empty tab")
        window.shoot(.page)
        expect(window.shot == nil, "nor does it start")
        await load("long", "Long: a/b page", in: window)
        let tab = window.selected!, view = tab.webView!
        await until("the page is there") { tab.isReady && !tab.isLoading }
        expect(window.validateMenuItem(Command.screenshot.item), "there is on a page")
        let share = window.menu().items.compactMap(\.submenu).first { names($0).contains(Command.save.title) }
        expect(share.map { names($0).filter { $0.contains("Screenshot") } == [Command.screenshot.title] && dead($0).isEmpty } == true, "one command takes them, under Save and Share")
        let file = NSApp.mainMenu!.items.compactMap(\.submenu).first { names($0).contains(Command.screenshot.title) }
        expect(file != nil, "and in the menu bar")
        let keys = NSApp.mainMenu!.items.compactMap(\.submenu).flatMap { $0.items + $0.items.flatMap { $0.submenu?.items ?? [] } }.filter { !$0.keyEquivalent.isEmpty }.map { "\($0.keyEquivalentModifierMask.rawValue) \($0.keyEquivalent)" }
        expect(keys.count { $0 == "\(Command.screenshot.flags.rawValue) s" } == 1, "the key is free")
        func picker() -> ScreenshotPicker? { window.root?.subviews.lazy.compactMap { $0 as? ScreenshotPicker }.first }
        func notice() -> ScreenshotNotice? { window.root?.subviews.lazy.compactMap { $0 as? ScreenshotNotice }.first }
        func ends(_ view: NSView?) -> [String] { view?.subviews.flatMap { [($0 as? NSTextField)?.stringValue].compactMap(\.self) + ends($0) } ?? [] }

        // What is seen
        let wide = await number(tab, "return document.documentElement.clientWidth"), high = Int(view.bounds.height), all = await number(tab, "return document.documentElement.scrollHeight")
        _ = await js(tab, "scrollTo(0, 700)")
        await until("it is scrolled") { await number(tab, "return scrollY") == 700 }
        if let shot = await shot("visible part", window, { window.shoot(.visible) }) {
            expect(shot.image.width == wide * 4 && shot.image.height == high * 4, "four pixels for each point: \(shot.size) for \(wide) × \(high)")
            expect(shot.isAt(20, 20, 0xff0000) && shot.isAt(20, -20, 0x0000ff), "from the header to the bar at the bottom")
            expect(shot.file.lastPathComponent.hasPrefix("Long- a-b page 20") && shot.file.pathExtension == "png", "named after the page and the time")
        }
        await until("a notice says so") { notice() != nil }
        await picture(window, "shot-notice")
        notice()?.copyPicture()
        expect(clipboard.data(forType: .png) != nil && clipboard.string(forType: .fileURL)?.hasPrefix("file:") == true, "it can be copied, as a picture and as a file")

        // All of it
        let before = await js(tab, "return document.documentElement.outerHTML") as? String
        if let shot = await shot("full page", window, { window.shoot(.page) }) {
            let s = shot.image.width / max(wide, 1)
            expect(s >= 2 && shot.image.width == wide * s && shot.image.height == all * s, "\(s) pixels for each point, and as long as the page (\(all))")
            expect(shot.isAt(20, -60 * s, 0x00aa00) && shot.isAt(20, -139 * s, 0x00aa00) && !shot.isAt(20, -141 * s, 0x00aa00), "the end of the page is at the end")
            expect(shot.isAt(20, 10, 0xff0000) && shot.rows(4, 0xff0000) == 50 * s, "the header is there once (\(shot.rows(4, 0xff0000)))")
            expect(shot.isAt(20, -10, 0x0000ff) && shot.rows(4, 0x0000ff) == 40 * s, "so is the bar at the bottom (\(shot.rows(4, 0x0000ff)))")
            expect(shot.rows(-20 * s, 0x00ffff) == 50 * s, "and what floats (\(shot.rows(-20 * s, 0x00ffff)))")
            let dots = shot.rows(50 * s, 0xff00ff)
            expect(abs(dots - 30 * 60 * s) < 60 * s, "each picture far down is in it (\(dots))")
            expect(shot.rows(600 * s, 0xeeeeff) == high * s, "100vh is as high as the window (\(shot.rows(600 * s, 0xeeeeff)))")
        }
        let lazy = await number(tab, "return [...document.images].filter(i => i.naturalWidth).length")
        expect(lazy == 30, "every picture was loaded (\(lazy))")
        expect(await number(tab, "return scrollY") == 700, "the page is back where it was")
        let after = await js(tab, "return document.documentElement.outerHTML") as? String
        expect(after == before, "and as it was")
        if let after, let before, after != before { print("      ", after.suffix(from: zip(after.indices, before.indices).first { after[$0] != before[$1] }?.0 ?? after.startIndex).prefix(200)) }

        // One element
        _ = await js(tab, "scrollTo(0, 0)")
        func rect(_ id: String) async -> NSRect {
            let r = await js(tab, "const r = \(id).getBoundingClientRect(); return [r.x, r.y, r.width, r.height]") as? [Double] ?? [0, 0, 0, 0]
            return NSRect(x: r[0], y: r[1], width: r[2], height: r[3])
        }
        func press(_ code: UInt16, _ key: Int, _ flags: NSEvent.ModifierFlags = []) {
            let text = String(UnicodeScalar(key)!)
            picker()?.keyDown(with: NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: window.window.windowNumber, context: nil, characters: text, charactersIgnoringModifiers: text, isARepeat: false, keyCode: code)!)
        }
        func mouse(_ type: NSEvent.EventType, _ x: CGFloat, _ y: CGFloat) -> NSEvent {
            NSEvent.mouseEvent(with: type, location: picker()!.convert(NSPoint(x: x, y: y), to: nil), modifierFlags: [], timestamp: 0, windowNumber: window.window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
        }
        /// Points at the middle of it and clicks.
        func pick(_ id: String, at point: NSPoint? = nil, wider: Int = 0) async -> Shot? {
            await shot("element \(id)", window) {
                window.shoot(.element)
                let r = await rect(id), at = point ?? NSPoint(x: r.midX, y: r.midY)
                picker()?.mouseMoved(with: mouse(.mouseMoved, at.x * tab.zoom * view.magnification, at.y * tab.zoom * view.magnification))
                await until("\(id) is found") { picker()?.box != nil }
                for _ in 0..<wider { let old = picker()?.box; press(126, NSUpArrowFunctionKey); await until("the arrow takes more") { picker()?.box != old } }
                if id == "small" { await picture(window, "shot-element-picker") }
                picker()?.mouseUp(with: mouse(.leftMouseUp, at.x * tab.zoom * view.magnification, at.y * tab.zoom * view.magnification))
            }
        }
        if let shot = await pick("small") {
            expect(shot.size == "800 × 400" && shot.isAt(2, 2, 0xffaa00) && shot.isAt(-3, -3, 0xffaa00), "only the element, without what marks it (\(shot.size))")
        }
        if let shot = await pick("host", at: NSPoint(x: 40, y: await rect("host").midY)) { expect(shot.size == "320 × 120" && shot.isAt(5, 5, 0x123456), "one inside a component (\(shot.size))") }
        if let shot = await pick("part", at: NSPoint(x: 100, y: 200)) {
            expect(shot.image.height == 900 * 4 && shot.isAt(5, 5, 0x00ff00) && shot.isAt(5, -5, 0), "what a small part of the page scrolls, all of it (\(shot.size))")
        }
        tab.zoom = 1.5
        try? await Task.sleep(for: .milliseconds(300))
        if let shot = await pick("small") { expect(shot.size == "1200 × 600" && shot.isAt(3, 3, 0xffaa00) && shot.isAt(-3, -3, 0xffaa00), "at another zoom (\(shot.size))") }
        tab.zoom = 1
        view.magnification = 2
        try? await Task.sleep(for: .milliseconds(300))
        if let shot = await pick("small", at: NSPoint(x: 100, y: 100)) { expect(shot.size == "800 × 400" && shot.isAt(3, 3, 0xffaa00) && view.magnification == 2, "pinched larger (\(shot.size))") }
        view.magnification = 1
        _ = await js(tab, "tall.scrollIntoView()")
        try? await Task.sleep(for: .milliseconds(300))
        if let shot = await pick("tall", at: NSPoint(x: 300, y: 300)) {
            let s = shot.image.width / max(wide, 1)
            expect(shot.image.height == 2000 * s && shot.isAt(20, 2, 0xffff00) && shot.isAt(20, -3, 0xff00ff), "one that is longer than the window (\(shot.size))")
            expect(shot.rows(4, 0xff0000) == 0 && shot.rows(4, 0x0000ff) == 0, "without what lies over it")
        }

        // An area
        _ = await js(tab, "scrollTo(0, 0)")
        try? await Task.sleep(for: .milliseconds(200))
        window.takeScreenshot(nil)
        expect(window.window.firstResponder === picker() && picker()?.kind == .area, "the keys go to the box")
        await until("the page says how far it goes") { picker()?.reach != nil }
        await picture(window, "shot-area-picker")
        let small = await rect("small")
        if let shot = await shot("area", window, {
            guard let over = picker() else { return }
            // Drawn beside the first box, then made smaller at its corner, then moved.
            over.mouseDown(with: mouse(.leftMouseDown, 5, 60))
            over.mouseDragged(with: mouse(.leftMouseDragged, 105, 160))
            over.mouseUp(with: mouse(.leftMouseUp, 105, 160))
            expect(over.box == NSRect(x: 5, y: 60, width: 100, height: 100), "a drag draws a box")
            over.mouseDown(with: mouse(.leftMouseDown, 105, 160))
            over.mouseDragged(with: mouse(.leftMouseDragged, 85, 120))
            over.mouseUp(with: mouse(.leftMouseUp, 85, 120))
            expect(over.box == NSRect(x: 5, y: 60, width: 80, height: 60), "its corner changes the size")
            over.mouseDown(with: mouse(.leftMouseDown, 45, 90))
            over.mouseDragged(with: mouse(.leftMouseDragged, 45 + small.minX - 5, 90 + small.minY - 60))
            over.mouseUp(with: mouse(.leftMouseUp, 45 + small.minX - 5, 90 + small.minY - 60))
            expect(over.box?.origin == small.origin, "and it can be moved")
            press(36, 13)
        }) { expect(shot.size == "320 × 240" && shot.isAt(1, 1, 0xffaa00) && shot.isAt(-2, -2, 0xffaa00), "Return takes what is in it (\(shot.size))") }
        let room = NSRect(x: 0, y: 0, width: 500, height: 400), box = NSRect(x: 100, y: 100, width: 100, height: 100)
        expect(ScreenshotPicker.drag(box, .init(x: -1), by: CGSize(width: 180, height: 0), in: room) == NSRect(x: 200, y: 100, width: 80, height: 100), "an edge can be pulled over the other one")
        expect(ScreenshotPicker.drag(box, .init(moves: true), by: CGSize(width: 900, height: -900), in: room) == NSRect(x: 400, y: 0, width: 100, height: 100), "the box stays on the page")

        // An area that is larger than the window: the page keeps still under it, and is scrolled
        _ = await js(tab, "scrollTo(0, 0); document.body.animate([{ outlineColor: 'red' }, { outlineColor: 'blue' }], { duration: 400, iterations: Infinity })")
        func moves() async -> String { await js(tab, "return document.getAnimations()[0]?.playState") as? String ?? "none" }
        window.takeScreenshot(nil)
        await until("the page says how far it goes") { picker()?.reach != nil }
        expect(await moves() == "paused", "nothing moves while an area is chosen")
        if let shot = await shot("tall area", window, {
            guard let over = picker() else { return }
            over.mouseDown(with: mouse(.leftMouseDown, 5, 10))
            over.mouseDragged(with: mouse(.leftMouseDragged, 305, 400))
            // The page moves on under the pointer, as with two fingers.
            over.scroll(by: CGSize(width: 0, height: 1500))
            await until("it is scrolled") { over.reach?.at.y == 1500 }
            over.mouseUp(with: mouse(.leftMouseUp, 305, 400))
            expect(over.box == NSRect(x: 5, y: -1490, width: 300, height: 1890), "the box stays where it is on the page \(over.box as Any)")
            await picture(window, "shot-area-tall")
            press(36, 13)
        }) { expect(shot.size == "1200 × 7560" && shot.rows(4, 0xff0000) == 160 && shot.rows(4, 0x0000ff) == 0, "and all of it is taken, with what is fixed left out (\(shot.size), \(shot.rows(4, 0xff0000)))") }
        expect(await number(tab, "return scrollY") == 1500, "the page stays where it was scrolled to")
        await until("and moves again") { await moves() == "running" }
        window.takeScreenshot(nil)
        await until("the page says how far it goes") { picker()?.reach != nil }
        picker()?.scroll(by: CGSize(width: 0, height: -800))
        await until("it is scrolled back") { await number(tab, "return scrollY") == 700 }
        press(53, 27)
        await until("and stays there after Esc") { await number(tab, "return scrollY") == 700 }

        // Leaving
        let count = saved.count
        window.shoot(.area)
        press(53, 27)
        expect(window.shot == nil && picker() == nil && window.window.firstResponder === view, "Esc ends it, and the page has the keys again")
        _ = await js(tab, "scrollTo(0, 700)")
        window.shoot(.page)
        await until("a long one is under way") { await number(tab, "return scrollY") != 700 }
        await picture(window, "shot-working")
        window.newTab(nil)
        expect(window.shot == nil && picker() == nil, "going to another tab ends it")
        try? await Task.sleep(for: .seconds(1))
        window.select(tab)
        await until("and the page is where it was") { await number(tab, "return scrollY") == 700 }
        expect(await js(tab, "return document.documentElement.outerHTML") as? String == before, "and as it was")
        expect(saved.count == count, "nothing was saved")

        // Too long
        Screenshot.most = CGFloat(wide * 3000 * 4)
        if let shot = await shot("cut", window, { window.shoot(.page) }) {
            expect(shot.image.height == 6000 && shot.image.width == wide * 2, "a page that is too long is cut (\(shot.size))")
            expect(ends(notice()).contains { $0.contains("end was cut off") }, "and the notice says so")
            await picture(window, "shot-cut")
        }
        Screenshot.most = 300_000_000

        // Others
        await load("app2", "App", in: window)
        if let shot = await shot("app", window, { window.shoot(.page) }) {
            expect(shot.isAt(5, 5, 0xffff00) && shot.isAt(5, -5, 0x00aa00) && shot.image.height % 3050 == 0, "a web app that scrolls a part of itself (\(shot.size))")
        }
        // Three pixels for each point stay sharp, also where the page is an odd number of points wide and high
        TestSite.files["/stripes"] = Data("<!doctype html><title>Stripes</title><style>body{margin:0;height:5000px;background:#fff}i{position:absolute;top:0;width:1px;height:200px;background:#000}</style><body><script>for(let x=0;x<400;x+=2)document.body.insertAdjacentHTML('beforeend',`<i style=left:${x}px></i>`)</script>".utf8)
        await load("stripes", "Stripes", in: window)
        let striped = window.selected!
        // As wide as the page itself is, which a scrollbar makes narrower than what it is seen in.
        func page() async -> Int { await number(striped, "return document.documentElement.clientWidth") }
        var content = window.window.contentLayoutRect.size
        if await page() % 2 == 0 { content.width += 1 }
        if Int(striped.webView!.bounds.height) % 2 == 0 { content.height += 1 }
        window.window.setContentSize(content)
        await until("the page is an odd number of points wide") { await page() % 2 == 1 }
        let odd = (width: await page(), height: Int(striped.webView!.bounds.height))
        if let shot = await shot("stripes", window, { window.shoot(.page) }) {
            let soft = stride(from: 0, to: 600, by: 37).reduce(0) { sum, y in sum + (0..<1200).count { !shot.isAt($0, y, $0 / 3 % 2 == 0 ? 0x000000 : 0xffffff) } }
            expect(odd.height % 2 == 1 && shot.image.width == odd.width * 3 && soft == 0, "no pixel is stretched: \(soft) are soft in \(shot.size), of a page seen at \(odd)")
        }
        await load("app2", "App", in: window)
        // Beside the part that scrolls, an area stays where it is on the screen
        window.takeScreenshot(nil)
        await until("the page says which part scrolls") { picker()?.reach?.seen.minX == 150 }
        if let over = picker() {
            func drawn(_ x: CGFloat) -> NSRect? {
                over.mouseDown(with: mouse(.leftMouseDown, x, 20))
                over.mouseDragged(with: mouse(.leftMouseDragged, x + 100, 120))
                over.mouseUp(with: mouse(.leftMouseUp, x + 100, 120))
                return over.box
            }
            let beside = drawn(20)
            over.scroll(by: CGSize(width: 0, height: 500))
            await until("it is scrolled") { over.reach?.at.y == 500 }
            expect(over.box == beside && beside == NSRect(x: 20, y: 20, width: 100, height: 100), "one beside it does not go with it \(over.box as Any)")
            let inside = drawn(300)
            over.scroll(by: CGSize(width: 0, height: 50))
            await until("it is scrolled on") { over.reach?.at.y == 550 }
            expect(inside == NSRect(x: 300, y: 20, width: 100, height: 100) && over.box == NSRect(x: 300, y: -30, width: 100, height: 100), "one in it does \(over.box as Any)")
        }
        press(53, 27)
        await window.sleep([tab])
        window.newTab(nil)
        await window.sleep([tab])
        expect(!Screenshot.can(.visible, tab), "a tab that sleeps has nothing to take")
        window.go(to: URL(string: "http://127.0.0.1:9/")!)
        await until("a page fails") { window.selected?.trouble != nil }
        expect(!window.validateMenuItem(Command.screenshot.item), "neither has an error")
        let hidden = session.newWindow(isPrivate: true)
        await load("long", "Long: a/b page", in: hidden)
        expect(await shot("private window", hidden) { hidden.shoot(.visible) } != nil, "private windows can save one too")
        expect(Screenshot.name("..", .now).hasPrefix("Screenshot 20") && Screenshot.name(String(repeating: "ü", count: 400), .now).utf8.count < 200, "every title makes a name")
        print(failures == 0 ? "All fine" : "\(failures) wrong")
    }
}
#endif

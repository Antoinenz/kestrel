import AppKit
import BrowserCore
import CryptoKit
import WebKit

/// The sites' small pictures. A site has one, and each page that was seen keeps its own, which for some differs. Kept
/// on disk too, so restored tabs have theirs before their page is loaded.
final class Icons {
    let folder: URL?
    /// A picture, and what it is called: the same bytes at the same site have the same name.
    private struct Icon { let name: String, image: NSImage }
    private var ofSite: [String: Icon] = [:]
    private var asked: Set<String> = []
    /// What the picture of each page is called. A page is known by a digest of its address, so that the file is no list
    /// of where the user has been.
    private var pages: [String: String] = [:]
    /// The same pages, those noted first at the front, to let them go when there are too many.
    private var noted: [String] = []
    private var pictures: [String: NSImage] = [:]
    private static let most = 4000

    init(folder: URL?) {
        self.folder = folder
        guard let list, let text = try? String(contentsOf: list, encoding: .utf8) else { return }
        var lines = 0
        for line in text.split(separator: "\n") {
            let one = line.split(separator: " ").map(String.init)
            guard one.count == 2 else { continue }
            if pages[one[0]] == nil { noted.append(one[0]) }
            pages[one[0]] = one[1]
            lines += 1
        }
        // A line is added for each change, so the file is written afresh once it has grown long.
        guard noted.count > Self.most || lines > 2 * Self.most else { return }
        for key in noted.dropLast(Self.most) { pages[key] = nil }
        noted = noted.suffix(Self.most)
        rewrite()
    }

    func icon(for url: URL?) -> NSImage? {
        guard let url, let host = url.host(), !host.isEmpty else { return nil }
        if !pages.isEmpty, let name = pages[Self.page(url)], let image = picture(name) { return image }
        return siteIcon(host)?.image
    }

    private func siteIcon(_ host: String) -> Icon? {
        if let one = ofSite[host] { return one }
        // Looks on disk once. A missing file would otherwise be looked for each time the tabs are drawn.
        guard asked.insert(host).inserted, let file = file(host), let data = try? Data(contentsOf: file), let image = Self.image(data) else { return nil }
        let one = Icon(name: Self.name(data, on: host), image: image)
        ofSite[host] = one
        return one
    }
    private func picture(_ name: String) -> NSImage? {
        if let image = pictures[name] { return image }
        guard let image = own(name).flatMap({ try? Data(contentsOf: $0) }).flatMap(Self.image) else { return nil }
        pictures[name] = image
        return image
    }

    /// Asks the page for its icon and fetches that. `isFresh` gets it from the site again, whatever is still here.
    func find(for view: WKWebView, at url: URL, isFresh: Bool = false) async {
        let script = "return document.querySelector('link[rel~=icon]')?.href ?? new URL('/favicon.ico', location).href"
        guard let host = url.host(), !host.isEmpty,
              let link = try? await view.callAsyncJavaScript(script, contentWorld: .defaultClient) as? String, let from = URL(string: link),
              // Not what another page said, that has come meanwhile.
              view.url.map(Self.page) == Self.page(url), let small = await small(from: from, isFresh: isFresh) else { return }
        keep(small, for: url, on: host, isFresh: isFresh)
    }

    /// Each address is fetched once while the app runs, however many pages name it.
    private var fetches: [URL: Task<Data?, Never>] = [:]
    private func small(from url: URL, isFresh: Bool) async -> Data? {
        if !isFresh, let one = fetches[url] { return await one.value }
        let web = OpenProfile.web
        let one = Task { () -> Data? in
            let request = URLRequest(url: url, cachePolicy: isFresh ? .reloadIgnoringLocalCacheData : .useProtocolCachePolicy)
            guard let (data, reply) = try? await web.data(for: request), (reply as? HTTPURLResponse)?.statusCode ?? 200 == 200 else { return nil }
            return Self.shrink(data)
        }
        fetches[url] = one
        return await one.value
    }

    private var seen: Set<String> = []
    private func keep(_ small: Data, for url: URL, on host: String, isFresh: Bool) {
        guard let image = Self.image(small) else { return }
        let name = Self.name(small, on: host), key = Self.page(url)
        // What a reload without cache showed to be out of date is so wherever else it is shown.
        var keys = [key]
        if isFresh, let old = pages[key], old != name { keys += pages.filter { $0.value == old && $0.key != key }.map(\.key) }
        if picture(name) == nil {
            pictures[name] = image
            write(small, to: own(name))
        }
        note(keys, name)
        // The site's own is that of the first page seen while the app runs, as a site may have got a new one.
        if seen.insert(host).inserted || isFresh {
            ofSite[host] = Icon(name: name, image: image)
            write(small, to: file(host))
        }
    }
    /// Adds to the file only what has changed, as this runs for every page.
    private func note(_ keys: [String], _ name: String) {
        var lines = ""
        for key in keys where pages[key] != name {
            if pages[key] == nil { noted.append(key) }
            pages[key] = name
            lines += "\(key) \(name)\n"
        }
        guard !lines.isEmpty, let list else { return }
        guard let file = try? FileHandle(forWritingTo: list) else { return write(Data(lines.utf8), to: list) }
        defer { try? file.close() }
        _ = try? file.seekToEnd()
        try? file.write(contentsOf: Data(lines.utf8))
    }

    /// Which pages were seen goes with the history.
    func forgetPages() {
        (pages, noted, pictures, fetches) = ([:], [], [:], [:])
        for url in [list, folder?.appending(path: "pages")].compactMap(\.self) { try? FileManager.default.removeItem(at: url) }
    }
    func forget(page url: URL) {
        let key = Self.page(url)
        guard pages.removeValue(forKey: key) != nil else { return }
        noted.removeAll { $0 == key }
        rewrite()
    }

    private var list: URL? { folder?.appending(path: "pages.txt") }
    private func own(_ name: String) -> URL? { folder?.appending(path: "pages/\(name).png") }
    private func rewrite() { write(Data(noted.compactMap { key in pages[key].map { "\(key) \($0)\n" } }.joined().utf8), to: list) }
    private func write(_ data: Data, to file: URL?) {
        guard let file else { return }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: file, options: .atomic)
    }

    private static func image(_ data: Data) -> NSImage? {
        guard let image = NSImage(data: data) else { return nil }
        image.size = NSSize(width: 16, height: 16)
        return image
    }
    private static func digest(_ data: Data) -> String { SHA256.hash(data: data).prefix(16).map { String(format: "%02x", $0) }.joined() }
    private static func name(_ data: Data, on host: String) -> String { digest(Data(host.utf8) + data) }
    /// The same page wherever in it one is.
    private static func page(_ url: URL) -> String { digest(Data(url.absoluteString.prefix { $0 != "#" }.utf8)) }

    // MARK: Sites that were never opened here

    /// When each was asked last. One that could not be reached is asked again after a while.
    private var tried: [String: ContinuousClock.Instant] = [:]
    private var waiting: [(site: URL, then: () -> Void)] = [], running = 0
    private nonisolated static let atOnce = 3, patience = Duration.seconds(600), memory: TimeInterval = 14 * 86400

    /// Fetches those that are not there yet, a few at a time, from the sites themselves and without cookies. Returns at once.
    func fetch(_ sites: [URL], _ then: @escaping () -> Void) {
        // Private windows ask nobody.
        guard folder != nil else { return }
        for site in sites {
            guard ["http", "https"].contains(site.scheme), let host = site.host(), ofSite[host] == nil,
                  tried[host].map({ .now - $0 > Self.patience }) ?? true else { continue }
            #if DEBUG
            // The checks have made-up histories, and leave real sites alone.
            if Session.isCheck, host != "127.0.0.1" { continue }
            #endif
            tried[host] = .now
            waiting.append((site, then))
        }
        fetchNext()
    }
    private func fetchNext() {
        while running < Self.atOnce, !waiting.isEmpty {
            let (site, then) = waiting.removeFirst()
            guard let host = site.host(), let file = file(host) else { continue }
            running += 1
            let web = OpenProfile.web
            Task(priority: .utility) { [weak self] in
                let small = await Self.fetch(site, host, to: file, with: web)
                guard let self else { return }
                running -= 1
                // Its page may have been opened meanwhile, and knows better.
                if ofSite[host] == nil, let small, let image = Self.image(small) {
                    ofSite[host] = Icon(name: Self.name(small, on: host), image: image)
                    then()
                }
                fetchNext()
            }
        }
    }

    /// An empty file stands for a site that has none, so that it is left alone for two weeks.
    @concurrent private static func fetch(_ site: URL, _ host: String, to file: URL, with web: URLSession) async -> Data? {
        if let old = try? FileManager.default.attributesOfItem(atPath: file.path), !isThere(file),
           let date = old[.modificationDate] as? Date, -date.timeIntervalSinceNow < memory { return nil }
        var hasAnswered = true
        /// No more than this many bytes of it, and where it was in the end.
        func get(_ url: URL, _ most: Int) async -> (Data, URL)? {
            if url.scheme == "data" { return (try? Data(contentsOf: url)).map { ($0, url) } }
            guard let (bytes, reply) = try? await web.bytes(from: url), let reply = reply as? HTTPURLResponse else { hasAnswered = false; return nil }
            defer { bytes.task.cancel() }
            if reply.statusCode >= 500 { hasAnswered = false }
            guard reply.statusCode == 200 else { return nil }
            var data = Data()
            do { for try await byte in bytes { data.append(byte); if data.count >= most { break } } } catch { hasAnswered = false; return nil }
            return (data, reply.url ?? url)
        }
        guard let usual = URL(string: "/favicon.ico", relativeTo: site), let front = URL(string: "/", relativeTo: site) else { return nil }
        var small = await get(usual, 1 << 20).flatMap { shrink($0.0) }
        // Then what its page names. Not if that leads elsewhere, such as to a place to sign in, whose icon it would be.
        if small == nil, let (page, at) = await get(front, 1 << 19), isSame(at.host(), host) {
            for link in links(in: String(decoding: page, as: UTF8.self)) {
                guard let url = URL(string: link, relativeTo: at), url.scheme == "data" || isSame(url.host(), host) else { continue }
                small = await get(url, 1 << 20).flatMap { shrink($0.0) }
                if small != nil { break }
            }
        }
        guard small != nil || hasAnswered else { return nil }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        // Not over one that has come meanwhile.
        if !isThere(file) { try? (small ?? Data()).write(to: file, options: .atomic) }
        return small
    }
    private nonisolated static func isThere(_ file: URL) -> Bool {
        (try? FileManager.default.attributesOfItem(atPath: file.path)[.size] as? Int) ?? 0 > 0
    }
    /// One of them is the other, or a part of it.
    private nonisolated static func isSame(_ one: String?, _ other: String) -> Bool {
        guard let one else { return false }
        func short(_ host: String) -> String { host.hasPrefix("www.") ? String(host.dropFirst(4)) : host }
        let a = short(one), b = short(other)
        return a == b || a.hasSuffix("." + b) || b.hasSuffix("." + a)
    }
    /// At most three, those for tabs before those for phones.
    nonisolated static func links(in page: String) -> [String] {
        let found = page.matches(of: /<link\s[^>]*>/.ignoresCase()).compactMap { link -> (isTab: Bool, link: String)? in
            func value(_ name: String) -> String? {
                guard let all = try? Regex<(Substring, Substring?, Substring?, Substring?)>("\\s\(name)\\s*=\\s*(?:\"([^\"]*)\"|'([^']*)'|([^\\s>\"']+))").ignoresCase().firstMatch(in: link.output)?.output else { return nil }
                return (all.1 ?? all.2 ?? all.3).map(String.init)
            }
            guard let kinds = value("rel")?.lowercased().split(separator: " "), let to = value("href"), !to.isEmpty else { return nil }
            guard kinds.contains("icon") || kinds.contains("apple-touch-icon") else { return nil }
            return (kinds.contains("icon"), to.replacing("&amp;", with: "&"))
        }
        return Array((found.filter(\.isTab) + found.filter { !$0.isTab }).map(\.link).prefix(3))
    }

    private func file(_ host: String) -> URL? { folder.map { Self.file(host, in: $0) } }
    private nonisolated static func file(_ host: String, in folder: URL) -> URL { folder.appending(path: host.replacing("/", with: "_") + ".png") }

    /// Takes over those of Safari, for the sites that have none here yet. Slow, so not on the main thread.
    nonisolated static func take(_ icons: [SiteIcon], from cache: URL, to folder: URL) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        DispatchQueue.concurrentPerform(iterations: icons.count) { i in
            let icon = icons[i], file = file(icon.host, in: folder)
            let name = Insecure.MD5.hash(data: Data(icon.id.utf8)).map { String(format: "%02X", $0) }.joined()
            guard !isThere(file), let data = try? Data(contentsOf: cache.appending(path: name)), let small = shrink(data) else { return }
            try? small.write(to: file, options: .atomic)
        }
    }
    /// There are new ones on disk.
    func lookAgain() { asked = [] }

    /// Sites send pictures of up to 512 points for a place of 16.
    private nonisolated static func shrink(_ data: Data) -> Data? {
        guard let image = NSImage(data: data), image.size.width > 0,
              let small = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 32, pixelsHigh: 32, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                           isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: small)
        NSGraphicsContext.current?.imageInterpolation = .high
        image.draw(in: NSRect(x: 0, y: 0, width: 32, height: 32))
        return small.representation(using: .png, properties: [:])
    }
}

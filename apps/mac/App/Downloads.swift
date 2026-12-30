import AppKit
import QuickLookThumbnailing
import WebKit

/// Files on their way to the Downloads folder, and those that have arrived since the app was opened.
@Observable final class Downloads: NSObject, WKDownloadDelegate {
    @Observable final class Item: Identifiable {
        enum State: Equatable { case running, done, stopped, failed(String) }
        fileprivate(set) var state = State.running
        fileprivate(set) var file: URL?
        /// What is in the file, if macOS can draw it. Only once it has arrived.
        fileprivate(set) var preview: NSImage?
        /// Bytes so far, and how many there will be if the server says.
        fileprivate(set) var received: Int64 = 0
        fileprivate(set) var total: Int64 = 0
        /// Bytes a second, evened out. Nothing until it was looked at twice.
        fileprivate(set) var rate: Double?
        let source: URL?
        /// The page it was started from.
        let page: URL?
        /// Where the bytes came from in the end, past any redirects.
        @ObservationIgnored fileprivate var answered: URL?
        /// For one that the user places themselves once it has arrived, gives where it went.
        @ObservationIgnored fileprivate var placing: ((URL) async -> URL?)?
        /// Nothing for a file the app put there itself.
        @ObservationIgnored fileprivate let download: WKDownload?
        /// The page's view it came from, which can start it again with the same logins.
        @ObservationIgnored fileprivate weak var view: WKWebView?
        @ObservationIgnored private var last: (at: TimeInterval, bytes: Int64)?
        @ObservationIgnored fileprivate let started = ProcessInfo.processInfo.systemUptime

        fileprivate init(_ download: WKDownload, page: URL?) {
            (self.download, view, source, self.page) = (download, download.webView, download.originalRequest?.url, page)
        }
        fileprivate init(_ file: URL, source: URL?) {
            (download, self.file, self.source, page) = (nil, file, source, source)
        }
        /// Where to get it again, for a download manager. Nothing for what only the page had.
        var link: URL? {
            guard download != nil, let url = answered ?? source, url.scheme?.hasPrefix("http") == true else { return nil }
            return url
        }
        /// Stopped before it had a file, it is called what its address says.
        var name: String {
            if let file { return file.lastPathComponent }
            if let last = source?.lastPathComponent, !["", "/"].contains(last), source?.scheme?.hasPrefix("http") == true { return last }
            return source?.host() ?? String(localized: "File")
        }
        var fraction: Double? { total > 0 ? min(1, Double(received) / Double(total)) : nil }
        var canRetry: Bool { view != nil && download?.originalRequest != nil }

        fileprivate func measure() {
            guard let download else { return }
            let now = ProcessInfo.processInfo.systemUptime, bytes = download.progress.completedUnitCount
            if let last, now - last.at > 0.1 {
                let speed = Double(max(0, bytes - last.bytes)) / (now - last.at)
                rate = rate.map { $0 * 0.7 + speed * 0.3 } ?? speed
            }
            if last.map({ now - $0.at > 0.1 }) != false { last = (now, bytes) }
            (received, total) = (bytes, max(0, download.progress.totalUnitCount))
        }
    }
    private(set) var items: [Item] = []
    /// One has arrived since the list was last looked at.
    private(set) var hasNews = false
    var isRunning: Bool { items.contains { $0.state == .running } }
    /// Of all that are running together. Nothing if one of them has no known size.
    var fraction: Double? {
        let running = items.filter { $0.state == .running }
        guard !running.isEmpty, running.allSatisfy({ $0.total > 0 }) else { return nil }
        return min(1, Double(running.reduce(0) { $0 + $1.received }) / Double(running.reduce(0) { $0 + $1.total }))
    }
    /// One per window, by window id.
    @ObservationIgnored var onChange: [Int64: () -> Void] = [:]
    var folder: URL { elsewhere ?? Settings.downloads }
    /// Checks put files elsewhere.
    @ObservationIgnored var elsewhere: URL?
    @ObservationIgnored private var watch: Task<Void, Never>?
    /// The checks have less of it.
    @ObservationIgnored var patience: TimeInterval = 10

    func add(_ download: WKDownload, page: URL?, placing: ((URL) async -> URL?)? = nil) {
        download.delegate = self
        let item = Item(download, page: page)
        item.placing = placing
        items.insert(item, at: 0)
        changed()
        follow()
    }
    /// A file the app has written there itself, which came from the web.
    func add(_ file: URL, from source: URL?) {
        let item = Item(file, source: source)
        items.insert(item, at: 0)
        arrived(item, file, from: source)
    }
    /// Looks at what is running twice a second, and only then.
    private func follow() {
        guard watch == nil else { return }
        watch = Task { [weak self] in
            while let self, isRunning {
                for item in items where item.state == .running { item.measure() }
                items.filter(isStuck).forEach(giveUp)
                changed()
                try? await Task.sleep(for: .milliseconds(500))
            }
            self?.watch = nil
        }
    }
    /// One that never gets an answer would look like it is arriving for as long as the app runs, and WebKit can leave one
    /// without a word. What the page holds is there at once or never. A server may take minutes to put a file together.
    private func isStuck(_ item: Item) -> Bool {
        item.state == .running && item.file == nil && ProcessInfo.processInfo.systemUptime - item.started > (isInPage(item) ? patience : patience * 30)
    }
    private func isInPage(_ item: Item) -> Bool { ["blob", "data"].contains(item.source?.scheme) }
    private func giveUp(_ item: Item) {
        item.state = .failed(isInPage(item) ? String(localized: "The page didn’t hand over the file") : String(localized: "The server didn’t answer"))
        Trail.add("download never started")
        Task { _ = await item.download?.cancel() }
    }
    func cancel(_ item: Item) {
        guard item.state == .running else { return }
        item.state = .stopped
        Task {
            _ = await item.download?.cancel()
            item.download?.progress.unpublish()
            discard(item)
            changed()
        }
    }
    /// What is left of one that did not arrive looks like the whole file, and is not. The name was free when it began.
    private func discard(_ item: Item) {
        if let file = item.file { try? FileManager.default.removeItem(at: file) }
    }
    func retry(_ item: Item) {
        guard let view = item.view, let request = item.download?.originalRequest else { return }
        view.startDownload(using: request) { [weak self] download in
            self?.items.removeAll { $0 === item }
            self?.add(download, page: item.page, placing: item.placing)
        }
    }
    func remove(_ item: Item) {
        guard item.state != .running else { return }
        items.removeAll { $0 === item }
        changed()
    }
    func trash(_ item: Item) {
        guard item.state == .done, let file = item.file else { return }
        NSWorkspace.shared.recycle([file])
        remove(item)
    }
    func clear() {
        items.removeAll { $0.state != .running }
        changed()
    }
    func looked() {
        guard hasNews else { return }
        hasNews = false
        changed()
    }
    private func changed() { onChange.values.forEach { $0() } }

    func download(_ download: WKDownload, decideDestinationUsing response: URLResponse, suggestedFilename: String) async -> URL? {
        guard let item = item(download), item.state == .running else { return nil }
        item.answered = response.url
        var name = suggestedFilename.split(separator: "/").last.map { String($0.drop { $0 == "." }) } ?? ""
        if name.isEmpty { name = "download" }
        // One that the user places arrives in a folder of its own first.
        if item.placing != nil {
            let aside = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
            try? FileManager.default.createDirectory(at: aside, withIntermediateDirectories: true)
            item.file = aside.appending(path: name)
            changed()
            return item.file
        }
        let file = free(name)
        item.file = file
        // Shows the progress in the Finder and on the Downloads folder in the Dock.
        let progress = download.progress
        (progress.kind, progress.fileOperationKind, progress.fileURL) = (.file, .downloading, file)
        progress.publish()
        changed()
        return file
    }

    /// `name.zip`, or `name 2.zip` if there is one already.
    func free(_ name: String) -> URL {
        let taken = Set(items.filter { $0.state == .running }.compactMap(\.file))
        let base = (name as NSString).deletingPathExtension, ending = (name as NSString).pathExtension
        for n in 1... {
            let file = folder.appending(path: n == 1 ? name : "\(base) \(n)" + (ending.isEmpty ? "" : "." + ending))
            if !taken.contains(file), !FileManager.default.fileExists(atPath: file.path) { return file }
        }
        return folder
    }
    private func item(_ download: WKDownload) -> Item? { items.first { $0.download === download } }

    func downloadDidFinish(_ download: WKDownload) {
        download.progress.unpublish()
        guard let item = item(download), let file = item.file else { return }
        guard let placing = item.placing else { return arrived(item, file, from: download.originalRequest?.url) }
        Task {
            let placed = await placing(file)
            try? FileManager.default.removeItem(at: file.deletingLastPathComponent())
            guard let placed else {
                items.removeAll { $0 === item }
                return changed()
            }
            (item.file, item.placing) = (placed, nil)
            arrived(item, placed, from: download.originalRequest?.url)
        }
    }
    private func arrived(_ item: Item, _ file: URL, from source: URL?) {
        var file = file
        // Makes the Mac ask before it opens a program from the web.
        var values = URLResourceValues()
        values.quarantineProperties = [kLSQuarantineTypeKey as String: kLSQuarantineTypeWebDownload as String,
                                       kLSQuarantineDataURLKey as String: source?.absoluteString ?? ""]
        try? file.setResourceValues(values)
        let size = (try? file.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
        (item.received, item.total) = (Int64(size), Int64(size))
        item.state = .done
        hasNews = true
        let wanted = QLThumbnailGenerator.Request(fileAt: file, size: CGSize(width: 40, height: 40), scale: 2, representationTypes: .thumbnail)
        QLThumbnailGenerator.shared.generateBestRepresentation(for: wanted) { picture, _ in
            guard let image = picture?.cgImage else { return }
            Task { @MainActor in item.preview = NSImage(cgImage: image, size: NSSize(width: image.width / 2, height: image.height / 2)) }
        }
        // The Downloads folder in the Dock bounces.
        DistributedNotificationCenter.default().post(name: Notification.Name("com.apple.DownloadFileFinished"), object: file.path)
        changed()
    }
    func download(_ download: WKDownload, didFailWithError error: any Error, resumeData: Data?) {
        download.progress.unpublish()
        // Stopping it is not a failure.
        guard let item = item(download), item.state == .running else { return }
        Trail.add("download failed", error)
        item.state = .failed(error.localizedDescription)
        discard(item)
        changed()
    }
}

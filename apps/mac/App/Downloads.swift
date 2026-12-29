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
        /// Nothing for a file the app put there itself.
        @ObservationIgnored fileprivate let download: WKDownload?
        /// The page's view it came from, which can start it again with the same logins.
        @ObservationIgnored fileprivate weak var view: WKWebView?
        @ObservationIgnored private var last: (at: TimeInterval, bytes: Int64)?

        fileprivate init(_ download: WKDownload) {
            (self.download, view, source) = (download, download.webView, download.originalRequest?.url)
        }
        fileprivate init(_ file: URL, source: URL?) {
            (download, self.file, self.source) = (nil, file, source)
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

    func add(_ download: WKDownload) {
        download.delegate = self
        items.insert(Item(download), at: 0)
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
                changed()
                try? await Task.sleep(for: .milliseconds(500))
            }
            self?.watch = nil
        }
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
            self?.add(download)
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
        let name = suggestedFilename.split(separator: "/").last.map { String($0.drop { $0 == "." }) } ?? ""
        let file = free(name.isEmpty ? "download" : name)
        guard let item = item(download), item.state == .running else { return nil }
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
        arrived(item, file, from: download.originalRequest?.url)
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

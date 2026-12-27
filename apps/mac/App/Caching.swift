import AppKit
import WebKit

/// How much of the web is kept on disk, and how readily it is used. WebKit has a size for apps and one for browsers,
/// and keeps to one for the whole app, so this is the same for all profiles. The calls that choose are not public:
/// without them, the size stays that of a browser.
enum Caching: String, CaseIterable {
    /// What an app gets: up to 75 MB for each profile.
    case less
    /// What a browser gets, and what macOS gives this one anyway: up to 1 GB for each profile. There is nothing larger.
    case standard
    /// The same room, and pages opened from the address field and bookmarks are shown from it without asking.
    case heavy

    var model: UInt32 { self == .less ? 1 : 2 }

    private typealias Choose = @convention(c) (UnsafeRawPointer, UInt32) -> Void
    private typealias Ask = @convention(c) (UnsafeRawPointer) -> UInt32
    private static func call<T>(_ name: String) -> T? { dlsym(UnsafeMutableRawPointer(bitPattern: -2), name).map { unsafeBitCast($0, to: T.self) } }
    /// The calls are asked for one of these, and don't look at it.
    private static let pool = WKWebViewConfiguration().value(forKey: "processPool") as AnyObject
    private static var context: UnsafeRawPointer { UnsafeRawPointer(Unmanaged.passUnretained(pool).toOpaque()) }

    /// What WebKit goes by now.
    static var model: UInt32? {
        let get: Ask? = call("WKContextGetCacheModel")
        return get.map { $0(context) }
    }
    func apply() {
        if let set: Choose = Self.call("WKContextSetCacheModel") { set(Self.context, model) }
    }
}

/// The files kept from one place, so that they need not be fetched again.
struct CachedSite: Identifiable {
    let name: String
    let bytes: Int
    fileprivate let record: WKWebsiteDataRecord
    var id: String { name }
}

extension WKWebsiteDataStore {
    private static let files: Set<String> = [WKWebsiteDataTypeDiskCache, WKWebsiteDataTypeMemoryCache]

    /// The largest first, by where the files came from. Nothing if WebKit does not say.
    func cachedSites() async -> [CachedSite]? {
        // Sizes are only told to who asks in a way that is not public.
        let selector = NSSelectorFromString("_fetchDataRecordsOfTypes:withOptions:completionHandler:")
        guard responds(to: selector), let method = method(for: selector) else { return nil }
        typealias Fetch = @convention(c) (AnyObject, Selector, NSSet, UInt, @escaping @convention(block) (NSArray) -> Void) -> Void
        let fetch = unsafeBitCast(method, to: Fetch.self)
        return await withCheckedContinuation { done in
            // 1 is for the sizes.
            fetch(self, selector, [WKWebsiteDataTypeDiskCache] as NSSet, 1) { records in
                MainActor.assumeIsolated {
                    let sites = records.compactMap { $0 as? WKWebsiteDataRecord }.map { CachedSite(name: $0.displayName, bytes: Self.bytes($0), record: $0) }
                    done.resume(returning: sites.sorted { ($1.bytes, $0.name) < ($0.bytes, $1.name) })
                }
            }
        }
    }
    private static func bytes(_ record: WKWebsiteDataRecord) -> Int {
        guard record.responds(to: NSSelectorFromString("_dataSize")), let size = record.value(forKey: "_dataSize") as? NSObject,
              size.responds(to: NSSelectorFromString("totalSize")) else { return 0 }
        return (size.value(forKey: "totalSize") as? NSNumber)?.intValue ?? 0
    }

    func removeFiles(of site: CachedSite) async { await removeData(ofTypes: Self.files, for: [site.record]) }
    func removeFiles() async { await removeData(ofTypes: Self.files, modifiedSince: .distantPast) }
}

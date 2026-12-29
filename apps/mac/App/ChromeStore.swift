import AppKit
import BrowserCore
import WebKit

/// The Chrome Web Store, in a browser that is not Chrome. Its pages are told that they talk to Chrome, and get the calls
/// that its own "Add to Chrome" button makes. No other site hears anything of this.
enum ChromeStore {
    static let home = URL(string: "https://chromewebstore.google.com/")!
    /// Checks put a store of their own here.
    static var host = "chromewebstore.google.com", scheme = "https"
    static var package: (String) -> URL? = { chromePackageAddress(id: $0).flatMap(URL.init(string:)) }
    /// Where to ask whether there is a newer one.
    static var newer: (_ id: String, _ version: String) -> URL? = { chromeUpdateAddress(id: $0, version: $1).flatMap(URL.init(string:)) }

    static func isStore(_ url: URL?) -> Bool { url?.scheme == scheme && url?.host() == host }

    static var agent: String {
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/\(chromeVersion()) Safari/537.36"
    }
    /// For the store's pages only, the request and what the page reads of itself. WebKit has no public way to change it
    /// for one page.
    static func dress(_ preferences: WKWebpagePreferences, for action: WKNavigationAction) {
        let set = NSSelectorFromString("_setCustomUserAgent:")
        if action.targetFrame?.isMainFrame == true, isStore(action.request.url), preferences.responds(to: set) { preferences.perform(set, with: agent) }
    }

    // MARK: What the pages are given

    /// Every web view gets these. They do nothing anywhere but in the store.
    static func install(into controller: WKUserContentController) {
        controller.addScriptMessageHandler(Answers(), contentWorld: .defaultClient, name: "chromeStore")
        controller.addUserScript(WKUserScript(source: relay, injectionTime: .atDocumentStart, forMainFrameOnly: true, in: .defaultClient))
        controller.addUserScript(WKUserScript(source: chrome, injectionTime: .atDocumentStart, forMainFrameOnly: true, in: .page))
    }

    /// Passes questions of the page on to the app, which only scripts apart from the page's own can reach. Also takes
    /// away the store's strip that says to switch to Chrome.
    private static var relay: String {
        """
        (() => {
          if (location.hostname !== '\(host)') return
          document.addEventListener('store-ask', async e => {
            const asked = JSON.parse(e.detail)
            let value = null
            try { value = await webkit.messageHandlers.chromeStore.postMessage(asked) } catch {}
            document.dispatchEvent(new CustomEvent('store-answer', { detail: JSON.stringify({ number: asked.number, value }) }))
          })
          const style = document.createElement('style')
          style.textContent = 'div[jscontroller]:has(button[jslog^="276336"]):not(:has(h1)) { display: none !important }'
          document.documentElement.append(style)
        })()
        """
    }

    /// As much of `chrome` as the store uses.
    private static var chrome: String {
        """
        (() => {
          if (location.hostname !== '\(host)') return
          const version = '\(chromeVersion())'
          let last = 0
          const waiting = new Map()
          document.addEventListener('store-answer', e => {
            const { number, value } = JSON.parse(e.detail)
            waiting.get(number)?.(value)
            waiting.delete(number)
          })
          const ask = (what, id) => new Promise(done => {
            waiting.set(++last, done)
            document.dispatchEvent(new CustomEvent('store-ask', { detail: JSON.stringify({ number: last, what, id }) }))
          })
          const runtime = {}
          // Chrome takes a function as the last argument, and gives back a promise without one.
          const method = work => (...args) => {
            const back = typeof args.at(-1) === 'function' ? args.pop() : null
            const answer = Promise.resolve(work(...args))
            if (!back) return answer
            answer.then(value => { try { back(value) } finally { delete runtime.lastError } })
          }
          const event = () => {
            const all = new Set()
            return { addListener: f => all.add(f), removeListener: f => all.delete(f), hasListener: f => all.has(f), tell: x => all.forEach(f => f(x)) }
          }
          const [onInstalled, onUninstalled, onEnabled, onDisabled] = [event(), event(), event(), event()]
          const list = () => ask('list')
          const find = async id => (await list())?.find(one => one.id === id)
          const webstorePrivate = {
            getExtensionStatus: method(id => ask('status', id)),
            beginInstallWithManifest3: method(async details => {
              const added = await ask('add', details.id)
              if (added) return ''
              runtime.lastError = { message: 'user_cancelled' }
              return 'user_cancelled'
            }),
            completeInstall: method(async id => { const one = await find(id); if (one) onInstalled.tell(one) }),
            isInIncognitoMode: method(() => ask('private')),
            getFullChromeVersion: method(() => ({ version_number: version })),
            getMV2DeprecationStatus: method(() => 'none'),
            getReferrerChain: method(() => ''),
            getBrowserLogin: method(() => ({ login: '' })),
            getStoreLogin: method(() => ''),
            setStoreLogin: method(() => undefined),
            getWebGLStatus: method(() => 'webgl_allowed'),
            isPendingCustodianApproval: method(() => false),
          }
          const management = {
            getAll: method(list),
            get: method(async id => {
              const one = await find(id)
              if (!one) runtime.lastError = { message: 'No such extension.' }
              return one
            }),
            uninstall: method(async id => {
              if (await ask('remove', id)) onUninstalled.tell(id)
              else runtime.lastError = { message: 'User canceled uninstall.' }
            }),
            setEnabled: method(async (id, on) => {
              await ask(on ? 'on' : 'off', id)
              const one = await find(id)
              if (one) (on ? onEnabled : onDisabled).tell(one)
            }),
            onInstalled, onUninstalled, onEnabled, onDisabled,
          }
          window.chrome = { runtime, webstorePrivate, management }
          const brands = [{ brand: 'Chromium', version: version.split('.')[0] }, { brand: 'Google Chrome', version: version.split('.')[0] }]
          const plain = { brands, mobile: false, platform: 'macOS' }
          const data = { ...plain, toJSON: () => plain, getHighEntropyValues: async () => ({ ...plain, uaFullVersion: version, fullVersionList: brands }) }
          Object.defineProperty(Navigator.prototype, 'userAgentData', { get: () => data, configurable: true })
          Object.defineProperty(Navigator.prototype, 'vendor', { get: () => 'Google Inc.', configurable: true })
        })()
        """
    }

    /// What the store asks of the app.
    private final class Answers: NSObject, WKScriptMessageHandlerWithReply {
        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) async -> (Any?, String?) {
            let from = message.frameInfo.securityOrigin
            guard message.frameInfo.isMainFrame, from.protocol == scheme, from.host == host, let tab = message.webView?.navigationDelegate as? Tab, let window = tab.owner,
                  let asked = message.body as? [String: Any], let what = asked["what"] as? String, let extensions = window.profile.extensions else { return (nil, nil) }
            // To a private window the store says that nothing can be added there.
            if what == "private" { return (window.profile.id == nil, nil) }
            if what == "list" {
                return (extensions.known.compactMap { one -> [String: Any]? in
                    one.store.map { ["id": $0, "name": one.name, "version": one.version ?? "", "enabled": one.isOn, "type": "extension", "mayDisable": true] }
                }, nil)
            }
            // The rest is about one extension.
            guard let id = asked["id"] as? String, chromePackageAddress(id: id) != nil else { return (nil, nil) }
            let one = extensions.known.first { $0.store == id }
            switch what {
            case "status": return (one.map { $0.isOn ? "enabled" : "disabled" } ?? "installable", nil)
            case "add":
                guard window.profile.id != nil, window.selected === tab else { return (false, nil) }
                return (await extensions.addFromStore(id, in: window.window), nil)
            case "remove":
                guard let one else { return (false, nil) }
                return (await extensions.askToRemove(one, in: window.window), nil)
            case "on" where one != nil: await extensions.turnOn(id)
            case "off" where one != nil: extensions.turnOff(id)
            default: break
            }
            return (true, nil)
        }
    }

    // MARK: Packages

    /// A package from the store, checked and unpacked, that nobody has agreed to yet.
    struct Package {
        let id: String
        /// As it arrived.
        let file: URL
        /// Its files, in a folder of the version's name.
        let folder: URL
        /// Permissions it asks for that will not be there.
        let missing: [String]
        /// Nothing if WebKit cannot read it.
        let read: WKWebExtension?
        let version: String
        var name: String { read?.displayName ?? id }

        /// Forgets what arrived. `keeping` the unpacked files, if the extension was added.
        func discard(keeping: Bool = false) {
            try? FileManager.default.removeItem(at: file)
            if !keeping { try? FileManager.default.removeItem(at: folder) }
        }
    }

    /// `folder` holds those of one profile.
    static func fetch(_ id: String, into folder: URL) async throws -> Package {
        guard let address = package(id) else { throw PackageError.NotAPackage }
        let (downloaded, answer) = try await OpenProfile.web.download(from: address)
        let files = FileManager.default
        let file = files.temporaryDirectory.appending(path: "extension-\(UUID().uuidString).crx")
        try files.moveItem(at: downloaded, to: file)
        do {
            // The store answers with nothing for one it no longer hands out.
            guard (answer as? HTTPURLResponse)?.statusCode == 200 else { throw PackageError.NotAPackage }
            let new = folder.appending(path: "\(id)/new-\(UUID().uuidString)")
            let missing = try await Task.detached { try chromeUnpack(package: file.path, id: id, folder: new.path) }.value
            var read = try? await WKWebExtension(resourceBaseURL: new)
            // Digits and dots, starting with a digit, so that the folder named after it stays inside.
            var version = String((read?.version ?? "0").filter { $0.isASCII && ($0.isNumber || $0 == ".") }.prefix(40))
            if version.first?.isNumber != true { version = "0" }
            var named = new.deletingLastPathComponent().appending(path: version)
            // One of this version is already in use, or was left behind.
            if files.fileExists(atPath: named.path) { named = new.deletingLastPathComponent().appending(path: named.lastPathComponent + "." + String(Int(Date.now.timeIntervalSince1970))) }
            try files.moveItem(at: new, to: named)
            if read != nil { read = try? await WKWebExtension(resourceBaseURL: named) }
            return Package(id: id, file: file, folder: named, missing: missing, read: read, version: version)
        } catch {
            try? files.removeItem(at: file)
            throw error
        }
    }

    /// Permissions of Chrome, in words.
    static func words(for missing: [String]) -> String {
        let words: [String: String] = [
            "offscreen": String(localized: "offscreen documents"), "sidePanel": String(localized: "the side panel"), "downloads": String(localized: "downloads"),
            "bookmarks": String(localized: "bookmarks"), "history": String(localized: "the history"), "identity": String(localized: "signing in with Google"),
            "notifications": String(localized: "notifications"), "userScripts": String(localized: "user scripts"), "tabGroups": String(localized: "tab groups"),
            "management": String(localized: "managing other extensions"), "debugger": String(localized: "the debugger"), "webRequestBlocking": String(localized: "blocking requests"),
            "proxy": String(localized: "the proxy settings"), "tabCapture": String(localized: "recording tabs"), "desktopCapture": String(localized: "recording the screen"),
            "pageCapture": String(localized: "saving pages"), "fontSettings": String(localized: "font settings"), "idle": String(localized: "knowing when you are away"),
            "sessions": String(localized: "recently closed tabs"), "topSites": String(localized: "frequently visited sites"), "search": String(localized: "searching"),
            "tts": String(localized: "reading aloud"), "privacy": String(localized: "privacy settings"), "contentSettings": String(localized: "site settings"),
            "gcm": String(localized: "push messages"), "power": String(localized: "keeping the Mac awake"), "browsingData": String(localized: "clearing browsing data"),
        ]
        return missing.map { words[$0] ?? $0 }.formatted(.list(type: .and))
    }
}

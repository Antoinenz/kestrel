import BrowserCore
import WebKit

/// Asks pages what their site is called, for the page of a new tab. The core remembers it.
final class SiteNames {
    /// Sites that have said it, and those whose manifest was looked at, while the app runs.
    private var known: Set<String> = [], read: Set<String> = []

    /// The name in the page itself, or that of the web app it belongs to.
    private static let ask = """
        const say = (key, name) => document.querySelector(`meta[${key}="${name}" i]`)?.content?.trim();
        return [say('name', 'application-name') || say('property', 'og:site_name') || say('name', 'og:site_name') || say('name', 'apple-mobile-web-app-title') || '',
                document.querySelector('link[rel~=manifest]')?.href ?? '']
        """

    func learn(from view: WKWebView, at url: URL, for core: Core) async {
        guard let host = url.host() else { return }
        let site = "\(host):\(url.port ?? 0)"
        // A page without a name is asked again the next time, because the next one may have it.
        guard !known.contains(site), let said = try? await view.callAsyncJavaScript(Self.ask, contentWorld: .defaultClient) as? [String], said.count == 2 else { return }
        var name = said[0]
        if name.isEmpty, read.insert(site).inserted, let from = URL(string: said[1]), let (data, _) = try? await OpenProfile.web.data(from: from) { name = Self.name(in: data) }
        guard !name.isEmpty else { return }
        known.insert(site)
        core.nameSite(url: url.absoluteString, name: name)
    }

    /// The short one can be cut off, so it is only taken if the other is too long for a tile.
    private static func name(in manifest: Data) -> String {
        struct App: Decodable { var name, short_name: String? }
        guard let app = try? JSONDecoder().decode(App.self, from: manifest) else { return "" }
        let names = [app.name, app.short_name].compactMap(\.self).filter { !$0.isEmpty }
        return names.first { $0.count <= 20 } ?? names.last ?? ""
    }
}

import AppKit
import BrowserCore

/// What the user can choose. Kept by macOS under these names; the settings window writes them (SettingsWindow.swift).
enum Settings {
    enum Look: String, CaseIterable { case system, light, dark }

    /// Called once, before anything reads them.
    static func start() {
        UserDefaults.standard.register(defaults: [
            "restoresTabs": true, "holdsToQuit": true, "caching": Caching.standard.rawValue, "preloadsTopHit": true, "preloadsSearches": true, "preconnectsLinks": true, "syncsBookmarks": true, "syncsHistory": true, "searchEngine": "duckduckgo", "updatesAutomatically": true, "suggestsSearches": true, "suggestsHistory": true,
            "showsWholeAddress": false, "showsStar": true, "showsExtensions": true, "showsProfile": true, "showsLinks": true, "showsOutline": true, "roundsPage": true, "hidesChromeAdverts": true, "showsSites": true, "tabsAtSide": false, "tabsInToolbar": false, "showsBookmarksBar": true, "hidesBars": false, "sideWidth": 200, "look": Look.system.rawValue,
        ])
        dress()
        chooseEngine()
        // Before there is a web view.
        caching.apply()
    }
    static var preloads: Bool { UserDefaults.standard.bool(forKey: "preloadsTopHit") }
    /// Only where the search engine gets the words while they are typed anyway, for its suggestions.
    static var preloadsSearches: Bool { UserDefaults.standard.bool(forKey: "preloadsSearches") && suggestsSearches }
    static var preconnectsLinks: Bool { UserDefaults.standard.bool(forKey: "preconnectsLinks") }
    static var caching: Caching { UserDefaults.standard.string(forKey: "caching").flatMap(Caching.init) ?? .standard }

    /// What it is called.
    private(set) static var engine = ""
    static func chooseEngine() {
        func text(_ name: String) -> String { UserDefaults.standard.string(forKey: name) ?? "" }
        engine = chooseSearchEngine(id: text("searchEngine"), results: text("searchAddress"), suggestions: text("suggestionsAddress"))
    }

    static func dress() {
        NSApp.appearance = switch Look(rawValue: UserDefaults.standard.string(forKey: "look") ?? "") {
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        default: nil
        }
    }

    /// Whether ⌘Q has to be held down.
    static var holdsToQuit: Bool { flag("holdsToQuit") }
    static var restoresTabs: Bool { flag("restoresTabs") }
    static var updatesAutomatically: Bool {
        get { flag("updatesAutomatically") }
        set { UserDefaults.standard.set(newValue, forKey: "updatesAutomatically") }
    }
    static var syncsBookmarks: Bool { flag("syncsBookmarks") }
    static var syncsHistory: Bool { flag("syncsHistory") }
    static var suggestsSearches: Bool { flag("suggestsSearches") }
    static var suggestsHistory: Bool { flag("suggestsHistory") }
    static var showsWholeAddress: Bool {
        get { flag("showsWholeAddress") }
        set { UserDefaults.standard.set(newValue, forKey: "showsWholeAddress") }
    }
    static var showsStar: Bool { flag("showsStar") }
    static var showsExtensions: Bool { flag("showsExtensions") }
    static var showsProfile: Bool { flag("showsProfile") }
    static var hidesChromeAdverts: Bool { flag("hidesChromeAdverts") }
    /// Where the link under the pointer leads.
    static var showsLinks: Bool { flag("showsLinks") }
    /// A thin line around the page.
    static var showsOutline: Bool { flag("showsOutline") }
    static var roundsPage: Bool { flag("roundsPage") }
    /// On new tabs.
    static var showsSites: Bool { flag("showsSites") }
    static var hasTabsAtSide: Bool {
        get { flag("tabsAtSide") }
        set { UserDefaults.standard.set(newValue, forKey: "tabsAtSide") }
    }
    /// Everything in one row. Being at the side goes before it, and going back from there leads here again.
    static var hasTabsInToolbar: Bool {
        get { flag("tabsInToolbar") && !hasTabsAtSide }
        set {
            UserDefaults.standard.set(newValue, forKey: "tabsInToolbar")
            if newValue { hasTabsAtSide = false }
        }
    }
    /// What new windows start with: how it was chosen last.
    static var showsBookmarksBar: Bool {
        get { flag("showsBookmarksBar") }
        set { UserDefaults.standard.set(newValue, forKey: "showsBookmarksBar") }
    }
    static var hidesBars: Bool {
        get { flag("hidesBars") }
        set { UserDefaults.standard.set(newValue, forKey: "hidesBars") }
    }
    static var sideWidth: CGFloat {
        get { UserDefaults.standard.double(forKey: "sideWidth") }
        set { UserDefaults.standard.set(newValue, forKey: "sideWidth") }
    }
    static var downloads: URL {
        UserDefaults.standard.string(forKey: "downloads").map { URL(filePath: $0, directoryHint: .isDirectory) }
            ?? FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0]
    }
    private static func flag(_ name: String) -> Bool { UserDefaults.standard.bool(forKey: name) }
}

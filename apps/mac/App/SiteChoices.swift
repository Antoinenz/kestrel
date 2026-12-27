import AppKit
import AVFoundation
import BrowserCore
import CoreLocation
import WebKit

/// What a site may do. Only what WebKit really leaves to the app. Pages in an app get no notifications, so there is nothing to
/// choose for those.
/// Kept by these names, so they must not change.
enum Permission: String, CaseIterable {
    case camera, microphone, location, popups, autoplay, scripts, sound

    /// Kept by these names too. No choice at all is what every site starts with.
    enum Choice: String { case allow, block }

    /// Some of these go through WebKit's private interface, which can change.
    static let offered: [Permission] = allCases.filter {
        switch $0 {
        case .popups: WKWebpagePreferences.instancesRespond(to: Selector(("_setPopUpPolicy:")))
        case .autoplay: WKWebpagePreferences.instancesRespond(to: Selector(("_setAutoplayPolicy:")))
        case .sound: Tab.canMute
        // Before macOS 27 WebKit had nobody on the Mac to ask where it is, and refused every page.
        case .location: if #available(macOS 27, *) { NSClassFromString("WebCLLocationManager") != nil } else { false }
        default: true
        }
    }
    var choices: [Choice?] { [.scripts, .sound].contains(self) ? [nil, .block] : [nil, .allow, .block] }
    /// WebKit takes these in when it starts to load a page.
    var needsReload: Bool { [.popups, .autoplay, .scripts].contains(self) }

    var name: String {
        switch self {
        case .camera: String(localized: "Camera")
        case .microphone: String(localized: "Microphone")
        case .location: String(localized: "Location")
        case .popups: String(localized: "Pop-ups")
        case .autoplay: String(localized: "Autoplay")
        case .scripts: String(localized: "JavaScript")
        case .sound: String(localized: "Sound")
        }
    }
    var symbol: String {
        switch self {
        case .camera: "video"
        case .microphone: "mic"
        case .location: "location"
        case .popups: "macwindow.on.rectangle"
        case .autoplay: "play.rectangle"
        case .scripts: "curlybraces"
        case .sound: "speaker.wave.2"
        }
    }
    func name(of choice: Choice?) -> String {
        switch (self, choice) {
        case (.sound, .block): String(localized: "Mute")
        case (.autoplay, .block): String(localized: "Never")
        case (_, .block): String(localized: "Block")
        case (.camera, nil), (.microphone, nil), (.location, nil): String(localized: "Ask")
        case (.popups, nil): String(localized: "After a Click")
        case (.autoplay, nil): String(localized: "Without Sound")
        default: String(localized: "Allow")
        }
    }

    private static let locator = CLLocationManager()
    /// macOS has its own say for the whole app, and nobody is asked here.
    var isRefusedByMac: Bool {
        switch self {
        case .camera, .microphone: [.denied, .restricted].contains(AVCaptureDevice.authorizationStatus(for: self == .camera ? .video : .audio))
        case .location: [.denied, .restricted].contains(Self.locator.authorizationStatus)
        default: false
        }
    }
}

/// Asks macOS whether the app may know where the Mac is. WebKit asks in a way that brings up no question there, and the page
/// then waits for an answer that never comes.
final class LocationQuestion: NSObject, @preconcurrency CLLocationManagerDelegate {
    private static let shared = LocationQuestion()
    /// Returns once macOS has an answer. The checks have their own, so that macOS asks nobody.
    static var put: () async -> Void = { await shared.ask() }
    private let manager = CLLocationManager()
    private var waiting: [CheckedContinuation<Void, Never>] = []

    private func ask() async {
        guard manager.authorizationStatus == .notDetermined else { return }
        await withCheckedContinuation { answer in
            waiting.append(answer)
            guard waiting.count == 1 else { return }
            manager.delegate = self
            manager.requestWhenInUseAuthorization()
            // On a Mac it is this that brings up the question.
            manager.startUpdatingLocation()
            // The page goes on without an answer at some point.
            DispatchQueue.main.asyncAfter(deadline: .now() + 60) { [weak self] in self?.done() }
        }
    }
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        if manager.authorizationStatus != .notDetermined { done() }
    }
    private func done() {
        manager.stopUpdatingLocation()
        waiting.forEach { $0.resume() }
        waiting = []
    }
}

extension URL {
    /// What choices are kept under: the host, and the port if there is one, because different servers can be behind them.
    var siteKey: String? {
        guard scheme == "https" || scheme == "http", let host = host()?.lowercased(), !host.isEmpty else { return nil }
        return port.map { "\(host):\($0)" } ?? host
    }
}

extension OpenProfile {
    private static let zoom = "zoom"

    func choice(_ permission: Permission, at site: String?) -> Permission.Choice? {
        site.flatMap { core.siteChoice(site: $0, name: permission.rawValue) }.flatMap(Permission.Choice.init)
    }
    func choose(_ permission: Permission, _ choice: Permission.Choice?, at site: String) {
        core.chooseForSite(site: site, name: permission.rawValue, value: choice?.rawValue)
        if permission == .sound { if choice == .block { mutedSites.insert(site) } else { mutedSites.remove(site) } }
    }
    func readMutedSites() { mutedSites = Set(core.sitesWith(name: Permission.sound.rawValue, value: Permission.Choice.block.rawValue)) }

    func zoom(at site: String) -> CGFloat? { core.siteChoice(site: site, name: Self.zoom).flatMap(Double.init).map { CGFloat($0) } }
    func setZoom(_ zoom: CGFloat, at site: String) { core.chooseForSite(site: site, name: Self.zoom, value: zoom == 1 ? nil : "\(Double(zoom))") }
}

extension BrowserWindow {
    private func others(at site: String) -> [Tab] { session.windows.filter { $0.profile === profile }.flatMap(\.tabs).filter { $0.url?.siteKey == site } }

    /// Takes effect at once where WebKit can do that.
    func choose(_ permission: Permission, _ choice: Permission.Choice?, at site: String) {
        guard permission != .sound else { return muteSite(site, choice == .block) }
        profile.choose(permission, choice, at: site)
        // A page that has the camera would otherwise keep it, and get it again without a question.
        guard choice == .block, permission == .camera || permission == .microphone else { return }
        for view in others(at: site).compactMap(\.webView) {
            if permission == .camera { view.setCameraCaptureState(.none) } else { view.setMicrophoneCaptureState(.none) }
        }
    }

    /// Takes back what was chosen for sites since then, also in the tabs that are open.
    func forgetChoices(since: Date) {
        profile.core.forgetSiteChoicesSince(start: Int64(since.timeIntervalSince1970))
        profile.readMutedSites()
        for tab in session.windows.filter({ $0.profile === profile }).flatMap(\.tabs) {
            tab.hush()
            if let site = tab.url?.siteKey { tab.zoom = profile.zoom(at: site) ?? 1 }
        }
        strip.reload()
    }

    /// All pages of a site have the same size, now and later.
    func setZoom(_ zoom: CGFloat, of tab: Tab) {
        tab.zoom = zoom
        guard let site = tab.url?.siteKey else { return }
        profile.setZoom(zoom, at: site)
        for other in others(at: site) where other.zoom != zoom { other.zoom = zoom }
    }
}

extension Tab {
    /// The size of the site it is at now. One that wakes keeps its own if there is none.
    func followZoom() {
        let site = webView?.url?.siteKey
        defer { zoomedSite = site }
        let new = site.flatMap { owner?.profile.zoom(at: $0) } ?? (saved == nil && site != zoomedSite ? 1 : zoom)
        if new != zoom { zoom = new }
    }

    /// Tells WebKit what the next page may do. Frames follow the page they are in.
    func dress(_ preferences: WKWebpagePreferences, for action: WKNavigationAction) {
        guard let profile = owner?.profile, let frame = action.targetFrame, let site = (frame.isMainFrame ? action.request.url : (webView ?? ahead)?.url)?.siteKey else {
            if action.targetFrame?.isMainFrame == true { nextRules = [:] }
            return
        }
        var rules: [Permission: Permission.Choice] = [:]
        for one in Permission.offered where one.needsReload { rules[one] = profile.choice(one, at: site) }
        // Nothing starts to play aloud in a tab that nobody has looked at yet.
        if rules[.autoplay] == .allow, self !== owner?.selected { rules[.autoplay] = nil }
        if rules[.scripts] == .block { preferences.allowsContentJavaScript = false }
        // WebKit's numbers: 1 allows, for playing 3 blocks. Blocked pop-ups are refused when the page asks for a window.
        if rules[.popups] == .allow { preferences.setValue(1, forKey: "popUpPolicy") }
        if let choice = rules[.autoplay] { preferences.setValue(choice == .allow ? 1 : 3, forKey: "autoplayPolicy") }
        if frame.isMainFrame { nextRules = rules }
    }

    /// Without an answer of the app WebKit asks the user, every time.
    func webView(_ webView: WKWebView, decideMediaCapturePermissionsFor origin: WKSecurityOrigin, initiatedBy frame: WKFrameInfo, type: WKMediaCaptureType) async -> WKPermissionDecision {
        if gaveUp(webView) { return .deny }
        return switch type {
        case .camera: answer([.camera], for: frame)
        case .microphone: answer([.microphone], for: frame)
        default: answer([.camera, .microphone], for: frame)
        }
    }
    @available(macOS 27, *)
    func webView(_ webView: WKWebView, requestGeolocationPermissionFor origin: WKSecurityOrigin, initiatedBy frame: WKFrameInfo) async -> WKPermissionDecision {
        // Many pages ask for it as soon as they load, also in a tab that nobody looks at.
        guard !gaveUp(webView), self === owner?.selected else { return .deny }
        let decision = answer([.location], for: frame)
        if decision != .deny { await LocationQuestion.put() }
        return decision
    }
    /// Only the page in front gets anything without a question, and only for itself, not for another site in a frame.
    private func answer(_ asked: [Permission], for frame: WKFrameInfo) -> WKPermissionDecision {
        let site = webView?.url?.siteKey, choices = asked.map { owner?.profile.choice($0, at: site) }
        if choices.contains(.block) { return .deny }
        let origin = frame.securityOrigin, from = origin.port == 0 ? origin.host : "\(origin.host):\(origin.port)"
        return choices.allSatisfy { $0 == .allow } && from.lowercased() == site && self === owner?.selected ? .grant : .prompt
    }
}

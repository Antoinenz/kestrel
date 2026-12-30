import AppKit
import SwiftUI
import WebKit

/// What is known about the site in front, and what it may do. Hangs on the button at the start of the address field.
/// Nothing is asked or measured while it is closed.
@Observable final class SitePanel: NSObject, NSPopoverDelegate {
    enum Connection { case encrypted, mixed, accepted, plain, here, file, own, failed }
    struct Certificate { let maker: String, until: Date? }

    @ObservationIgnored private weak var browser: BrowserWindow?
    @ObservationIgnored let tab: Tab
    @ObservationIgnored private let popover = NSPopover()
    @ObservationIgnored private var watch: Task<Void, Never>?
    let url: URL, icon: NSImage?, isPrivate: Bool
    /// Nothing for what is not on the web. Then there is nothing to allow or delete either.
    let site: String?
    let connection: Connection, certificate: Certificate?

    private(set) var choices: [Permission: Permission.Choice] = [:]
    private(set) var zoom: CGFloat = 1
    /// The page was loaded before something was chosen that only counts from the start.
    private(set) var needsReload = false
    private(set) var inUse: Set<Permission> = []
    private(set) var refused: Set<Permission> = []
    private(set) var megabytes = 0
    private(set) var isShared = false
    /// Of one processor core. Nothing until it was looked at twice.
    private(set) var load: Double?
    private(set) var facts: PageFacts?
    var showsHosts = false

    @ObservationIgnored private var last: (at: Double, used: Double, process: pid_t)?
    @ObservationIgnored private var isAsking = false

    init?(_ browser: BrowserWindow) {
        guard let tab = browser.selected, let url = tab.url else { return nil }
        (self.browser, self.tab, self.url, site) = (browser, tab, url, url.siteKey)
        (icon, isPrivate) = (browser.profile.icons.icon(for: url), browser.profile.id == nil)
        // The page before a failed one is still in the web view, with its own certificate.
        var trust = tab.webView?.serverTrust, hasFailed = false
        if case .failed(_, _, let refused) = tab.trouble { (trust, hasFailed) = (refused, true) }
        connection = Self.judge(url, hasFailed ? nil : trust, isWhole: tab.webView?.hasOnlySecureContent != false, hasFailed: hasFailed)
        certificate = url.scheme == "https" ? trust.flatMap(Self.read) : nil
        super.init()
        refresh()
    }

    private static func judge(_ url: URL, _ trust: SecTrust?, isWhole: Bool, hasFailed: Bool) -> Connection {
        if hasFailed { return .failed }
        switch url.scheme {
        case "https": return trust.map(Certificates.isStrange) == true ? .accepted : isWhole ? .encrypted : .mixed
        case "http":
            let host = url.host() ?? ""
            return host == "localhost" || host.hasSuffix(".localhost") || host == "::1" || host.hasPrefix("127.") ? .here : .plain
        case "file": return .file
        default: return .own
        }
    }
    private static func read(_ trust: SecTrust) -> Certificate? {
        guard let chain = SecTrustCopyCertificateChain(trust) as? [SecCertificate], let first = chain.first else { return nil }
        // One that stands alone was made by the server itself.
        let maker = SecCertificateCopySubjectSummary(chain.count > 1 ? chain[1] : first) as String? ?? ""
        return Certificate(maker: maker, until: SecCertificateCopyNotValidAfterDate(first) as Date?)
    }

    var name: String { site ?? (url.isFileURL ? url.lastPathComponent : url.host() ?? tab.title) }
    var permissions: [Permission] { site == nil ? [] : Permission.offered }
    var hasChoices: Bool { !choices.isEmpty || zoom != 1 }

    // MARK: Open and closed

    func show(from button: NSView) {
        let host = NSHostingController(rootView: SiteView(panel: self))
        host.sizingOptions = .preferredContentSize
        (popover.contentViewController, popover.behavior, popover.delegate, popover.animates) = (host, .transient, self, Motion.amount == .all)
        popover.hang(from: button)
        // For the keyboard, but only if the window has it.
        if browser?.window.isKeyWindow == true { host.view.window?.makeKey() }
        watch = Task { [weak self] in
            // The processor has to be looked at twice.
            try? await Task.sleep(for: .milliseconds(500))
            while !Task.isCancelled, let self {
                refresh()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }
    /// AppKit only tells of it later, when another tab may be in front.
    func close() {
        popover.close()
        closed()
    }
    /// The button lets go as the panel starts to go. `popoverDidClose` only comes once it has faded.
    func popoverWillClose(_ notification: Notification) { browser?.sitePanelClosing(self) }
    func popoverDidClose(_ notification: Notification) { closed() }
    private func closed() {
        watch?.cancel()
        browser?.sitePanelClosed(self)
    }
    #if DEBUG
    var window: NSWindow? { popover.contentViewController?.view.window }
    /// As a click elsewhere closes it, with the fade.
    func fadeAway() { popover.performClose(nil) }
    #endif

    // MARK: What it shows

    func refresh() {
        // It has gone to another site by itself.
        guard tab.url?.siteKey == site else { return close() }
        readChoices()
        guard let view = tab.webView, connection != .failed else { return }
        inUse = Set([(Permission.camera, view.cameraCaptureState), (.microphone, view.microphoneCaptureState)].filter { $0.1 == .active }.map(\.0))
        refused = Set(Permission.allCases.filter(\.isRefusedByMac))
        (megabytes, isShared) = (tab.megabytes, tab.sharesProcess)
        let now = (at: CACurrentMediaTime(), used: tab.processorTime, process: tab.process)
        if let last, last.process == now.process, now.at - last.at > 0.2 { load = max(0, (now.used - last.used) / (now.at - last.at)) }
        last = now
        guard !isAsking else { return }
        // A page that hangs never answers, and the rest goes on without it.
        isAsking = true
        Task { [weak self] in
            let facts = await PageFacts.ask(view)
            self?.isAsking = false
            if let facts, facts != self?.facts { self?.facts = facts }
        }
    }
    private func readChoices() {
        guard let browser, let site else { return }
        choices = Dictionary(uniqueKeysWithValues: Permission.offered.compactMap { one in browser.profile.choice(one, at: site).map { (one, $0) } })
        zoom = tab.zoom
        needsReload = connection != .failed && Permission.offered.contains { $0.needsReload && choices[$0] != tab.rules[$0] }
    }

    // MARK: What it can do

    func choose(_ permission: Permission, _ choice: Permission.Choice?) {
        guard let site else { return }
        browser?.choose(permission, choice, at: site)
        readChoices()
    }
    func zoom(by step: CGFloat) {
        if step == 0 { browser?.zoomReset(nil) } else if step > 0 { browser?.zoomIn(nil) } else { browser?.zoomOut(nil) }
        readChoices()
    }
    func reset() {
        for one in choices.keys { choose(one, nil) }
        if zoom != 1 { zoom(by: 0) }
    }
    func reload() {
        (facts, last, load) = (nil, nil, nil)
        tab.reload()
    }
    func copyLink() {
        browser?.copyLink(nil)
        close()
    }
    // These bring up a sheet, which can't be used while a popover is open.
    func deleteData() { leave { [url] in if let host = url.host() { $0.deleteSite(host) } } }
    func showCertificate() { leave { $0.showCertificate(nil) } }
    func distrust() { leave { [tab] _ in tab.distrustServer() } }
    private func leave(_ then: @escaping @MainActor (BrowserWindow) -> Void) {
        let browser = browser
        close()
        outsideOfTasks { if let browser { then(browser) } }
    }
}

extension BrowserWindow {
    @objc func showSite(_ sender: Any?) {
        // The press that closed it is not for opening it again.
        if let sitePanel { return sitePanel.close() }
        if let closed = siteButton.closed, closed >= siteButton.pressed - 0.05 { return }
        // While somebody types, there is something else in the place of the button.
        omnibox.dismiss()
        guard let panel = SitePanel(self) else { return }
        // The panel hangs on a button, which hidden bars have taken away.
        root?.showBars()
        window.layoutIfNeeded()
        (sitePanel, siteButton.isOpen) = (panel, true)
        panel.show(from: siteButton)
    }
    func sitePanelClosing(_ panel: SitePanel) {
        if sitePanel === panel { siteButton.isOpen = false }
    }
    func sitePanelClosed(_ panel: SitePanel) {
        guard sitePanel === panel else { return }
        (sitePanel, siteButton.isOpen, siteButton.closed) = (nil, false, ProcessInfo.processInfo.systemUptime)
    }
}

// MARK: - Layout

struct SiteView: View {
    let panel: SitePanel
    private static let width: CGFloat = 320, edge: CGFloat = 14

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header.padding(Self.edge)
            if !panel.permissions.isEmpty {
                Divider()
                permissions.padding(.horizontal, Self.edge).padding(.vertical, 10)
            }
            if panel.connection != .failed {
                Divider()
                page.padding(.horizontal, Self.edge).padding(.vertical, 10)
            }
            Divider()
            HStack {
                Button("Copy Link", action: panel.copyLink)
                Spacer()
                if panel.site != nil { Button("Delete This Site’s Data…", action: panel.deleteData) }
            }
            .padding(Self.edge)
        }
        .frame(width: Self.width)
        .fixedSize()
        .onExitCommand(perform: panel.close)
    }

    // MARK: The site

    private var header: some View {
        HStack(alignment: .top, spacing: 10) {
            Group { if let icon = panel.icon { Image(nsImage: icon) } else { Image(systemName: "globe").foregroundStyle(.secondary) } }
                .frame(width: 32, height: 32)
                .background(.quaternary.opacity(0.6), in: .rect(cornerRadius: 8))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: panel.name).font(.headline).lineLimit(2).truncationMode(.middle).textSelection(.enabled).accessibilityAddTraits(.isHeader)
                Label(words.title, systemImage: words.symbol).labelStyle(Tight()).font(.callout).foregroundStyle(words.isBad ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
                if let certificate = panel.certificate {
                    Text(describe(certificate)).font(.caption).foregroundStyle(.secondary)
                    HStack(spacing: 12) {
                        Button("Show Certificate", action: panel.showCertificate)
                        if panel.connection == .accepted { Button("Stop Trusting It", action: panel.distrust) }
                    }
                    .buttonStyle(.link).font(.caption)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }
    private var words: (title: String, symbol: String, isBad: Bool) {
        switch panel.connection {
        case .encrypted: (String(localized: "Connection is encrypted"), "lock.fill", false)
        case .mixed: (String(localized: "Parts of this page are not encrypted"), "lock.open.fill", true)
        case .accepted: (String(localized: "Encrypted, untrusted certificate"), "lock.trianglebadge.exclamationmark.fill", true)
        case .plain: (String(localized: "Connection is not encrypted"), "lock.open.fill", true)
        case .here: (String(localized: "Served from this Mac"), "desktopcomputer", false)
        case .file: (String(localized: "A file on this Mac"), "doc", false)
        case .own: (String(localized: "Not a web page"), "puzzlepiece.extension", false)
        case .failed: (String(localized: "This page could not be opened"), "exclamationmark.triangle.fill", true)
        }
    }
    private func describe(_ one: SitePanel.Certificate) -> String {
        guard let until = one.until else { return String(localized: "Certificate from \(one.maker)") }
        return String(localized: "Certificate from \(one.maker), valid until \(until.formatted(date: .abbreviated, time: .omitted))")
    }

    // MARK: What it may do

    private var permissions: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                heading("Permissions")
                Spacer()
                if panel.hasChoices { Button("Reset", action: panel.reset).buttonStyle(.link).font(.caption).help("Reset to the defaults") }
            }
            ForEach(panel.permissions, id: \.self) { row(for: $0) }
            line("plus.magnifyingglass", String(localized: "Zoom")) {
                HStack(spacing: 2) {
                    Button { panel.zoom(by: -1) } label: { Image(systemName: "minus").frame(width: 18, height: 18) }.accessibilityLabel("Zoom Out")
                    Button { panel.zoom(by: 0) } label: { Text(Double(panel.zoom), format: .percent.precision(.fractionLength(0))).monospacedDigit().frame(minWidth: 42) }
                        .help("Actual Size").accessibilityLabel("Actual Size").accessibilityValue(Text(Double(panel.zoom), format: .percent.precision(.fractionLength(0))))
                    Button { panel.zoom(by: 1) } label: { Image(systemName: "plus").frame(width: 18, height: 18) }.accessibilityLabel("Zoom In")
                }
                // Borderless buttons are grey by default, which looks switched off.
                .buttonStyle(.borderless).foregroundStyle(.primary)
            }
            ForEach(panel.permissions.filter { panel.refused.contains($0) && panel.choices[$0] != .block }, id: \.self) { one in
                note(one == .camera ? "macOS is blocking this app from using the camera." : one == .microphone ? "macOS is blocking this app from using the microphone." : "macOS is blocking this app from seeing your location.", "Open Settings…") {
                    let page = one == .camera ? "Privacy_Camera" : one == .microphone ? "Privacy_Microphone" : "Privacy_LocationServices"
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(page)") { NSWorkspace.shared.open(url) }
                }
            }
            if panel.needsReload { note("Reload the page to apply this.", "Reload", panel.reload) }
            if panel.isPrivate { Text("Forgotten when the last private window closes.").font(.caption).foregroundStyle(.secondary) }
        }
    }
    private func row(for one: Permission) -> some View {
        line(one.symbol, one.name, isInUse: panel.inUse.contains(one)) {
            Picker(one.name, selection: Binding { panel.choices[one] } set: { panel.choose(one, $0) }) {
                ForEach(one.choices, id: \.self) { Text(one.name(of: $0)).tag($0) }
            }
            .labelsHidden().pickerStyle(.menu).buttonStyle(.borderless).tint(.primary).fixedSize()
            // In line with everything else at this edge.
            .padding(.trailing, -6)
        }
    }
    private func line(_ symbol: String, _ name: String, isInUse: Bool = false, @ViewBuilder _ control: () -> some View) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol).foregroundStyle(isInUse ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary)).frame(width: 20).accessibilityHidden(true)
            Text(name).accessibilityHidden(!isInUse)
            if isInUse { Text("in use").font(.caption).foregroundStyle(.red) }
            Spacer(minLength: 8)
            control()
        }
        .frame(height: 24)
    }
    private func note(_ text: LocalizedStringKey, _ button: LocalizedStringKey, _ action: @escaping () -> Void) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(text).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Button(button, action: action).controlSize(.small)
        }
        .padding(.top, 2)
    }
    private func heading(_ text: LocalizedStringKey) -> some View { Text(text).font(.caption.weight(.semibold)).foregroundStyle(.secondary).accessibilityAddTraits(.isHeader) }

    // MARK: What it costs

    private var page: some View {
        VStack(alignment: .leading, spacing: 8) {
            heading("This Page")
            Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 8) {
                GridRow {
                    fact("Memory", panel.megabytes > 0 ? (Int64(panel.megabytes) * 1_048_576).formatted(.byteCount(style: .memory)) : nil)
                    fact("CPU", panel.load?.formatted(.percent.precision(.fractionLength(0)))).help("Percent of one CPU core")
                    fact("Load time", panel.facts?.time.map(short))
                }
                // A file asks nobody for anything.
                if panel.site != nil {
                    GridRow {
                        fact("Loaded", panel.facts.map { (Int64($0.bytes)).formatted(.byteCount(style: .file)) + ($0.silent > 0 ? "+" : "") }).help(loaded)
                        fact("Requests", panel.facts.map { $0.requests.formatted() + ($0.isCut ? "+" : "") }).help("Requests from frames inside the page are not counted")
                        fact("Hosts", panel.facts?.hosts.count.formatted())
                    }
                }
            }
            if panel.isShared { Text("Memory and CPU include other tabs of this site.").font(.caption).foregroundStyle(.secondary) }
            if let facts = panel.facts, facts.hosts.count > 1 { hosts(facts) }
        }
    }
    private func short(_ time: Double) -> String {
        time < 1 ? Measurement(value: (time * 1000).rounded(), unit: UnitDuration.milliseconds).formatted(.measurement(width: .abbreviated))
            : Measurement(value: time, unit: UnitDuration.seconds).formatted(.measurement(width: .abbreviated, numberFormatStyle: .number.precision(.fractionLength(1))))
    }
    private var loaded: String {
        let silent = panel.facts?.silent ?? 0
        return silent > 0 ? String(localized: "Downloaded over the network. \(silent) requests didn’t report their size.") : String(localized: "Downloaded over the network. Cached files are not counted.")
    }
    private func fact(_ name: LocalizedStringKey, _ value: String?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: value ?? "–").monospacedDigit()
            Text(name).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
    private func hosts(_ facts: PageFacts) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Button { panel.showsHosts.toggle() } label: {
                HStack(spacing: 5) {
                    Image(systemName: panel.showsHosts ? "chevron.down" : "chevron.forward").font(.caption2.weight(.semibold)).frame(width: 10).accessibilityHidden(true)
                    Text("Loaded from")
                    Spacer()
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain).font(.callout).accessibilityValue(panel.showsHosts ? Text("Expanded") : Text("Collapsed"))
            if panel.showsHosts {
                ScrollView {
                    LazyVStack(spacing: 3) {
                        ForEach(facts.hosts) { host in
                            HStack(spacing: 8) {
                                Text(verbatim: host.id).lineLimit(1).truncationMode(.head).help(Text(verbatim: host.id)).textSelection(.enabled)
                                Spacer(minLength: 4)
                                if host.bytes > 0 { Text(Int64(host.bytes), format: .byteCount(style: .file)).foregroundStyle(.secondary) }
                                Text(host.requests, format: .number).frame(minWidth: 24, alignment: .trailing).help("Requests")
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                    .font(.caption).monospacedDigit().padding(.leading, 15).padding(.trailing, 10)
                }
                .frame(height: min(CGFloat(facts.hosts.count) * 17, 136))
            }
        }
    }
}

/// The picture close to its words, on the first line of them.
private struct Tight: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            configuration.icon.imageScale(.small)
            configuration.title.fixedSize(horizontal: false, vertical: true)
        }
    }
}

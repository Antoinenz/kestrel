import AppKit
import WebKit

/// Where a page may go: to the next page, to a new tab, to another app or to a file.
extension Tab: WKNavigationDelegate {
    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) { if webView === ahead { isAheadCommitted = true } else { committed(webView) } }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { if webView !== ahead { finished(webView) } }
    /// Part of a page that loads ahead is as good as part of any other.
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) { if webView !== ahead { stopped(error) } }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error) {
        // Why it failed is said when the page is asked for.
        if webView !== ahead { failed(error, at: url) } else if !Tab.isHarmless(error) { dropAhead() }
    }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { if !gaveUp(webView), webView === self.webView { died() } }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction, preferences: WKWebpagePreferences) async -> (WKNavigationActionPolicy, WKWebpagePreferences) {
        let policy = await policy(for: action, in: webView)
        if policy == .allow {
            dress(preferences, for: action)
            ChromeStore.dress(preferences, for: action)
        }
        return (policy, preferences)
    }
    private func policy(for action: WKNavigationAction, in view: WKWebView) async -> WKNavigationActionPolicy {
        guard let url = action.request.url else { return .allow }
        let isWeb = WKWebView.handlesURLScheme(url.scheme ?? "") || ["webkit-extension", PageSource.scheme].contains(url.scheme)
        let refused = url.scheme == "https" && action.targetFrame?.isMainFrame == true ? owner?.profile.certificates.refused[Certificates.place(url)] : nil
        // A file, another app or a server that was turned away: none of that for a page nobody has asked for.
        if action.shouldPerformDownload || refused != nil || !isWeb, gaveUp(view) { return .cancel }
        if action.shouldPerformDownload { return .download }
        let isClick = action.navigationType == .linkActivated
        if let refused {
            fail(.failed(url, "", refused))
            return .cancel
        }
        // At the start, extensions may still be on their way.
        if action.targetFrame?.isMainFrame != false { await owner?.profile.extensions?.ready() }
        guard isWeb else {
            if isClick || action.sourceFrame.isMainFrame { offer(url, isClick: isClick) }
            return .cancel
        }
        // Button 4 is the middle one.
        if isClick, action.modifierFlags.contains(.command) || action.buttonNumber == 4, url.scheme != "javascript" {
            owner?.open(action.request, from: self, select: action.modifierFlags.contains(.shift))
            return .cancel
        }
        return .allow
    }

    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse) async -> WKNavigationResponsePolicy {
        let kind = (response.response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Content-Disposition")?.lowercased() ?? ""
        if !response.canShowMIMEType || response.isForMainFrame && kind.hasPrefix("attachment") { return gaveUp(webView) ? .cancel : .download }
        if response.isForMainFrame { nextIsDocument = response.response.mimeType == "application/pdf" }
        return .allow
    }
    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) { begin(download, webView) }
    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) { begin(download, webView) }

    /// A download from the page's own menu, such as Download Image. WebKit starts it in the frame the thing is in, which
    /// matters: the app can't ask for a picture that only that frame holds. There is no public way to be told of it.
    @objc(_webView:contextMenuDidCreateDownload:)
    func menu(_ view: WKWebView, didCreate download: WKDownload) {
        let asks = asksForPlace
        asksForPlace = false
        begin(download, view, asks: asks)
    }

    private func begin(_ download: WKDownload, _ view: WKWebView, asks: Bool = false) {
        guard let owner else { return }
        // A tab that was opened only for the file has no page yet, and the one it came from is the page.
        let downloads = owner.session.downloads, page = view.backForwardList.currentItem?.url ?? openedFrom
        downloads.add(download, page: page, placing: asks ? { [weak owner] arrived in await SaveImage.place(arrived, folder: downloads.folder, over: owner?.window) } : nil)
        owner.showDownloadStart()
        // A tab that was opened only for the file has nothing to show.
        if view.backForwardList.currentItem == nil, owner.tabs.count > 1 { owner.close(self) }
    }

    /// Links for other apps, such as mail or a meeting. Only a click on a mail link opens without a question.
    private func offer(_ url: URL, isClick: Bool) {
        guard let window = owner?.window, self === owner?.selected, window.attachedSheet == nil,
              let app = NSWorkspace.shared.urlForApplication(toOpen: url), app != Bundle.main.bundleURL else { return }
        if isClick, url.scheme?.lowercased() == "mailto" { NSWorkspace.shared.open(url); return }
        let name = FileManager.default.displayName(atPath: app.path)
        let alert = NSAlert()
        alert.messageText = String(localized: "Open “\(name)”?")
        alert.informativeText = String(localized: "\(site) wants to open a link in this app.")
        alert.addButton(withTitle: String(localized: "Open"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        Task { if await alert.beginSheetModal(for: window) == .alertFirstButtonReturn { NSWorkspace.shared.open(url) } }
    }

    // MARK: Servers and passwords

    func webView(_ webView: WKWebView, respondTo challenge: URLAuthenticationChallenge) async -> (URLSession.AuthChallengeDisposition, URLCredential?) {
        let space = challenge.protectionSpace
        if let trust = space.serverTrust {
            let place = Certificates.place(space)
            servers[place] = trust
            return owner?.profile.certificates.accepts(trust, at: place) == true ? (.useCredential, URLCredential(trust: trust)) : (.performDefaultHandling, nil)
        }
        guard [NSURLAuthenticationMethodHTTPBasic, NSURLAuthenticationMethodHTTPDigest, NSURLAuthenticationMethodNTLM].contains(space.authenticationMethod)
        else { return (.performDefaultHandling, nil) }
        if gaveUp(webView) { return (.cancelAuthenticationChallenge, nil) }
        guard let window = owner?.window, self === owner?.selected, window.attachedSheet == nil else { return (.cancelAuthenticationChallenge, nil) }

        let name = NSTextField(string: challenge.proposedCredential?.user ?? ""), password = NSSecureTextField(string: "")
        name.placeholderString = String(localized: "Name")
        password.placeholderString = String(localized: "Password")
        let fields = NSStackView(views: [name, password])
        fields.orientation = .vertical
        fields.frame = NSRect(x: 0, y: 0, width: 230, height: 54)
        for field in [name, password] { field.widthAnchor.constraint(equalToConstant: 230).isActive = true }

        let alert = NSAlert()
        alert.messageText = String(localized: "Sign in to \(space.host)")
        alert.informativeText = challenge.previousFailureCount > 0 ? String(localized: "The name or password was not right.")
            : space.receivesCredentialSecurely ? String(localized: "Your password will be sent encrypted.") : String(localized: "Your password will be sent unencrypted, so others on the network can read it.")
        alert.accessoryView = fields
        alert.addButton(withTitle: String(localized: "Sign In"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        alert.window.initialFirstResponder = name
        name.nextKeyView = password
        guard await alert.beginSheetModal(for: window) == .alertFirstButtonReturn else { return (.cancelAuthenticationChallenge, nil) }
        return (.useCredential, URLCredential(user: name.stringValue, password: password.stringValue, persistence: .forSession))
    }

    /// WebKit encrypts the keys that pages store with one key of the app. Left alone, all profiles would share one.
    @objc(_webCryptoMasterKeyForWebView:completionHandler:)
    func masterKey(for view: WKWebView, done: @escaping @Sendable (Data?) -> Void) {
        guard let profile = owner?.profile else { return done(nil) }
        Task { done(await profile.masterKey()) }
    }
}

/// New tabs and messages that pages ask for.
extension Tab: WKUIDelegate {
    /// Who a message comes from.
    var site: String { webView?.url?.host() ?? title }

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        // A link or a form that opens a tab is no pop-up. WebKit's own block would stop those too.
        if rules[.popups] == .block, action.navigationType == .other || gaveUp(webView) { return nil }
        let view = PageView(frame: webView.bounds, configuration: configuration)
        view.isInspectable = true
        view.allowsBackForwardNavigationGestures = true
        view.allowsMagnification = true
        let flags = action.modifierFlags
        owner?.adopt(view, from: self, select: !flags.contains(.command) || flags.contains(.shift))
        return view
    }
    /// The pointer moved to another thing in the page. There is no public way to learn where a link leads.
    @objc(_webView:mouseDidMoveOverElement:withFlags:userInfo:)
    func pointer(in view: WKWebView, over element: NSObject, flags: NSEvent.ModifierFlags, info: Any?) {
        point(at: element)
        guard self === owner?.selected else { return }
        owner?.area.showLink(pointed.link)
        owner?.reach(pointed.link, from: view)
    }
    /// A right click, also in a window that is not in front, where the pointer moves unnoticed.
    @objc(_webView:getContextMenuFromProposedMenu:forElement:userInfo:completionHandler:)
    func menu(in view: WKWebView, proposed menu: NSMenu, element: NSObject, info: Any?, done: @escaping (NSMenu?) -> Void) {
        if element.responds(to: Selector(("hitTestResult"))), let hit = element.value(forKey: "hitTestResult") as? NSObject { point(at: hit) }
        done(menu)
    }
    private func point(at element: NSObject) {
        func address(_ key: String) -> URL? { element.responds(to: Selector(key)) ? element.value(forKey: key) as? URL : nil }
        pointed = (address("absoluteLinkURL"), address("absoluteImageURL"))
    }
    func webViewDidClose(_ webView: WKWebView) { if !gaveUp(webView) { owner?.close(self) } }

    /// Nothing if the page may not ask now: its tab is not the one in front, or the user has had enough.
    private func ask(_ alert: NSAlert, _ text: String) async -> NSApplication.ModalResponse? {
        guard !isMuzzled, let window = owner?.window, self === owner?.selected, window.attachedSheet == nil else { return nil }
        dialogs += 1
        alert.messageText = String(localized: "\(site) says:")
        alert.informativeText = String(text.prefix(2000))
        alert.showsSuppressionButton = dialogs > 1
        alert.suppressionButton?.title = String(localized: "Don’t show more messages from this page")
        let answer = await alert.beginSheetModal(for: window)
        isMuzzled = alert.suppressionButton?.state == .on
        return answer
    }
    private func question() -> NSAlert {
        let alert = NSAlert()
        alert.addButton(withTitle: String(localized: "OK"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        return alert
    }

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo) async {
        if !gaveUp(webView) { _ = await ask(NSAlert(), message) }
    }
    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo) async -> Bool {
        if gaveUp(webView) { return false }
        return await ask(question(), message) == .alertFirstButtonReturn
    }
    func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String, defaultText: String?, initiatedByFrame frame: WKFrameInfo) async -> String? {
        if gaveUp(webView) { return nil }
        let alert = question(), field = NSTextField(string: defaultText ?? "")
        field.frame = NSRect(x: 0, y: 0, width: 230, height: 24)
        alert.accessoryView = field
        alert.window.initialFirstResponder = field
        return await ask(alert, prompt) == .alertFirstButtonReturn ? field.stringValue : nil
    }

    func webView(_ webView: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters, initiatedByFrame frame: WKFrameInfo) async -> [URL]? {
        guard !gaveUp(webView), let window = owner?.window, window.attachedSheet == nil else { return nil }
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = parameters.allowsMultipleSelection
        panel.canChooseDirectories = parameters.allowsDirectories
        panel.canChooseFiles = true
        return await panel.beginSheetModal(for: window) == .OK ? panel.urls : nil
    }
}

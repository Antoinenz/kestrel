import AppKit
import BrowserCore
import SwiftUI
import WebKit

/// The sheet about an extension from the store: shown while it is fetched, then with what it is, before anything is
/// added.
@Observable final class StoreQuestion {
    enum Answer { case add, zip, cancel }
    enum State {
        case fetching
        case read(ChromeStore.Package)
        case failed(String)
    }
    private(set) var state = State.fetching
    let id: String
    /// A newer version of one that is here already.
    let isUpdate: Bool
    @ObservationIgnored private var answered: CheckedContinuation<Answer, Never>?
    /// The one being asked now. Checks answer it.
    static private(set) weak var current: StoreQuestion?

    init(id: String, isUpdate: Bool) { (self.id, self.isUpdate) = (id, isUpdate) }

    /// Fetches into `folder` and waits for an answer. The package comes with it if one arrived, and is the caller's to
    /// keep or discard.
    func ask(on window: NSWindow, into folder: URL) async -> (Answer, ChromeStore.Package?) {
        Self.current = self
        let host = NSHostingController(rootView: StoreQuestionView(question: self))
        host.sizingOptions = .preferredContentSize
        let sheet = NSWindow(contentViewController: host)
        sheet.styleMask = .titled
        let answer = await withCheckedContinuation { answered in
            self.answered = answered
            window.beginSheet(sheet)
            Task {
                do {
                    let package = try await ChromeStore.fetch(id, into: folder)
                    // It was cancelled before it arrived.
                    guard self.answered != nil else { return package.discard() }
                    state = .read(package)
                } catch { state = .failed(Self.why(error)) }
            }
        }
        window.endSheet(sheet)
        if case .read(let package) = state { return (answer, package) }
        return (.cancel, nil)
    }

    func press(_ answer: Answer) {
        answered?.resume(returning: answer)
        answered = nil
    }

    private static func why(_ error: any Error) -> String {
        Trail.add("extension not fetched", error)
        return switch error {
        case PackageError.NotAPackage: String(localized: "The store didn’t send it. It may be too old for today’s Chrome.")
        case PackageError.Untrusted: String(localized: "Its signature is wrong, so it was thrown away.")
        case PackageError.Unsafe: String(localized: "Its files aren’t safe to unpack.")
        case PackageError.Disk(let why): String(localized: "It couldn’t be saved: \(why)")
        default: error.localizedDescription
        }
    }
}

private struct StoreQuestionView: View {
    let question: StoreQuestion

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            switch question.state {
            case .fetching:
                HStack(spacing: 10) {
                    ProgressView().controlSize(.small)
                    Text("Fetching the extension…")
                }
                buttons { cancel(String(localized: "Cancel")) }
            case .failed(let why):
                Label {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("The extension couldn’t be fetched").font(.headline)
                        Text(why).foregroundStyle(.secondary)
                    }
                } icon: { Image(systemName: "exclamationmark.triangle.fill").symbolRenderingMode(.multicolor) }
                buttons { cancel(String(localized: "Close")) }
            case .read(let package): about(package)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(24)
        .frame(width: 440, alignment: .leading)
    }

    @ViewBuilder private func about(_ package: ChromeStore.Package) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Group {
                if let icon = package.read?.icon(for: CGSize(width: 48, height: 48)) {
                    Image(nsImage: icon).resizable().interpolation(.high)
                } else {
                    Image(systemName: "puzzlepiece.extension").resizable().scaledToFit().foregroundStyle(.secondary)
                }
            }
            .frame(width: 48, height: 48)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(question.isUpdate ? "Update “\(package.name)”?" : "Add “\(package.name)”?").font(.title3.weight(.semibold))
                Text("Version \(package.version) from the Chrome Web Store").font(.callout).foregroundStyle(.secondary)
                if let what = package.read?.displayDescription { Text(verbatim: what).font(.callout).lineLimit(5) }
            }
        }
        Label {
            Text("Chrome extensions aren’t officially supported. You can try it, but some or all of it may not work.")
        } icon: { Image(systemName: "exclamationmark.triangle.fill").symbolRenderingMode(.multicolor) }
        if let read = package.read {
            VStack(alignment: .leading, spacing: 4) {
                Text("What it can do:").font(.headline)
                Text(verbatim: Extensions.explain(read.requestedPermissions, read.allRequestedMatchPatterns)).foregroundStyle(.secondary)
            }
            if !package.missing.isEmpty { Text("It uses things this browser doesn’t have: \(ChromeStore.words(for: package.missing)).").foregroundStyle(.secondary) }
        } else {
            Text("This browser can’t read it, so it can only be saved.").foregroundStyle(.secondary)
        }
        buttons {
            Button("Save as ZIP") { question.press(.zip) }.help("Saves it to your downloads folder without adding it")
            Spacer()
            cancel(String(localized: "Cancel"))
            Button(question.isUpdate ? "Update Anyway" : "Add Anyway") { question.press(.add) }.disabled(package.read == nil)
        }
    }

    private func buttons(@ViewBuilder _ content: () -> some View) -> some View {
        HStack(spacing: 8) { content() }.frame(maxWidth: .infinity, alignment: .trailing).padding(.top, 4)
    }
    private func cancel(_ title: String) -> some View {
        Button(title) { question.press(.cancel) }.keyboardShortcut(.cancelAction)
    }
}

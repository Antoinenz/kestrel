import BrowserCore
import SwiftUI
import WebKit

/// How much is kept of the web, and what is kept from where.
struct StoragePage: View {
    let session: Session
    @AppStorage("caching") private var caching = Caching.standard.rawValue
    @State private var profile: Int64 = 0
    /// Nothing while it is being read, or if WebKit does not say.
    @State private var sites: [CachedSite]?
    @State private var isReading = true

    var body: some View {
        Page {
            Choices("Caching:") {
                Picker("Caching:", selection: $caching) {
                    Text("Less").tag(Caching.less.rawValue)
                    Text("Default").tag(Caching.standard.rawValue)
                    Text("Heavy").tag(Caching.heavy.rawValue)
                }
                .pickerStyle(.segmented).labelsHidden().fixedSize()
                // All three in the same room, so that the window keeps its size.
                ZStack(alignment: .topLeading) {
                    ForEach(Caching.allCases, id: \.self) { one in note(one).opacity(one.rawValue == caching ? 1 : 0).accessibilityHidden(one.rawValue != caching) }
                }
            }
            Divider()
            if session.profiles.all.count > 1 {
                Choices("Profile:") {
                    Picker("Profile:", selection: $profile) { ForEach(session.profiles.all, id: \.id) { Text(verbatim: $0.name).tag($0.id) } }.labelsHidden().fixedSize()
                }
            }
            Choices("Saved files:") { saved }
        }
        .onChange(of: caching) { Settings.caching.apply() }
        .onAppear { if session.profiles[profile] == nil { profile = session.front?.profile.id ?? session.profiles.all[0].id } }
        .task(id: profile) { await read() }
    }

    private func note(_ one: Caching) -> Note {
        switch one {
        case .less: Note("Up to 75 MB for each profile. Sites have to be fetched again more often.")
        case .standard: Note("Up to 1 GB for each profile, which is the most there is. Each site says how long its files stay good.")
        case .heavy: Note("Up to 1 GB as well. Pages opened from the address field or a bookmark show the saved copy without asking the site, so they can be out of date until you reload.")
        }
    }

    @ViewBuilder private var saved: some View {
        let total = (sites ?? []).reduce(0) { $0 + $1.bytes }
        // Above the list, so that the name on the left is level with the first line.
        HStack {
            Text(sites == nil ? "" : "\(Self.size(total)) in all").foregroundStyle(.secondary)
            Spacer()
            Button("Delete All") { remove(nil) }.disabled(sites?.isEmpty != false)
        }
        .frame(width: 330)
        Group {
            if let sites, !sites.isEmpty {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(sites) { row($0) }
                    }
                    .padding(.vertical, 4)
                }
            } else if isReading {
                ProgressView().controlSize(.small)
            } else {
                Text(sites == nil ? "macOS doesn’t say what is saved" : "Nothing is saved").foregroundStyle(.secondary)
            }
        }
        .frame(width: 330, height: 190)
        .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color(nsColor: .separatorColor)))
        Note("Listed by where the files came from, which is not always the site you were on. Sites stay signed in when their files are deleted.")
    }

    private func row(_ site: CachedSite) -> some View {
        HStack(spacing: 8) {
            Text(verbatim: site.name).lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 8)
            Text(verbatim: Self.size(site.bytes)).foregroundStyle(.secondary).monospacedDigit()
            Button { remove(site) } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary) }
                .buttonStyle(.plain)
                .help("Delete the files from \(site.name)")
                .accessibilityLabel("Delete the files from \(site.name)")
        }
        .padding(.horizontal, 10).padding(.vertical, 3)
    }

    private static func size(_ bytes: Int) -> String { bytes.formatted(.byteCount(style: .file)) }

    private var store: WKWebsiteDataStore? { session.profiles[profile].flatMap { UUID(uuidString: $0.data) }.map { WKWebsiteDataStore(forIdentifier: $0) } }

    private func read() async {
        isReading = true
        let shown = profile, found = await store?.cachedSites()
        // Another one may have been chosen meanwhile.
        guard shown == profile else { return }
        (sites, isReading) = (found, false)
    }
    private func remove(_ site: CachedSite?) {
        guard let store else { return }
        Task {
            if let site { await store.removeFiles(of: site) } else { await store.removeFiles() }
            await read()
        }
    }
}

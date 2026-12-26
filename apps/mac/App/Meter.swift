import AppKit

/// Knows which tabs have kept the processor busy for a while. One reading says little: every page is busy while it loads.
/// Only looks while its window is the one in use.
final class Meter {
    private var readings: [pid_t: [(at: Double, used: Double)]] = [:]
    private var timer: Timer?
    var tabs: () -> [Tab] = { [] }
    /// The checks don't wait that long.
    static var pace = 5.0
    /// Of one processor core.
    static let significant = 0.15

    var isRunning: Bool {
        get { timer != nil }
        set {
            guard newValue != isRunning else { return }
            timer?.invalidate()
            timer = newValue ? .scheduledTimer(withTimeInterval: Self.pace, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.look() } } : nil
            timer?.tolerance = Self.pace / 5
        }
    }
    isolated deinit { timer?.invalidate() }

    private func look() {
        var seen: Set<pid_t> = []
        for tab in tabs() where tab.webView != nil && seen.insert(tab.process).inserted { read(tab) }
        readings = readings.filter { seen.contains($0.key) }
    }
    private func read(_ tab: Tab) {
        let process = tab.process, now = CACurrentMediaTime()
        guard process > 0, now - (readings[process]?.last?.at ?? 0) > Self.pace * 0.7 else { return }
        readings[process] = (readings[process] ?? []).suffix(3) + [(now, tab.processorTime)]
    }

    /// How much of one core its process has used lately, if that was much the whole time.
    func load(_ tab: Tab) -> Double? {
        read(tab)
        guard let all = readings[tab.process], all.count > 2, let first = all.first, let last = all.last else { return nil }
        let isBusy = zip(all, all.dropFirst()).suffix(2).allSatisfy { ($1.used - $0.used) / ($1.at - $0.at) >= Self.significant }
        return isBusy ? (last.used - first.used) / (last.at - first.at) : nil
    }
}

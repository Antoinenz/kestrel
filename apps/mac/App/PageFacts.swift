import WebKit

/// What a page has loaded, as it knows itself. Asked only when somebody wants to see it, so it costs nothing until then.
struct PageFacts: Equatable {
    struct Host: Equatable, Identifiable {
        let id: String, requests: Int, bytes: Int
    }
    /// Seconds until everything was there, or nothing while it still loads.
    var time: Double?
    var requests = 0, bytes = 0
    /// Requests whose size the other site keeps to itself.
    var silent = 0
    /// There were more than the page keeps in mind.
    var isCut = false
    /// The busiest first.
    var hosts: [Host] = []

    private static let limit = 2000
    /// Pages keep only the first 250 requests in mind, and many have more. Runs before the page does.
    static let room = "performance.setResourceTimingBufferSize(\(limit))"
    private static let ask = """
        const page = performance.getEntriesByType('navigation')[0], all = performance.getEntriesByType('resource'), hosts = {}
        let silent = 0
        const add = (address, e) => {
            const url = URL.parse ? URL.parse(address) : new URL(address)
            if (!url?.host) return false
            const one = hosts[url.host] ??= [0, 0]
            one[0]++
            one[1] += e?.transferSize ?? 0
            // All its sizes are 0 then. A copy from the cache only has no size on the way.
            if (e && !e.transferSize && !e.decodedBodySize && url.origin != location.origin) silent++
            return true
        }
        let requests = add(location.href, page) ? 1 : 0
        for (const e of all) if (add(e.name, e)) requests++
        return { time: page?.loadEventEnd ?? 0, requests, silent, isCut: all.length >= limit, hosts }
        """

    /// Nothing if the page does not answer.
    static func ask(_ view: WKWebView) async -> PageFacts? {
        guard let said = try? await view.callAsyncJavaScript(ask, arguments: ["limit": limit], contentWorld: .defaultClient) as? [String: Any] else { return nil }
        var facts = PageFacts()
        let time = said["time"] as? Double ?? 0
        facts.time = time > 0 ? time / 1000 : nil
        (facts.requests, facts.silent, facts.isCut) = (said["requests"] as? Int ?? 0, said["silent"] as? Int ?? 0, said["isCut"] as? Bool ?? false)
        facts.hosts = (said["hosts"] as? [String: [Int]] ?? [:]).map { Host(id: $0.key, requests: $0.value[0], bytes: $0.value[1]) }
            .sorted { ($1.requests, $0.id) < ($0.requests, $1.id) }
        facts.bytes = facts.hosts.reduce(0) { $0 + $1.bytes }
        return facts
    }
}

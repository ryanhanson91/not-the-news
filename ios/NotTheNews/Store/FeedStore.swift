import Foundation
import Observation

/// Loads the day's feed: the last good copy on the device first (or the one shipped in the app), then a
/// fresh one from the website on every open and pull to refresh. Nothing here needs an account or Claude.
@MainActor @Observable
final class FeedStore {
    private(set) var feed: Feed
    private(set) var isRefreshing = false
    private(set) var lastError: String?
    private(set) var lastChecked: Date?
    let archive = ArchiveStore()

    private let cacheURL: URL
    private var etag: String? {
        get { UserDefaults.standard.string(forKey: "ntn.etag") }
        set { UserDefaults.standard.set(newValue, forKey: "ntn.etag") }
    }

    init() {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        cacheURL = dir.appendingPathComponent("feed.json")
        if let d = try? Data(contentsOf: cacheURL), let f = try? FeedStore.decode(d) {
            feed = f
        } else {
            feed = FeedStore.bundled()
        }
        archive.record(feed.items, at: Date())
    }

    static func decode(_ data: Data) throws -> Feed {
        let f = try JSONDecoder().decode(Feed.self, from: data)
        guard f.items.count >= 10 else { throw URLError(.cannotParseResponse) }
        return f
    }

    /// The feed shipped inside the app, so the first launch works with no signal.
    static func bundled() -> Feed {
        guard let u = Bundle.main.url(forResource: "feed", withExtension: "json"),
              let d = try? Data(contentsOf: u), let f = try? decode(d) else {
            return Feed(tags: [:], items: [], asof: "1970-01-01T00:00:00Z")
        }
        return f
    }

    /// Fetch the newest feed. Keeps the current one if anything goes wrong.
    @discardableResult
    func refresh(force: Bool = false) async -> Bool {
        if isRefreshing { return false }
        isRefreshing = true
        defer { isRefreshing = false; lastChecked = Date() }
        var req = URLRequest(url: AppConfig.feedURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 25)
        if !force, let etag { req.setValue(etag, forHTTPHeaderField: "If-None-Match") }
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse else { throw URLError(.badServerResponse) }
            if http.statusCode == 304 { lastError = nil; return false }
            guard (200..<300).contains(http.statusCode) else { throw URLError(.badServerResponse) }
            let f = try FeedStore.decode(data)
            // Never step backwards to an older copy.
            if let new = f.asofDate, let old = feed.asofDate, new < old { lastError = nil; return false }
            try? data.write(to: cacheURL, options: .atomic)
            etag = http.value(forHTTPHeaderField: "ETag")
            feed = f
            archive.record(f.items, at: Date())
            lastError = nil
            return true
        } catch {
            lastError = (error as? URLError)?.code == .notConnectedToInternet ? "You’re offline. Showing the last copy." : "Couldn’t refresh. Showing the last copy."
            return false
        }
    }

    // MARK: Lookups used across screens

    func item(_ id: String) -> Item? { feed.items.first { $0.id == id } ?? archive.item(id) }
    var members: [Member] {
        guard let m = feed.members else { return [] }
        return m.h.compactMap { Member($0, chamber: "H") } + m.s.compactMap { Member($0, chamber: "S") }
    }
    func profile(_ id: String) -> Profile? { feed.profiles?[id] }
    var nowItems: [Item] { (feed.now ?? []).compactMap { r in feed.items.first { $0.id == r.ref } } }
    func stateName(_ code: String) -> String { feed.stateRows.first { $0.code == code }?.name ?? code }
}

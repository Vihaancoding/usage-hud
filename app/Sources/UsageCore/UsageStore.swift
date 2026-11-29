import Foundation

public actor UsageStore {
    public static let defaultCacheURL = FileManager.default.homeDirectoryForCurrentUser
        .appending(path: "Library/Application Support/UsageHUD/cache.json")
    public static let staleAfter: TimeInterval = 300
    public static let defaultHistoryURL = FileManager.default.homeDirectoryForCurrentUser
        .appending(path: "Library/Application Support/UsageHUD/history.json")

    public private(set) var snapshot: Snapshot?
    public private(set) var lastError: String?
    public private(set) var isRefreshing = false
    public private(set) var history: [HistorySample] = []
    private let feedURL: URL, cacheURL: URL, historyURL: URL?
    private let fetch: @Sendable () async throws -> String
    private let now: @Sendable () -> Date
    private var inflight: Task<Void, Never>?
    private var cacheLoaded = false

    public init(feedURL: URL, cacheURL: URL, historyURL: URL? = nil,
                fetch: (@Sendable () async throws -> String)? = nil, now: @escaping @Sendable () -> Date = { Date() }) {
        self.feedURL = feedURL
        self.cacheURL = cacheURL
        self.historyURL = historyURL
        self.now = now
        self.fetch = fetch ?? {
            guard let bin = UsageCLI.locate() else { throw CLIError.notFound }
            return try await UsageCLI.run(bin)
        }
    }

    public init() {
        self.init(feedURL: StatuslineFeed.defaultURL, cacheURL: UsageStore.defaultCacheURL,
                  historyURL: UsageStore.defaultHistoryURL)
    }

    @discardableResult
    public func load() -> Snapshot? {
        let t = now()
        if !cacheLoaded {
            cacheLoaded = true
            history = readHistory(t)
            update(readCache(t))
        }
        if let data = try? Data(contentsOf: feedURL) { update(StatuslineFeed.parse(data, now: t)) }
        return snapshot
    }

    public var needsFallback: Bool {
        let t = now()
        guard let s = snapshot?.pruned(t), s.session != nil, s.weekly != nil else { return true }
        return t.timeIntervalSince(s.updatedAt) > Self.staleAfter
    }

    public func refresh() async {
        if let t = inflight { await t.value; return }
        let t = Task { await self.runFallback() }
        inflight = t
        await t.value
        inflight = nil
    }

    private func runFallback() async {
        isRefreshing = true
        defer { isRefreshing = false }
        do {
            let text = try await fetch()
            guard let fresh = UsageCLI.parse(text, now: now()) else { throw CLIError.formatChanged }
            lastError = nil
            update(fresh)
        } catch {
            lastError = String(describing: error)
        }
    }

    private func update(_ s: Snapshot?) {
        guard let merged = Snapshot.combine(snapshot?.pruned(now()), s), merged != snapshot else { return }
        snapshot = merged
        do {
            try FileManager.default.createDirectory(at: cacheURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(merged).write(to: cacheURL, options: .atomic)
        } catch {}
        record(merged)
    }

    private func record(_ s: Snapshot) {
        guard let historyURL else { return }
        let sample = HistorySample(t: s.updatedAt, session: s.session, weekly: s.weekly)
        guard history.last != sample else { return }
        history = Pace.pruned(history + [sample], now: now()).sorted { $0.t < $1.t }
        try? JSONEncoder().encode(history).write(to: historyURL, options: .atomic)
    }

    private func readHistory(_ t: Date) -> [HistorySample] {
        guard let historyURL, let data = try? Data(contentsOf: historyURL) else { return [] }
        guard let h = try? JSONDecoder().decode([HistorySample].self, from: data) else {
            try? FileManager.default.removeItem(at: historyURL)
            return []
        }
        return Pace.pruned(h, now: t).sorted { $0.t < $1.t }
    }

    private func readCache(_ t: Date) -> Snapshot? {
        guard let data = try? Data(contentsOf: cacheURL) else { return nil }
        if let s = try? JSONDecoder().decode(Snapshot.self, from: data),
           s.updatedAt.timeIntervalSince(t) <= 300, let p = s.pruned(t) { return p }
        try? FileManager.default.removeItem(at: cacheURL)
        return nil
    }
}

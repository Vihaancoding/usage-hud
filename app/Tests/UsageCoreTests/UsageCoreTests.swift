import Testing
import Foundation
@testable import UsageCore

let NOW = Date(timeIntervalSince1970: 1_795_766_400)
let REAL = """
Warning: this sign-in ends between 2026-12-03 and 2026-12-06 (in 6 days at the earliest).
You are currently using your subscription to power your Claude Code usage

Current session: 20% used · resets Nov 27 at 2:59pm (Asia/Colombo)
Current week (all models): 86% used · resets Nov 29 at 5:29am (Asia/Colombo)

What's contributing to your usage?
"""

func feed(_ json: String, now: Date = NOW) -> Snapshot? { StatuslineFeed.parse(Data(json.utf8), now: now) }
func feedJSON(pct: String = "22.0", reset: Double = 1_795_771_740, captured: Double = 1_795_766_388) -> String {
    #"{"captured_at":\#(captured),"rate_limits":{"five_hour":{"used_percentage":\#(pct),"resets_at":\#(reset)},"seven_day":{"used_percentage":86,"resets_at":1795910340}}}"#
}

@Suite struct FeedTests {
    @Test func valid() {
        let s = feed(feedJSON())
        #expect(s?.session?.percent == 22.0)
        #expect(s?.weekly?.resetsAt.timeIntervalSince1970 == 1_795_910_340)
        #expect(s?.source == .statusline)
    }
    @Test func rolledOverWindowDroppedOtherKept() {
        let s = feed(feedJSON(reset: 1_795_766_000))
        #expect(s?.session == nil)
        #expect(s?.weekly?.percent == 86)
    }
    @Test func rejects() {
        #expect(feed(feedJSON(pct: "-1"))?.session == nil)
        #expect(feed(feedJSON(pct: "true"))?.session == nil)
        #expect(feed(feedJSON(pct: "\"20\""))?.session == nil)
        #expect(feed(feedJSON(reset: 1_795_766_400 + 9 * 86400))?.session == nil)
        #expect(feed("garbage") == nil)
        #expect(feed("{}") == nil)
    }
    @Test func overLimit() { #expect(feed(feedJSON(pct: "100"))?.session?.isOverLimit == true) }
}

@Suite struct CLIParseTests {
    @Test func realOutput() {
        let s = UsageCLI.parse(REAL, now: NOW)
        #expect(s?.session?.percent == 20)
        #expect(s?.session?.resetsAt.timeIntervalSince1970 == 1_795_771_740)
        #expect(s?.weekly?.percent == 86)
        #expect(s?.weekly?.resetsAt.timeIntervalSince1970 == 1_795_910_340)
        #expect(s?.source == .cli)
    }
    @Test func hourOnly() {
        let s = UsageCLI.parse("Current session: 5% used · resets Nov 27 at 3pm (Asia/Colombo)", now: NOW)
        #expect(s?.session?.resetsAt.timeIntervalSince1970 == 1_795_771_800)
    }
    @Test func noonAndMidnight() {
        let noon = UsageCLI.parse("Current session: 5% used · resets Nov 27 at 12pm (Europe/London)", now: NOW)
        #expect(noon?.session?.resetsAt.timeIntervalSince1970 == 1_795_780_800)
        let mid = UsageCLI.parse("Current session: 5% used · resets Nov 28 at 12am (Europe/London)", now: NOW)
        #expect(mid?.session?.resetsAt.timeIntervalSince1970 == 1_795_824_000)
    }
    @Test func yearRollover() {
        let now = Date(timeIntervalSince1970: 1_798_718_400)
        let s = UsageCLI.parse("Current week (all models): 5% used · resets Jan 2 at 12pm (Europe/London)", now: now)
        #expect(s?.weekly?.resetsAt.timeIntervalSince1970 == 1_798_891_200)
    }
    @Test func rejects() {
        #expect(UsageCLI.parse("Current session: 5% used · resets Nov 27 at 3pm (Mars/Base)", now: NOW) == nil)
        #expect(UsageCLI.parse("Current session: 5% used · resets Feb 30 at 3pm (Europe/London)", now: NOW) == nil)
        #expect(UsageCLI.parse("Current session: 5% used · resets Dec 20 at 3pm (Europe/London)", now: NOW) == nil)
        #expect(UsageCLI.parse("nothing here", now: NOW) == nil)
    }
}

@Suite struct CLIRunTests {
    @Test func timeoutKills() async {
        let t0 = Date()
        await #expect(throws: CLIError.timedOut) {
            try await UsageCLI.run(URL(fileURLWithPath: "/bin/sleep"), arguments: ["10"], timeout: 0.5)
        }
        #expect(Date().timeIntervalSince(t0) < 5)
    }
    @Test func nonzeroExit() async {
        await #expect(throws: CLIError.exit(1, "")) {
            try await UsageCLI.run(URL(fileURLWithPath: "/usr/bin/false"), arguments: [])
        }
    }
}

@Suite struct MergeTests {
    @Test func sameWindowMax() {
        let a = UsageWindow(percent: 30, resetsAt: NOW + 3600), b = UsageWindow(percent: 20, resetsAt: NOW + 3650)
        #expect(UsageWindow.merge(a, b)?.percent == 30)
    }
    @Test func newerWindowWins() {
        let a = UsageWindow(percent: 90, resetsAt: NOW + 3600), b = UsageWindow(percent: 2, resetsAt: NOW + 3600 + 5 * 3600)
        #expect(UsageWindow.merge(a, b)?.percent == 2)
    }
}

func tmp() -> URL {
    let d = FileManager.default.temporaryDirectory.appending(path: "uhud-\(UUID().uuidString)")
    try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
    return d
}
func makeStore(_ d: URL, fetch: (@Sendable () async throws -> String)? = nil) -> UsageStore {
    UsageStore(feedURL: d.appending(path: "usage.json"), cacheURL: d.appending(path: "cache.json"), fetch: fetch, now: { NOW })
}

final class Counter: @unchecked Sendable {
    private let l = NSLock()
    private var n = 0
    func bump() { l.withLock { n += 1 } }
    var count: Int { l.withLock { n } }
}

@Suite struct StoreTests {
    @Test func cacheSurvivesFeedDeletion() async throws {
        let d = tmp(); defer { try? FileManager.default.removeItem(at: d) }
        try Data(feedJSON().utf8).write(to: d.appending(path: "usage.json"))
        let a = makeStore(d)
        #expect(await a.load()?.session?.percent == 22)
        try FileManager.default.removeItem(at: d.appending(path: "usage.json"))
        let b = makeStore(d)
        #expect(await b.load()?.session?.percent == 22)
    }
    @Test func staleLowerFeedCannotLower() async throws {
        let d = tmp(); defer { try? FileManager.default.removeItem(at: d) }
        let f = d.appending(path: "usage.json")
        let s = makeStore(d)
        try Data(feedJSON(pct: "40").utf8).write(to: f)
        await s.load()
        try Data(feedJSON(pct: "10", captured: 1_795_766_000).utf8).write(to: f)
        #expect(await s.load()?.session?.percent == 40)
    }
    @Test func corruptCacheDeleted() async throws {
        let d = tmp(); defer { try? FileManager.default.removeItem(at: d) }
        let c = d.appending(path: "cache.json")
        try Data("{nope".utf8).write(to: c)
        #expect(await makeStore(d).load() == nil)
        #expect(!FileManager.default.fileExists(atPath: c.path))
    }
    @Test func singleFlightRefresh() async {
        let d = tmp(); defer { try? FileManager.default.removeItem(at: d) }
        let n = Counter()
        let s = makeStore(d) { n.bump(); try await Task.sleep(for: .milliseconds(200)); return REAL }
        async let x: Void = s.refresh()
        async let y: Void = s.refresh()
        _ = await (x, y)
        #expect(n.count == 1)
        #expect(await s.needsFallback == false)
    }
    @Test func fetchErrorKeepsSnapshot() async throws {
        let d = tmp(); defer { try? FileManager.default.removeItem(at: d) }
        try Data(feedJSON().utf8).write(to: d.appending(path: "usage.json"))
        let s = makeStore(d) { throw CLIError.timedOut }
        await s.load()
        await s.refresh()
        #expect(await s.snapshot?.session?.percent == 22)
        #expect(await s.lastError == "Timed out")
    }
    @Test func oldFeedNeedsFallback() async throws {
        let d = tmp(); defer { try? FileManager.default.removeItem(at: d) }
        try Data(feedJSON(captured: 1_795_766_400 - 600).utf8).write(to: d.appending(path: "usage.json"))
        let s = makeStore(d)
        await s.load()
        #expect(await s.needsFallback == true)
    }
}

@Suite struct DiagnosticsTests {
    @Test func statuslineDetection() {
        let on = #"{"statusLine":{"type":"command","command":"/usr/bin/python3 -I /x/statusline/hud_tee.py claude-statusline"}}"#
        #expect(Diagnostics.statuslineInstalled(settings: Data(on.utf8)) == true)
        #expect(Diagnostics.statuslineInstalled(settings: Data(#"{"statusLine":{"command":"other"}}"#.utf8)) == false)
        #expect(Diagnostics.statuslineInstalled(settings: Data("{}".utf8)) == false)
        #expect(Diagnostics.statuslineInstalled(settings: Data("not json".utf8)) == nil)
    }
}

@Suite struct PaceTests {
    // Session window: reset 3h from NOW, so it started 2h ago.
    let reset = NOW + 3 * 3600
    func w(_ p: Double, _ r: Date? = nil) -> UsageWindow { UsageWindow(percent: p, resetsAt: r ?? reset) }
    func s(_ ago: TimeInterval, _ p: Double) -> HistorySample { HistorySample(t: NOW - ago, session: w(p), weekly: nil) }

    @Test func recentRateProjects() {
        // 20% → 30% over the last hour: 10 pts/h, 3h left → 60%.
        let p = Pace.predict(.session, current: w(30), history: [s(3600, 20), s(0, 30)], now: NOW)
        #expect(abs((p?.projectedAtReset ?? 0) - 60) < 0.01)
        #expect(p?.status == .onPace)
        #expect(p?.timeTo100 == nil)
        #expect(p?.lowConfidence == false)
        #expect(abs((p?.vsEven ?? 0) - (30 - 40)) < 0.01)  // 2h of 5h = 40% even
    }
    @Test func highPaceGivesTimeTo100() {
        // 40 pts in the last hour, at 70% → 100% in 45 min.
        let p = Pace.predict(.session, current: w(70), history: [s(3600, 30), s(0, 70)], now: NOW)
        #expect(p?.status == .high)
        #expect(abs((p?.timeTo100 ?? 0) - 45 * 60) < 1)
    }
    @Test func noOldSampleUsesWindowStartAndIsLowConfidence() {
        // 2h elapsed, 20% used, no history → 10 pts/h → 50% at reset, low pace.
        let p = Pace.predict(.session, current: w(20), history: [], now: NOW)
        #expect(abs((p?.projectedAtReset ?? 0) - 50) < 0.01)
        #expect(p?.status == .low)
        #expect(p?.lowConfidence == true)
    }
    @Test func insufficientRightAfterReset() {
        let r = NOW + 5 * 3600 - 10 * 60  // window 10 min old
        #expect(Pace.predict(.session, current: w(5, r), history: [], now: NOW) == nil)
        #expect(Pace.predict(.session, current: nil, history: [], now: NOW) == nil)
        #expect(Pace.predict(.weekly, current: w(8, NOW + 7 * 86400 - 7 * 3600), history: [], now: NOW) == nil)  // 7h into the week
    }
    @Test func ignoresOtherWindowsAndRejectsDrops() {
        let old = HistorySample(t: NOW - 3600, session: w(90, NOW - 60), weekly: nil)  // previous window
        #expect(Pace.predict(.session, current: w(20), history: [old], now: NOW)?.lowConfidence == true)
        // Same window but usage "fell" 10 pts: bad data, no prediction.
        #expect(Pace.predict(.session, current: w(20), history: [s(1800, 30)], now: NOW) == nil)
    }
    @Test func weeklyUsesItsOwnWindow() {
        let wr = NOW + 2 * 86400  // 5 of 7 days elapsed
        let h = [HistorySample(t: NOW - 86400, session: nil, weekly: w(60, wr)),
                 HistorySample(t: NOW, session: nil, weekly: w(70, wr))]
        let p = Pace.predict(.weekly, current: w(70, wr), history: h, now: NOW)
        #expect(abs((p?.projectedAtReset ?? 0) - 90) < 0.01)  // 10 pts/day, 2 days left
        #expect(Pace.predict(.session, current: nil, history: h, now: NOW) == nil)
    }
    @Test func storeRecordsHistory() async throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let feedURL = dir.appending(path: "usage.json"), hist = dir.appending(path: "history.json")
        try Data(feedJSON().utf8).write(to: feedURL)
        let store = UsageStore(feedURL: feedURL, cacheURL: dir.appending(path: "cache.json"), historyURL: hist,
                               fetch: { "" }, now: { NOW })
        await store.load()
        await store.load()  // same reading: no duplicate
        #expect(await store.history.count == 1)
        try Data("garbage".utf8).write(to: hist)
        let fresh = UsageStore(feedURL: feedURL, cacheURL: dir.appending(path: "c2.json"), historyURL: hist,
                               fetch: { "" }, now: { NOW })
        await fresh.load()  // corrupt history dropped, then the current reading recorded
        #expect(await fresh.history.count == 1)
    }
}

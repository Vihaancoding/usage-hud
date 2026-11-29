import Foundation

public struct HistorySample: Codable, Equatable, Sendable {
    public var t: Date
    public var session: UsageWindow?
    public var weekly: UsageWindow?

    public init(t: Date, session: UsageWindow?, weekly: UsageWindow?) {
        self.t = t
        self.session = session
        self.weekly = weekly
    }
}

public enum WindowKind: Sendable {
    case session, weekly
    public var duration: TimeInterval { self == .session ? 5 * 3600 : 7 * 86400 }
    var lookback: TimeInterval { self == .session ? 3600 : 86400 }
    var minSpan: TimeInterval { self == .session ? 30 * 60 : 24 * 3600 }
}

public struct PacePrediction: Equatable, Sendable {
    public enum Status: Equatable, Sendable { case low, onPace, high }
    public var status: Status
    public var projectedAtReset: Double
    public var timeTo100: TimeInterval?
    public var vsEven: Double
    public var lowConfidence: Bool

    public init(status: Status, projectedAtReset: Double, timeTo100: TimeInterval?, vsEven: Double, lowConfidence: Bool) {
        self.status = status
        self.projectedAtReset = projectedAtReset
        self.timeTo100 = timeTo100
        self.vsEven = vsEven
        self.lowConfidence = lowConfidence
    }
}

public enum Pace {
    static let resetSlack: TimeInterval = 180

    public static func predict(_ kind: WindowKind, current: UsageWindow?, history: [HistorySample],
                               now: Date) -> PacePrediction? {
        guard let w = current, w.percent.isFinite, w.resetsAt > now else { return nil }
        let start = w.resetsAt.addingTimeInterval(-kind.duration)
        let elapsed = now.timeIntervalSince(start), remaining = w.resetsAt.timeIntervalSince(now)
        guard elapsed >= kind.minSpan, elapsed <= kind.duration else { return nil }

        let same: [(t: Date, pct: Double)] = history.compactMap { s in
            guard let x = kind == .session ? s.session : s.weekly,
                  abs(x.resetsAt.timeIntervalSince(w.resetsAt)) <= resetSlack,
                  s.t >= start, s.t <= now, x.percent.isFinite else { return nil }
            return (s.t, x.percent)
        }.sorted { $0.t < $1.t }
        // Usage can't drop within a window, so this is bad data.
        if same.contains(where: { $0.pct > w.percent + 1 }) { return nil }

        let cutoff = now.addingTimeInterval(-kind.lookback)
        let anchor = same.last { $0.t <= cutoff } ?? (start, 0)
        let span = now.timeIntervalSince(anchor.t)
        guard span >= kind.minSpan else { return nil }

        let rate = max(0, w.percent - anchor.pct) / span
        let projected = w.percent + rate * remaining
        let status: PacePrediction.Status = projected >= 100 ? .high : projected >= 60 ? .onPace : .low
        let to100 = w.percent < 100 && rate > 0 && projected >= 100 ? (100 - w.percent) / rate : nil
        return PacePrediction(status: status, projectedAtReset: projected, timeTo100: to100,
                              vsEven: w.percent - elapsed / kind.duration * 100,
                              lowConfidence: same.count < 2 || elapsed < 2 * kind.minSpan)
    }

    public static func pruned(_ h: [HistorySample], now: Date) -> [HistorySample] {
        Array(h.filter { now.timeIntervalSince($0.t) <= 8 * 86400 && $0.t <= now.addingTimeInterval(300) }.suffix(5000))
    }
}

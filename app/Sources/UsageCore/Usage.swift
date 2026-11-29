import Foundation

public struct UsageWindow: Codable, Equatable, Sendable {
    public var percent: Double
    public var resetsAt: Date
    public var isOverLimit: Bool { percent >= 100 }

    public init(percent: Double, resetsAt: Date) {
        self.percent = percent
        self.resetsAt = resetsAt
    }

    public static func validated(percent: Double, resetsAt: Date, now: Date) -> UsageWindow? {
        guard percent.isFinite, percent >= 0, resetsAt > now,
              resetsAt.timeIntervalSince(now) <= 8 * 86400 else { return nil }
        return UsageWindow(percent: percent, resetsAt: resetsAt)
    }

    public static func merge(_ a: UsageWindow?, _ b: UsageWindow?) -> UsageWindow? {
        guard let a else { return b }
        guard let b else { return a }
        if abs(a.resetsAt.timeIntervalSince(b.resetsAt)) <= 120 { return b.percent > a.percent ? b : a }
        return a.resetsAt > b.resetsAt ? a : b
    }
}

public enum Source: String, Codable, Sendable { case statusline, cli }

public struct Snapshot: Codable, Equatable, Sendable {
    public var session: UsageWindow?
    public var weekly: UsageWindow?
    public var updatedAt: Date
    public var source: Source

    public init(session: UsageWindow?, weekly: UsageWindow?, updatedAt: Date, source: Source) {
        self.session = session
        self.weekly = weekly
        self.updatedAt = updatedAt
        self.source = source
    }

    public func pruned(_ now: Date) -> Snapshot? {
        var s = self
        s.session = session.flatMap { UsageWindow.validated(percent: $0.percent, resetsAt: $0.resetsAt, now: now) }
        s.weekly = weekly.flatMap { UsageWindow.validated(percent: $0.percent, resetsAt: $0.resetsAt, now: now) }
        return s.session == nil && s.weekly == nil ? nil : s
    }

    public static func combine(_ a: Snapshot?, _ b: Snapshot?) -> Snapshot? {
        guard let a else { return b }
        guard let b else { return a }
        return Snapshot(
            session: UsageWindow.merge(a.session, b.session),
            weekly: UsageWindow.merge(a.weekly, b.weekly),
            updatedAt: max(a.updatedAt, b.updatedAt),
            source: a.updatedAt >= b.updatedAt ? a.source : b.source)
    }
}

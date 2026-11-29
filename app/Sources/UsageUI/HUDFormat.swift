import Foundation
import SwiftUI
import UsageCore

enum HUDFormat {
    enum Tier: Equatable { case normal, warning, over }

    static let staleAfter: TimeInterval = 10 * 60

    static func percentText(_ percent: Double?) -> String {
        guard let percent, percent.isFinite else { return "—" }
        return "\(Int(percent.rounded()))%"
    }

    static func tier(_ percent: Double) -> Tier {
        percent >= 100 ? .over : percent >= 80 ? .warning : .normal
    }

    static func color(_ tier: Tier) -> Color {
        switch tier {
        case .normal: .primary
        case .warning: .primary
        case .over: Color(red: 1.0, green: 0.35, blue: 0.32)
        }
    }

    static func weeklyDetail(_ date: Date, now: Date, locale: Locale = .current, timeZone: TimeZone = .current) -> String {
        let f = DateFormatter()
        f.locale = locale
        f.timeZone = timeZone
        f.setLocalizedDateFormatFromTemplate(date.timeIntervalSince(now) < 86400 ? "jmm" : "EEE")
        return "resets " + f.string(from: date).replacingOccurrences(of: "\u{202F}", with: " ")
    }

    static func sessionDetail(_ date: Date, now: Date) -> String {
        let mins = Int((date.timeIntervalSince(now) / 60).rounded(.up))
        if mins <= 0 { return "resetting" }
        let h = mins / 60, m = mins % 60
        return h == 0 ? "\(m)m left" : m == 0 ? "\(h)h left" : "\(h)h \(m)m left"
    }

    static func progress(_ percent: Double?) -> Double {
        guard let percent, percent.isFinite else { return 0 }
        return min(max(percent / 100, 0), 1)
    }

    static func weeklyReset(_ date: Date, locale: Locale = .current, timeZone: TimeZone = .current) -> String {
        let f = DateFormatter()
        f.locale = locale
        f.timeZone = timeZone
        f.setLocalizedDateFormatFromTemplate("EEE jmm")
        // ICU puts a narrow no-break space before AM/PM.
        return "Resets " + f.string(from: date).replacingOccurrences(of: "\u{202F}", with: " ")
    }

    static func sessionReset(_ date: Date, now: Date) -> String {
        let mins = Int((date.timeIntervalSince(now) / 60).rounded(.up))
        if mins <= 0 { return "Resetting now" }
        if mins < 60 { return "Resets in \(mins) m" }
        let h = mins / 60, m = mins % 60
        if h < 24 { return m == 0 ? "Resets in \(h) h" : "Resets in \(h) h \(m) m" }
        let d = h / 24, hr = h % 24
        return hr == 0 ? "Resets in \(d) d" : "Resets in \(d) d \(hr) h"
    }

    static func freshness(_ updatedAt: Date, now: Date) -> String {
        let s = max(0, now.timeIntervalSince(updatedAt))
        if s < 60 { return "Updated just now" }
        if s < 3600 { return "Updated \(Int(s / 60)) min ago" }
        if s < 86400 { return "Updated \(Int(s / 3600)) h ago" }
        return "Updated \(Int(s / 86400)) d ago"
    }

    static func isStale(_ updatedAt: Date, now: Date) -> Bool {
        now.timeIntervalSince(updatedAt) >= staleAfter
    }

    static func sourceText(_ s: Source) -> String { s == .statusline ? "statusline" : "/usage" }

    static func accessibilityLabel(caption: String, window: UsageWindow?, reset: String) -> String {
        guard let window else { return "\(caption), no data" }
        let over = window.isOverLimit ? ", over limit" : ""
        let r = reset.prefix(1).lowercased() + reset.dropFirst()
        return "\(caption), \(Int(window.percent.rounded())) percent used\(over), \(r)"
    }

    // MARK: Pace

    static func paceText(_ p: PacePrediction?) -> String {
        guard let p else { return "Insufficient data" }
        let ap = p.lowConfidence ? "~" : ""
        let label = switch p.status { case .low: "Low pace"; case .onPace: "On pace"; case .high: "High pace" }
        if let t = p.timeTo100 { return "\(label) · 100% in \(ap)\(shortDuration(t))" }
        return "\(label) · \(ap)\(Int(p.projectedAtReset.rounded()))% at reset"
    }

    static func paceColor(_ p: PacePrediction?) -> Color {
        guard let p else { return .secondary }
        switch p.status {
        case .high: return p.projectedAtReset >= 115 ? color(.over) : Color(red: 1.0, green: 0.72, blue: 0.25)
        case .onPace: return Color(red: 0.30, green: 0.78, blue: 0.45)
        case .low: return .secondary
        }
    }

    static func paceDetail(_ p: PacePrediction?) -> String {
        guard let p else { return "Not enough usage history since the last reset to predict pace" }
        let even = Int(abs(p.vsEven).rounded())
        let side = p.vsEven >= 0 ? "ahead of" : "behind"
        var parts = ["Projected \(Int(p.projectedAtReset.rounded()))% at reset", "\(even) points \(side) an even pace"]
        if p.lowConfidence { parts.append("low confidence: little history in this window") }
        return parts.joined(separator: ", ")
    }

    static func shortDuration(_ t: TimeInterval) -> String {
        let mins = max(1, Int((t / 60).rounded(.up)))
        if mins < 60 { return "\(mins)m" }
        let h = mins / 60, m = mins % 60
        if h < 24 { return m == 0 ? "\(h)h" : "\(h)h \(m)m" }
        return h % 24 == 0 ? "\(h / 24)d" : "\(h / 24)d \(h % 24)h"
    }
}

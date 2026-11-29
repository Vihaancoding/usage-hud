import Foundation

public enum StatuslineFeed {
    public static let defaultURL = FileManager.default.homeDirectoryForCurrentUser
        .appending(path: "Library/Application Support/UsageHUD/usage.json")

    public static func parse(_ data: Data, now: Date) -> Snapshot? {
        guard let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let captured = number(obj["captured_at"]),
              let limits = obj["rate_limits"] as? [String: Any] else { return nil }
        func window(_ key: String) -> UsageWindow? {
            guard let w = limits[key] as? [String: Any],
                  let pct = number(w["used_percentage"]),
                  let reset = number(w["resets_at"]) else { return nil }
            return .validated(percent: pct, resetsAt: Date(timeIntervalSince1970: reset), now: now)
        }
        let s = Snapshot(session: window("five_hour"), weekly: window("seven_day"),
                         updatedAt: Date(timeIntervalSince1970: captured), source: .statusline)
        return s.session == nil && s.weekly == nil ? nil : s
    }

    // JSONSerialization bridges booleans to NSNumber too.
    private static func number(_ v: Any?) -> Double? {
        guard let n = v as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID() else { return nil }
        return n.doubleValue
    }
}

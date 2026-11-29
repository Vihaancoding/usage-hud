import Testing
import SwiftUI
import Foundation
import UsageCore
@testable import UsageUI

let en = Locale(identifier: "en_US")

@Test func percentText() {
    #expect(HUDFormat.percentText(86.4) == "86%")
    #expect(HUDFormat.percentText(104) == "104%")
    #expect(HUDFormat.percentText(nil) == "—")
}

@Test func tiers() {
    #expect(HUDFormat.tier(79.9) == .normal)
    #expect(HUDFormat.tier(80) == .warning)
    #expect(HUDFormat.tier(99.9) == .warning)
    #expect(HUDFormat.tier(100) == .over)
    #expect(HUDFormat.progress(150) == 1)
    #expect(HUDFormat.progress(nil) == 0)
}

@Test func sessionResetText() {
    let now = Date(timeIntervalSince1970: 1_000_000)
    #expect(HUDFormat.sessionReset(now + 76 * 60, now: now) == "Resets in 1 h 16 m")
    #expect(HUDFormat.sessionReset(now + 42 * 60, now: now) == "Resets in 42 m")
    #expect(HUDFormat.sessionReset(now + 3 * 3600, now: now) == "Resets in 3 h")
    #expect(HUDFormat.sessionReset(now - 5, now: now) == "Resetting now")
}

@Test func weeklyResetText() {
    var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!
    let d = cal.date(from: DateComponents(year: 2026, month: 11, day: 28, hour: 5, minute: 30))! // Saturday
    #expect(HUDFormat.weeklyReset(d, locale: en, timeZone: cal.timeZone) == "Resets Sat 5:30 AM")
}

@Test func ringDetailText() {
    let now = Date(timeIntervalSince1970: 1_000_000)
    #expect(HUDFormat.sessionDetail(now + 76 * 60, now: now) == "1h 16m left")
    #expect(HUDFormat.sessionDetail(now + 42 * 60, now: now) == "42m left")
    #expect(HUDFormat.sessionDetail(now + 3 * 3600, now: now) == "3h left")
    #expect(HUDFormat.sessionDetail(now - 5, now: now) == "resetting")
    var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!
    let sat = cal.date(from: DateComponents(year: 2026, month: 11, day: 28, hour: 5, minute: 30))!
    #expect(HUDFormat.weeklyDetail(sat, now: sat - 40 * 3600, locale: en, timeZone: cal.timeZone) == "resets Sat")
    #expect(HUDFormat.weeklyDetail(sat, now: sat - 3 * 3600, locale: en, timeZone: cal.timeZone) == "resets 5:30 AM")
}

@Test func freshnessText() {
    let now = Date(timeIntervalSince1970: 1_000_000)
    #expect(HUDFormat.freshness(now - 10, now: now) == "Updated just now")
    #expect(HUDFormat.freshness(now - 120, now: now) == "Updated 2 min ago")
    #expect(HUDFormat.freshness(now - 25 * 60, now: now) == "Updated 25 min ago")
    #expect(HUDFormat.freshness(now - 7300, now: now) == "Updated 2 h ago")
    #expect(!HUDFormat.isStale(now - 599, now: now))
    #expect(HUDFormat.isStale(now - 600, now: now))
}

@Test func accessibility() {
    let w = UsageWindow(percent: 86, resetsAt: Date())
    #expect(HUDFormat.accessibilityLabel(caption: "This week", window: w, reset: "Resets Sat 5:30 AM")
        == "This week, 86 percent used, resets Sat 5:30 AM")
}

@Test func paceText() {
    func p(_ st: PacePrediction.Status, _ proj: Double, to100: TimeInterval? = nil, low: Bool = false) -> PacePrediction {
        PacePrediction(status: st, projectedAtReset: proj, timeTo100: to100, vsEven: 6, lowConfidence: low)
    }
    #expect(HUDFormat.paceText(p(.onPace, 84.4)) == "On pace · 84% at reset")
    #expect(HUDFormat.paceText(p(.low, 40, low: true)) == "Low pace · ~40% at reset")
    #expect(HUDFormat.paceText(p(.high, 130, to100: 80 * 60)) == "High pace · 100% in 1h 20m")
    #expect(HUDFormat.paceText(nil) == "Insufficient data")
    #expect(HUDFormat.shortDuration(45 * 60) == "45m")
    #expect(HUDFormat.shortDuration(27 * 3600) == "1d 3h")
    #expect(HUDFormat.paceDetail(p(.onPace, 84)) == "Projected 84% at reset, 6 points ahead of an even pace")
}

@MainActor
@Test func renderStates() throws {
    let now = Date()
    func snap(w: Double?, s: Double?, age: TimeInterval = 20, src: Source = .statusline) -> Snapshot {
        Snapshot(session: s.map { UsageWindow(percent: $0, resetsAt: now + 76 * 60) },
                 weekly: w.map { UsageWindow(percent: $0, resetsAt: now + 40 * 3600) },
                 updatedAt: now - age, source: src)
    }
    // Session: 22% now, 12% an hour ago (on pace). Weekly: 86% now, 70% a day ago (runs out early).
    let hist = [
        HistorySample(t: now - 86400, session: nil, weekly: UsageWindow(percent: 70, resetsAt: now + 40 * 3600)),
        HistorySample(t: now - 3600, session: UsageWindow(percent: 12, resetsAt: now + 76 * 60), weekly: nil),
        HistorySample(t: now - 20, session: UsageWindow(percent: 22, resetsAt: now + 76 * 60),
                      weekly: UsageWindow(percent: 86, resetsAt: now + 40 * 3600)),
    ]
    let cases: [(String, Snapshot?, Bool, String?)] = [
        ("loading", nil, false, nil),
        ("fresh", snap(w: 86, s: 22, age: 120), false, nil),
        ("refreshing", snap(w: 86, s: 22), true, nil),
        ("stale", snap(w: 86, s: 22, age: 25 * 60, src: .cli), false, nil),
        ("error", snap(w: 86, s: 22, age: 300), false, "Timed out"),
        ("one-nil", snap(w: 86, s: nil), false, nil),
        ("over", snap(w: 104, s: 85), false, nil),
    ]
    let dir = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent(".build/hud-renders")
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    for (name, s, refreshing, err) in cases {
        let r = ImageRenderer(content: HUDView(snapshot: s, isRefreshing: refreshing, error: err,
                                               history: name == "fresh" ? hist : [], now: now, animated: false))
        r.scale = 2
        let img = try #require(r.cgImage)
        let rep = NSBitmapImageRep(cgImage: img)
        let png = try #require(rep.representation(using: .png, properties: [:]))
        try png.write(to: dir.appendingPathComponent("\(name).png"))
    }
    let backdrop = ZStack {
        LinearGradient(colors: [Color(white: 0.82), Color(white: 0.62), Color(white: 0.76)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
        HUDView(snapshot: snap(w: 86, s: 22, age: 20), isRefreshing: false, error: nil, history: hist,
                now: now, animated: false)
            .shadow(color: .black.opacity(0.18), radius: 30, y: 14)
    }.frame(width: 760, height: 500)
    let r = ImageRenderer(content: backdrop)
    r.scale = 2
    let img = try #require(r.cgImage)
    try #require(NSBitmapImageRep(cgImage: img).representation(using: .png, properties: [:]))
        .write(to: dir.appendingPathComponent("backdrop.png"))
}

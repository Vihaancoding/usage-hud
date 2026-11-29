import Foundation
import UsageCore

let store = UsageStore()
await store.load()
let wantRefresh = CommandLine.arguments.contains("--refresh")
if wantRefresh { await store.refresh() } else if await store.needsFallback { await store.refresh() }

let fmt = Date.FormatStyle(date: .abbreviated, time: .shortened)
func show(_ w: UsageWindow?) -> String {
    guard let w else { return "—" }
    return String(format: "%.1f%%", w.percent) + (w.isOverLimit ? " OVER" : "") + " resets \(w.resetsAt.formatted(fmt))"
}
if let s = await store.snapshot {
    print("session \(show(s.session)) | weekly \(show(s.weekly)) | source \(s.source.rawValue), \(Int(Date().timeIntervalSince(s.updatedAt)))s old")
} else {
    print("no data")
}
if let e = await store.lastError { print("error: \(e)") }

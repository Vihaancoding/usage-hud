import SwiftUI
import UsageCore

public struct HUDView: View {
    public let snapshot: Snapshot?
    public let isRefreshing: Bool
    public let error: String?
    public let history: [HistorySample]
    public let onRefresh: () -> Void

    var fixedNow: Date?
    var animated = true

    @State private var shown = false
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let size = CGSize(width: 460, height: 318)
    private static let radius: CGFloat = 52

    public init(snapshot: Snapshot?, isRefreshing: Bool, error: String?, history: [HistorySample] = [],
                onRefresh: @escaping () -> Void) {
        self.snapshot = snapshot
        self.isRefreshing = isRefreshing
        self.error = error
        self.history = history
        self.onRefresh = onRefresh
    }

    init(snapshot: Snapshot?, isRefreshing: Bool, error: String?, history: [HistorySample] = [], now: Date,
         animated: Bool, onRefresh: @escaping () -> Void = {}) {
        self.init(snapshot: snapshot, isRefreshing: isRefreshing, error: error, history: history, onRefresh: onRefresh)
        self.fixedNow = now
        self.animated = animated
    }

    public var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { ctx in
            content(now: fixedNow ?? ctx.date)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: Self.radius, style: .continuous))
        .overlay(alignment: .topTrailing) { refreshControl.padding(.top, 20).padding(.trailing, 26) }
        .foregroundStyle(.primary)
        .onHover { hovering = $0 }
        .onAppear { shown = true }
    }

    private func content(now: Date) -> some View {
        let live = animated ? shown : true
        let weekly = snapshot?.weekly, session = snapshot?.session
        return ZStack(alignment: .bottom) {
            HStack(alignment: .bottom, spacing: 34) {
                RingColumn(diameter: 200, line: 16, numeral: 46, caption: "This Week", window: weekly,
                           detail: weekly.map { HUDFormat.weeklyDetail($0.resetsAt, now: now) },
                           pace: Pace.predict(.weekly, current: weekly, history: history, now: now),
                           live: live, reduceMotion: reduceMotion)
                RingColumn(diameter: 156, line: 12, numeral: 36, caption: "Session", window: session,
                           detail: session.map { HUDFormat.sessionDetail($0.resetsAt, now: now) },
                           pace: Pace.predict(.session, current: session, history: history, now: now),
                           live: live, reduceMotion: reduceMotion)
                    .padding(.bottom, 1)
            }
            .padding(.bottom, 30)
            status(now: now).padding(.bottom, 10)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
    }

    @ViewBuilder private func status(now: Date) -> some View {
        Group {
            if let error {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(HUDFormat.color(.over))
            } else if snapshot == nil {
                Text(isRefreshing ? "Loading usage…" : "Waiting for usage data").opacity(0.6)
            } else if let s = snapshot, HUDFormat.isStale(s.updatedAt, now: now) {
                Text(HUDFormat.freshness(s.updatedAt, now: now)).opacity(0.55)
            }
        }
        .font(.caption)
        .lineLimit(1)
        .padding(.horizontal, 40)
    }

    private var refreshControl: some View {
        Group {
            if isRefreshing {
                ProgressView().controlSize(.mini).opacity(0.7)
            } else {
                Button(action: onRefresh) {
                    Image(systemName: "arrow.clockwise").font(.caption)
                }
                .buttonStyle(.plain)
                .opacity(hovering ? 0.7 : 0)
            }
        }
        .frame(width: 16, height: 16)
        .accessibilityLabel(isRefreshing ? "Refreshing" : "Refresh")
    }
}

private struct RingColumn: View {
    let diameter: CGFloat, line: CGFloat, numeral: CGFloat
    let caption: String
    let window: UsageWindow?
    let detail: String?
    let pace: PacePrediction?
    let live: Bool
    let reduceMotion: Bool

    var body: some View {
        let tier = window.map { HUDFormat.tier($0.percent) } ?? .normal
        let tint = HUDFormat.color(tier)
        let progress = live ? HUDFormat.progress(window?.percent) : 0
        let well = diameter - line * 2
        VStack(spacing: 14) {
            ZStack {
                Circle().stroke(.primary.opacity(0.12), lineWidth: line)
                Circle()
                    .fill(.primary.opacity(0.05))
                    .overlay(Circle().strokeBorder(.primary.opacity(0.10), lineWidth: 0.8))
                    .overlay(Circle().strokeBorder(.black.opacity(0.06), lineWidth: 5).blur(radius: 4).clipShape(Circle()))
                    .frame(width: well, height: well)
                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(tint.opacity(0.85), style: StrokeStyle(lineWidth: line, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.8), value: progress)
                VStack(spacing: 6) {
                    numeralText(tint: tier == .over ? tint : .primary)
                    Text(detail ?? " ")
                        .font(numeral > 40 ? .body : .callout)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .frame(width: well - 24)
            }
            .padding(line / 2)
            .frame(width: diameter, height: diameter)
            VStack(spacing: 4) {
                Text(caption)
                    .font(.body)
                    .foregroundStyle(.secondary)
                paceLine
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(HUDFormat.accessibilityLabel(caption: caption, window: window, reset: detail ?? "")
            + (showsPace ? ". \(HUDFormat.paceText(pace)). \(HUDFormat.paceDetail(pace))" : ""))
    }

    private var showsPace: Bool { window.map { !$0.isOverLimit } ?? false }

    private var paceLine: some View {
        let tint = HUDFormat.paceColor(pace)
        let solid = pace.map { !$0.lowConfidence } ?? false
        return HStack(spacing: 5) {
            Group {
                if solid { Circle().fill(tint) } else { Circle().strokeBorder(tint, lineWidth: 1.2) }
            }
            .frame(width: 6, height: 6)
            Text(HUDFormat.paceText(pace))
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .fixedSize()
        }
        .opacity(showsPace ? 1 : 0)
        .help(HUDFormat.paceDetail(pace))
    }

    private func numeralText(tint: Color) -> some View {
        Text(HUDFormat.percentText(window?.percent))
            .font(.system(size: numeral, weight: .medium))
            .monospacedDigit()
            .foregroundStyle(tint)
            .minimumScaleFactor(0.6)
            .lineLimit(1)
    }
}

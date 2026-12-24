import SwiftUI
import Charts

// MARK: - Tone

extension HubTone {
    /// What the server's verdict looks like. Words travel with every dot — a
    /// colour alone is not a reading anybody colour-blind can take.
    var color: Color {
        switch self {
        case .good: return SR.good
        case .watch: return SR.accent
        case .bad: return SR.error
        case .none: return SR.inkGhost
        }
    }
}

// MARK: - Heart rate, today

/// The last twenty-four hours of heart rate, as a line — the samples the tab
/// used to list eight at a time.
///
/// Sleep and workouts are shaded behind it because they are what explain its
/// shape: the trough is the night, the spike is the run. Without them a reader
/// has to remember when they slept to read their own chart.
struct HeartRateDay: View {
    let timeline: HeartTimeline
    @Environment(\.srPoster) private var poster

    private struct Span: Identifiable {
        let start: Date
        let end: Date
        let kind: String
        var id: String { "\(kind)-\(start.timeIntervalSince1970)" }
    }

    private static let iso: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
    private static let isoPlain = ISO8601DateFormatter()

    private static func date(_ raw: String) -> Date? { iso.date(from: raw) ?? isoPlain.date(from: raw) }

    /// Sleep is UNIONED before it is drawn. Stages from two sources overlap, and
    /// stacking translucent bands darkens exactly the hours that were counted
    /// twice — which is the /health sleep bug again, in paint.
    private var spans: [Span] {
        let window = (Date(timeIntervalSince1970: TimeInterval(timeline.from)), Date(timeIntervalSince1970: TimeInterval(timeline.to)))
        func clip(_ s: Date, _ e: Date) -> (Date, Date)? {
            let a = max(s, window.0), b = min(e, window.1)
            return a < b ? (a, b) : nil
        }
        var sleep: [(Date, Date)] = timeline.sleep
            .filter { ($0.stage ?? "") != "awake" && ($0.stage ?? "") != "inBed" }
            .compactMap { s in Self.date(s.start).flatMap { a in Self.date(s.end).flatMap { clip(a, $0) } } }
            .sorted { $0.0 < $1.0 }
        var merged: [(Date, Date)] = []
        for s in sleep {
            if let last = merged.last, s.0 <= last.1.addingTimeInterval(20 * 60) {
                merged[merged.count - 1].1 = max(last.1, s.1)
            } else {
                merged.append(s)
            }
        }
        sleep = merged
        let workouts = timeline.workouts.compactMap { w in Self.date(w.start).flatMap { a in Self.date(w.end).flatMap { clip(a, $0) } } }
        return sleep.map { Span(start: $0.0, end: $0.1, kind: "Sleep") }
            + workouts.map { Span(start: $0.0, end: $0.1, kind: "Workout") }
    }

    var body: some View {
        let points = timeline.points
        VStack(alignment: .leading, spacing: 10) {
            if points.isEmpty {
                Text("No heart rate from this iPhone in the last day. It arrives with the next sync from Apple Health.")
                    .font(SR.Text.secondary())
                    .foregroundStyle(SR.inkMuted)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Chart {
                    ForEach(spans) { span in
                        RectangleMark(xStart: .value("From", span.start), xEnd: .value("To", span.end))
                            .foregroundStyle((span.kind == "Sleep" ? asleep : workout).opacity(poster == nil ? 0.14 : 0.24))
                    }
                    if let resting = timeline.restingHeartRate {
                        RuleMark(y: .value("Resting", resting.value))
                            .foregroundStyle(SR.inkMuted)
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                            .annotation(position: .top, alignment: .leading) {
                                Text("resting \(Int(resting.value))")
                                    .font(SR.Text.mono(11))
                                    .foregroundStyle(SR.inkMuted)
                            }
                    }
                    ForEach(points) { p in
                        LineMark(x: .value("Time", p.at), y: .value("bpm", p.bpm))
                            .foregroundStyle(poster?.mark ?? SR.Hue.health.onPage)
                            .interpolationMethod(.monotone)
                            .lineStyle(StrokeStyle(lineWidth: 1.8))
                    }
                }
                // Fitted to the readings. The shaded bands have no y of their
                // own and pull an automatic domain down to zero, which spent
                // half the card on beats per minute nobody's heart reaches.
                .chartYScale(domain: yDomain(points))
                .chartXAxis {
                    AxisMarks(values: .stride(by: .hour, count: 6)) { _ in
                        AxisGridLine().foregroundStyle(SR.line)
                        AxisValueLabel(format: .dateTime.hour()).font(SR.mono(11)).foregroundStyle(SR.inkMuted)
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { _ in
                        AxisGridLine().foregroundStyle(SR.line)
                        AxisValueLabel().font(SR.mono(11)).foregroundStyle(SR.inkMuted)
                    }
                }
                .frame(height: 170)
                .accessibilityLabel("Heart rate over the last 24 hours")

                HStack(spacing: 14) {
                    legend(asleep.opacity(poster == nil ? 0.4 : 0.6), "Sleep")
                    legend(workout.opacity(poster == nil ? 0.4 : 0.6), "Workout")
                    Spacer()
                    Text("15-min averages").font(SR.Text.mono()).foregroundStyle(SR.inkMuted)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The colours those two are on the line either side of it.
    private var asleep: Color { poster?.two ?? SR.Hue.daydream.onPage }
    private var workout: Color { poster?.three ?? SR.Hue.steps.onPage }

    private func yDomain(_ points: [HeartTimeline.Point]) -> ClosedRange<Double> {
        var values = points.map(\.bpm)
        if let resting = timeline.restingHeartRate?.value { values.append(resting) }
        let low = (values.min() ?? 40) - 8
        let high = (values.max() ?? 160) + 8
        return max(0, low)...max(low + 20, high)
    }

    private func legend(_ color: Color, _ label: String) -> some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 10, height: 10)
            Text(label).font(SR.Text.mono()).foregroundStyle(SR.inkMuted)
        }
    }
}

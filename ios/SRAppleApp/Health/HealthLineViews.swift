import MapKit
import SwiftUI

// The Health tab, drawn: your rings, the line that leaves them, and what it
// runs through. `HealthLine` and `HomeBody` decide what is said; the stops are
// the ones Home draws (`HomeBody.Stop.drawn`).

// MARK: - The rings

/// Where Health's line starts: today's Move, Exercise and Stand open on the
/// page, with readiness in the middle of them and the figures beside.
///
/// The card this replaced was a door to nothing: it says how you are, and each
/// figure under it opens its own page.
struct HealthRingsHead: View {
    let readiness: HomeBriefing.Readiness?
    let rings: ActivityRingsStore.Rings?
    /// "Updated 5m ago": the site's figures, not the rings.
    var updated: String? = nil
    @EnvironmentObject private var router: Router
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.srPoster) private var poster

    /// Nothing to put in the middle and nothing round it.
    static func empty(_ readiness: HomeBriefing.Readiness?, _ rings: ActivityRingsStore.Rings?) -> Bool {
        readiness == nil && rings?.isEmpty != false
    }

    var body: some View {
        // Beside each other; the words above once they are too large for that,
        // so there is nothing between the rings and the line leaving them.
        let large = typeSize.isAccessibilitySize
        let layout = large
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 20))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 22))
        layout {
            if large { figures }
            HealthRings(middle: middle, under: under, rings: rings)
                .frame(width: 176, height: 176)
                .srLineStart(.bottom)
                .srLampHere()
            if !large { figures }
        }
        .padding(.horizontal, SRLine.trailing)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        // "Ask jkai" about today's health, handed over by date (a
        // `health_day` ref), from a long press.
        .contextMenu {
            if AccessStore.shared.allows(.chat) {
                Button(action: askJkai) { Label("Ask jkai about today", systemImage: "sparkle") }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityActions {
            if AccessStore.shared.allows(.chat) { Button("Ask jkai about today", action: askJkai) }
        }
        .accessibilityIdentifier("health-readiness")
    }

    private var figures: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array((rings?.all ?? []).enumerated()), id: \.offset) { index, ring in
                if let ring { row(ring, tint: SRGoalRings.tints(on: poster)[index]) }
            }
            if rings?.isEmpty != false {
                Text("No rings from this iPhone yet")
                    .font(SR.Text.secondary(14))
                    .foregroundStyle(SR.inkMuted)
            }
            if let updated {
                Text(updated)
                    .font(SR.Text.mono())
                    .foregroundStyle(SR.inkMuted)
            }
        }
    }

    private func row(_ ring: ActivityRingsStore.Ring, tint: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 9) {
            Circle().fill(tint).frame(width: 9, height: 9)
            VStack(alignment: .leading, spacing: 0) {
                Text(ring.label)
                    .font(SR.Text.secondary(14))
                    .foregroundStyle(SR.inkSecondary)
                reading(ring)
            }
        }
    }

    private func reading(_ ring: ActivityRingsStore.Ring) -> some View {
        let value = Text(verbatim: String(Int(ring.value.rounded())))
            .font(SRType.rounded(18, .heavy, .headline).monospacedDigit())
            .foregroundColor(SR.ink)
        let goal = Text(verbatim: " of \(Int(ring.goal.rounded())) \(ring.unit)")
            .font(SR.Text.mono(13))
            .foregroundColor(SR.inkMuted)
        return value + goal
    }

    private var middle: String {
        if let readiness { return String(Int(readiness.score.rounded())) }
        return rings?.move.map { "\(Int(($0.fraction * 100).rounded(.down)))%" } ?? "—"
    }

    private var under: String {
        readiness?.label ?? (rings?.move == nil ? "" : "Move")
    }

    private func askJkai() {
        router.ask("About my health today: ", refs: [.healthDay(TurnRef.localDay())])
    }

    /// "Readiness 72, Primed. Move 412 of 600 kcal, Exercise 22 of 30 min, …"
    private var spoken: String {
        let ready = readiness.map { "Readiness \(Int($0.score.rounded())), \($0.label)" }
        let round = (rings?.all ?? []).compactMap { $0?.spoken }.joined(separator: ", ")
        return [ready, round.isEmpty ? nil : round, updated].compactMap { $0 }.joined(separator: ". ")
    }
}

/// Move, Exercise and Stand, nested the way the Watch draws them. A ring with
/// no reading is its track alone.
struct HealthRings: View {
    let middle: String
    let under: String
    let rings: ActivityRingsStore.Rings?
    @Environment(\.srPoster) private var poster

    var body: some View {
        let tints = SRGoalRings.tints(on: poster)
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            let line = side * 0.082, step = side * 0.1
            let all = rings?.all ?? [nil, nil, nil]
            ZStack {
                ForEach(0..<3, id: \.self) { index in
                    ring(all[index], tint: tints[index], width: line)
                        .padding(CGFloat(index) * step + line / 2)
                }
                VStack(spacing: -2) {
                    Text(middle)
                        .font(SRType.rounded(side * 0.2, .heavy, .largeTitle).monospacedDigit())
                        .foregroundStyle(SR.ink)
                    if !under.isEmpty {
                        Text(under)
                            .font(SR.Text.label(12))
                            .foregroundStyle(SR.inkSecondary)
                    }
                }
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                // Inside the third ring.
                .frame(width: side - 2 * (step * 2 + line) - 8)
            }
            .frame(width: side, height: side)
            .animation(.easeInOut(duration: 0.4), value: rings)
        }
        .accessibilityHidden(true)
    }

    private func ring(_ reading: ActivityRingsStore.Ring?, tint: Color, width: CGFloat) -> some View {
        ZStack {
            Circle().stroke(tint.opacity(0.18), lineWidth: width)
            if let reading {
                Circle()
                    .trim(from: 0, to: max(0, min(1, reading.fraction)))
                    .stroke(tint, style: StrokeStyle(lineWidth: width, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
        }
    }
}

/// Where the figures go until the site has answered: the page's shape, so
/// nothing under it moves when they land.
struct HealthWaiting: View {
    var body: some View {
        ForEach(0..<4, id: \.self) { _ in
            SRStopRow(stop: SRStop(mark: .ring(SR.inkGhost), title: "Last night", detail: "18m more than your normal", figure: "7h 24m"))
        }
        .redacted(reason: .placeholder)
        .accessibilityHidden(true)
    }
}

// MARK: - The day's heart rate

/// The stop that is a picture: the last day from this iPhone, on the line
/// between the night and the rest of today.
struct HealthHeartStop: View {
    /// Not observed: only the words under the chart follow the upload queue.
    let companion: Companion
    let paired: Bool
    let timeline: HeartTimeline?
    let failed: Bool

    var body: some View {
        SRLineRow(mark: .symbol("waveform.path.ecg", .health), tint: SR.Hue.health.onPage, alignment: .top) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline, spacing: 13) {
                    SRStopWords(title: "Heart rate", detail: range)
                    Spacer(minLength: 0)
                    if let last = timeline?.points.last {
                        VStack(alignment: .trailing, spacing: 0) {
                            Text("\(Int(last.bpm.rounded())) bpm")
                                .font(SRType.rounded(18, .heavy, .headline).monospacedDigit())
                                .foregroundStyle(SR.ink)
                            // As of the last upload, which may be hours ago.
                            Text(HomeBriefing.clock(last.at, .current))
                                .font(SR.Text.mono())
                                .foregroundStyle(SR.inkMuted)
                        }
                        .fixedSize()
                    }
                }
                .accessibilityElement(children: .combine)
                picture
                HeartFoot(companion: companion)
            }
            .padding(.top, 4)
        }
        .padding(.vertical, 6)
    }

    @ViewBuilder
    private var picture: some View {
        if !paired {
            // A fresh install: an empty tab must still say how to fill it.
            words("Connect the companion to upload from Apple Health, and your heart rate appears here as a day’s line.")
        } else if let timeline {
            HeartRateDay(timeline: timeline)
        } else if failed {
            words("Heart rate did not load. Pull to try again.")
        } else {
            ProgressView().tint(SR.accent).frame(maxWidth: .infinity, minHeight: 120)
        }
    }

    /// "Last 24 hours, 47 to 131".
    private var range: String? {
        guard let beats = timeline?.points.map(\.bpm), let low = beats.min(), let high = beats.max() else { return nil }
        return "Last 24 hours, \(Int(low.rounded())) to \(Int(high.rounded()))"
    }

    private func words(_ text: String) -> some View {
        Text(text)
            .font(SR.Text.secondary())
            .foregroundStyle(SR.inkMuted)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Whose it is and how fresh, alone in observing `Companion`: a fix or an
/// upload redraws this line and not the tab.
private struct HeartFoot: View {
    @ObservedObject var companion: Companion

    var body: some View {
        Text(["From this iPhone, and only you can see it.", state].compactMap { $0 }.joined(separator: " "))
            .font(SR.Text.mono())
            .foregroundStyle(SR.inkMuted)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var state: String? {
        if companion.queueCount > 0 { return "\(companion.queueCount) waiting to upload." }
        if let latest = companion.records.first { return "Latest \(shortAgo(latest.start)) ago." }
        return nil
    }
}

// MARK: - The ways on

/// A page this one leads to, as a stop.
struct HealthDoorStop: View {
    let door: HealthLine.Door

    var body: some View {
        SRStopRow(stop: SRStop(mark: .symbol(symbol, hue), title: door.title, detail: door.detail, figure: door.figure,
                               figureColour: door.tone.colour, detailLines: 2, tint: hue.onPage))
    }

    private var symbol: String {
        switch door.kind {
        case .goals: return "target"
        case .sleep: return "bed.double.fill"
        case .activities: return "figure.run"
        case .insights: return "sparkle.magnifyingglass"
        case .routes: return "map.fill"
        case .segments: return "flag.checkered"
        }
    }

    private var hue: SR.Hue {
        switch door.kind {
        case .goals: return .rings
        case .sleep: return .daydream
        case .activities: return .health
        case .insights: return .flows
        case .routes: return .trips
        case .segments: return .steps
        }
    }
}

// MARK: - The family

/// Somebody whose phone says where it is, as this one was last told. Opens in
/// Maps.
struct HealthFamilyStop: View {
    let member: FamilyMember
    let faces: FamilyFaces

    var body: some View {
        Button(action: openInMaps) {
            SRStopRow(stop: SRStop(mark: .face(id: member.id, subject: nil, name: member.name, faces: faces), title: member.name,
                                   detail: detail, figure: stale ? "Stale" : nil, figureColour: SR.warn, detailLines: 2))
        }
        .buttonStyle(.plain)
        .disabled(member.location == nil)
        .accessibilityHint(member.location == nil ? "" : "Opens in Maps")
    }

    private var detail: String {
        guard let point = member.location else { return member.sharing ? "Waiting for a location" : "Location sharing paused" }
        return "\(point.moving ? "Moving" : "Still"), \(shortAgo(point.recorded)) ago, within \(Int(point.accuracy)) m"
    }

    /// Twenty minutes with nothing new.
    private var stale: Bool {
        guard let point = member.location else { return false }
        return (parseTimestamp(point.recorded)?.timeIntervalSinceNow ?? -.infinity) < -1200
    }

    private func openInMaps() {
        guard let point = member.location else { return }
        SRHaptic.tap()
        let place = CLLocationCoordinate2D(latitude: point.latitude, longitude: point.longitude)
        MKMapItem(placemark: MKPlacemark(coordinate: place)).openInMaps()
    }
}

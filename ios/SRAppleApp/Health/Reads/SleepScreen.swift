import SwiftUI

/// Sleep, which is a measure like the others with last night inside it: the
/// night in its stages, the last week as the strap and the Watch each had it,
/// what else the two read overnight, and what the site makes of it all.
///
/// Two devices, never one number. Each stages a night its own way and is read
/// against its own past, so they stand side by side and are never averaged or
/// added. (Wrist and skin are 2.6 °C apart, so temperature comes as a change
/// from each one's own normal.)
///
/// `GET api/native/health/measures/sleep` for the measure; the rest is the
/// hub's, which the Health page already holds. Either stands without the other.
struct SleepAnalyticsScreen: View {
    @ObservedObject var hub: HealthHubStore
    @StateObject private var store = ReadStore<MeasureRead>(ReadPath.measure("sleep"))

    private let hue = SR.Hue.daydream

    var body: some View {
        ReadPage(title: "Sleep", ramp: [hue.onPage], identifier: "sleep-analytics", asOf: store.asOf ?? (hub.current == nil ? nil : hub.asOf), refresh: refresh) {
            if let read = store.value {
                MeasureLine(read: read) {
                    if let sleep = hub.current?.sleep { SleepNights(sleep: sleep) }
                } further: {
                    if let digest = hub.current { SleepOvernight(hub: digest) }
                }
            } else if store.settled, let digest = hub.current, digest.sleep?.lastNight != nil || digest.vitals != nil {
                let night = digest.sleep?.lastNight
                VStack(alignment: .leading, spacing: 0) {
                    ReadTop(sentence: SleepWords.lastNight(night?.asleep, on: night?.date, score: night?.score, today: ReadWords.day(Date())),
                            identifier: "health-measure-sentence")
                    if let sleep = digest.sleep { SleepNights(sleep: sleep) }
                }
                .srPoster(0, foot: 8)
                VStack(alignment: .leading, spacing: 0) { SleepOvernight(hub: digest) }.srPoster(1, room: 10, foot: 8)
            } else {
                ReadWaiting(state: store.settled ? store.state : .loading, what: "Your sleep", retry: again)
            }
        }
        .task {
            // Both, always: the front page's hub may be last evening's, and its
            // last night is not this one's.
            async let read: Void = store.load()
            async let deep: Void = hub.load()
            _ = await (read, deep)
        }
    }

    private func refresh() async {
        async let read: Void = store.load(fresh: true)
        async let deep: Void = hub.load(fresh: true)
        _ = await (read, deep)
    }

    /// See `HealthScreen.reload`: an action that is only a `Task` is named.
    private func again() {
        Task { await refresh() }
    }
}

// MARK: - The nights

/// Last night in its stages, then the seven of them.
struct SleepNights: View {
    let sleep: HubDigest.Sleep

    var body: some View {
        if let night = sleep.lastNight { SleepNightStop(night: night) }
        if !sleep.nights.isEmpty { SleepWeekStop(nights: sleep.nights, note: sleep.note) }
    }
}

struct SleepNightStop: View {
    let night: HubDigest.Sleep.LastNight
    @Environment(\.srPoster) private var poster
    /// What "Awake 1h 38m" takes.
    @ScaledMetric(relativeTo: .subheadline) private var least: CGFloat = 128

    var body: some View {
        let detail = SleepWords.night(night.date, score: night.score, watch: night.watch.map(SleepWords.spaced))
        let title = SleepWords.title(night.date, today: ReadWords.day(Date()))
        ReadPicture(symbol: "bed.double.fill", hue: .daydream, title: title, detail: detail, figure: SleepWords.spaced(night.asleep)) {
            VStack(alignment: .leading, spacing: 10) {
                bar
                // Two columns while there is room, one at the larger sizes.
                LazyVGrid(columns: [GridItem(.adaptive(minimum: least), alignment: .leading)], alignment: .leading, spacing: 7) {
                    ForEach(night.stages) { stage in
                        HStack(spacing: 7) {
                            RoundedRectangle(cornerRadius: 2.5).fill(colour(stage.key)).frame(width: 11, height: 11)
                            Text(stage.label).font(SR.Text.secondary(14)).foregroundStyle(SR.inkSecondary)
                            Text(SleepWords.spaced(stage.display)).font(SRType.rounded(14, .bold, .subheadline).monospacedDigit()).foregroundStyle(SR.ink)
                        }
                        .lineLimit(1)
                    }
                }
                if !night.detail.isEmpty {
                    Text(night.detail.joined(separator: ", ").heldTogether).font(SR.Text.secondary(14)).foregroundStyle(SR.inkMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(ReadWords.spoken(title, SleepWords.spaced(night.asleep), detail))
        .accessibilityValue((night.stages.map { "\($0.label) \(SleepWords.spaced($0.display))" } + night.detail).joined(separator: ", "))
        .accessibilityIdentifier("sleep-last-night")
    }

    private var bar: some View {
        let total = max(night.stages.reduce(0) { $0 + $1.minutes }, 1), gaps = CGFloat(max(0, night.stages.count - 1)) * 2
        return GeometryReader { geo in
            HStack(spacing: 2) {
                ForEach(night.stages) { stage in
                    colour(stage.key).frame(width: max(1, (geo.size.width - gaps) * stage.minutes / total))
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
        }
        .frame(height: 18)
    }

    /// Deep strongest and light the same hue behind it; REM a colour of its
    /// own; awake no colour. Each has its word beside it.
    private func colour(_ stage: String) -> Color {
        let own = poster?.mark ?? SR.Hue.daydream.onPage
        switch stage {
        case "deep": return own
        case "light": return own.opacity(0.42)
        case "rem": return poster?.two ?? SR.Hue.trips.onPage
        default: return SR.ink.opacity(0.22)
        }
    }
}

/// Seven nights, a row each: what the strap had, what the Watch had, and the
/// strap's score, each under its own name.
struct SleepWeekStop: View {
    let nights: [HubDigest.Sleep.Night]
    let note: String
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        ReadPicture(symbol: "calendar", hue: .daydream, title: "The last seven nights", detail: "What each had you down for") {
            VStack(alignment: .leading, spacing: 0) {
                if typeSize.isAccessibilitySize { listed } else { table }
                if !note.isEmpty {
                    Text(note.heldTogether).font(SR.Text.secondary(14)).foregroundStyle(SR.inkMuted).fixedSize(horizontal: false, vertical: true).padding(.top, 8)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("sleep-week")
    }

    /// No room for four across at the largest sizes: a night under a night.
    private var listed: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(nights.reversed()) { night in
                VStack(alignment: .leading, spacing: 1) {
                    Text(SleepWords.day(night.date)).foregroundStyle(SR.ink)
                    Text(SleepWords.had(strap: night.whoop, watch: night.watch, score: night.score).heldTogether).foregroundStyle(SR.inkSecondary)
                }
                .font(SR.Text.secondary(14))
                .accessibilityElement(children: .combine)
            }
        }
    }

    private var table: some View {
        Grid(alignment: .trailing, horizontalSpacing: 14, verticalSpacing: 8) {
            GridRow {
                Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
                ForEach(["Strap", "Watch", "Score"], id: \.self) {
                    Text($0).font(SR.Text.label(12)).foregroundStyle(SR.inkMuted).lineLimit(1).fixedSize().accessibilityHidden(true)
                }
            }
            ForEach(nights.reversed()) { night in
                Rectangle().fill(SR.line).frame(height: 1).gridCellUnsizedAxes(.horizontal).accessibilityHidden(true)
                GridRow {
                    Text(SleepWords.day(night.date))
                        .font(SR.Text.secondary(14))
                        .foregroundStyle(SR.inkSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityLabel(SleepWords.row(night.date, strap: night.whoop, watch: night.watch, score: night.score))
                    value(SleepWords.hours(night.whoop), strong: true)
                    value(SleepWords.hours(night.watch), strong: false)
                    value(night.score.map { "\(Int($0.rounded()))%" } ?? "—", strong: false)
                }
            }
        }
    }

    private func value(_ text: String, strong: Bool) -> some View {
        Text(text)
            .font(SRType.rounded(14, strong ? .bold : .medium, .subheadline).monospacedDigit())
            .foregroundStyle(text == "—" ? SR.inkGhost : strong ? SR.ink : SR.inkSecondary)
            .lineLimit(1)
            // Every one the same size, whatever is beside it: the day is what
            // gives way.
            .fixedSize()
            // Said once, with its night.
            .accessibilityHidden(true)
    }
}

// MARK: - Overnight, both ways

/// What each device read overnight, and then the site's dials on sleep.
struct SleepOvernight: View {
    let hub: HubDigest

    /// Its sleep instruments, in the order they are read.
    static let instruments = ["balance", "sri", "circadian"]

    var body: some View {
        if let vitals = hub.vitals, !vitals.rows.isEmpty {
            SRLineHeading(text: "Overnight, both ways")
            ForEach(vitals.rows) { VitalStop(row: $0) }
            if !vitals.note.isEmpty { ReadSays(text: vitals.note, identifier: "sleep-vitals-note") }
        }
        // The balance is a dial and a tripwire. Once it has gone over its line
        // the tripwire says so, and says the rest of it too: one of them.
        let balance = hub.tripwires.first { $0.key == "sleep-balance" && $0.live }
        let dials = Self.instruments.filter { balance == nil || $0 != "balance" }.compactMap { key in hub.instruments.first { $0.key == key } }
        if !dials.isEmpty || balance != nil {
            SRLineHeading(text: "What the site makes of it")
            if let balance { TripwireStop(tripwire: balance) }
            ForEach(dials) { InstrumentStop(instrument: $0) }
        }
    }
}

/// One of the things both of them read, the strap's beside the Watch's.
struct VitalStop: View {
    let row: HubDigest.Vitals.Row

    private var hue: SR.Hue {
        switch row.key {
        case "breathing": return .trips
        case "temperature": return .alerts
        case "spo2": return .flows
        default: return .health
        }
    }

    private var symbol: String {
        switch row.key {
        case "rhr": return "heart.fill"
        case "hrv": return "waveform.path"
        case "breathing": return "lungs.fill"
        case "spo2": return "drop.fill"
        case "temperature": return "thermometer.medium"
        default: return "circle.fill"
        }
    }

    private var tone: Color {
        switch row.tone {
        case .good: return SR.good
        case .watch: return SR.warn
        case .bad: return SR.error
        case .none: return SR.inkSecondary
        }
    }

    var body: some View {
        SRLineRow(mark: .symbol(symbol, hue), tint: hue.onPage, alignment: .top) {
            VStack(alignment: .leading, spacing: 9) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    SRStopWords(title: row.label, titleLines: 2)
                    Spacer(minLength: 0)
                    if row.disagree != nil { Text("Apart").font(SRType.rounded(16, .heavy, .headline)).foregroundStyle(tone) }
                }
                // Side by side while they fit; one over the other at the
                // largest sizes, where neither would be readable squeezed.
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: 16) { both }
                    VStack(alignment: .leading, spacing: 12) { both }
                }
                if let words = row.disagree ?? row.agreement {
                    Text(words.heldTogether).font(SR.Text.secondary(14)).foregroundStyle(SR.inkSecondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.top, 4)
            .padding(.bottom, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(SleepWords.vital(row.label, strap: row.whoop.map(said), watch: row.apple.map(said), words: row.disagree ?? row.agreement))
        .accessibilityIdentifier("health-vital-\(row.key)")
    }

    private func said(_ reading: HubDigest.Vitals.Reading) -> String { "\(reading.displayWithUnit), \(reading.baseline)" }

    @ViewBuilder
    private var both: some View {
        VitalReading(device: "Strap", reading: row.whoop, colour: hue.onPage)
        VitalReading(device: "Watch", reading: row.apple, colour: hue.onPage)
    }
}

private struct VitalReading: View {
    let device: String
    let reading: HubDigest.Vitals.Reading?
    let colour: Color

    /// "vs 53 baseline", and which night it was where that was not the last.
    private var against: String {
        guard let reading else { return "No reading" }
        guard let night = reading.asOf else { return reading.baseline }
        return "\(reading.baseline), as of \(SleepWords.day(night))"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(device).font(SR.Text.label(12)).foregroundStyle(SR.inkMuted)
            // Under "Breathing rate", and beside another: the breaths are said.
            Text((reading?.displayWithUnit ?? "—").replacingOccurrences(of: " breaths/min", with: " /min").heldTogether)
                .font(SRType.rounded(18, .heavy, .headline).monospacedDigit())
                .foregroundStyle(reading == nil ? SR.inkGhost : SR.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(against.heldTogether)
                .font(SR.Text.mono(12))
                .foregroundStyle(SR.inkMuted)
                .fixedSize(horizontal: false, vertical: true)
            if let series = reading?.series, series.count > 1 {
                SRTrend(trend: .days(series), colour: colour).padding(.top, 5)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

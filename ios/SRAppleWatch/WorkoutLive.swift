import SwiftUI
import WatchKit

/// The screen from the count to the summary. Across: the buttons, the figures,
/// the music. Up and down, by finger or crown: one set of figures to the next.
struct WorkoutScreen: View {
    enum Side: Hashable { case controls, figures, music }

    @EnvironmentObject private var recorder: WorkoutRecorder
    @State private var side: Side = WorkoutDemo.side

    var body: some View {
        switch recorder.stage {
        case .idle: EmptyView()
        case .asking:
            VStack(spacing: 8) {
                ProgressView()
                Text("Getting ready").font(WatchInk.mono(13)).foregroundStyle(WatchInk.creamFaint)
            }
        case .counting(let n):
            VStack(spacing: 2) {
                Text("\(n)").font(.system(size: 92, weight: .heavy, design: .rounded)).foregroundStyle(WatchInk.accent)
                    .contentTransition(.numericText(countsDown: true))
                Text(recorder.choice?.title ?? "").font(WatchInk.mono(13)).foregroundStyle(WatchInk.creamSoft).lineLimit(1)
            }
            .animation(.snappy, value: n)
        case .running, .paused:
            TabView(selection: $side) {
                WorkoutControls { withAnimation { side = .figures } }.tag(Side.controls)
                WorkoutFiguresPages().tag(Side.figures)
                // Whatever is playing, on the Watch or the iPhone. It fills the
                // screen alone: nothing may be drawn beside it.
                NowPlayingView().tag(Side.music)
            }
            .tabViewStyle(.page)
        case .saving:
            VStack(spacing: 8) {
                ProgressView()
                Text("Saving to Apple Health").font(WatchInk.mono(13)).foregroundStyle(WatchInk.creamFaint)
            }
        case .saved: WorkoutSummary()
        case .failed(let why):
            ScrollView {
                VStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(WatchInk.bad)
                    Text(why).font(WatchInk.mono(13)).foregroundStyle(WatchInk.cream).multilineTextAlignment(.center)
                    Button("Close") { recorder.close() }
                }
            }
        }
    }
}

// MARK: - The buttons

private struct WorkoutControls: View {
    let back: () -> Void
    @EnvironmentObject private var recorder: WorkoutRecorder
    @AppStorage(WorkoutSetting.voice) private var voice = VoiceFrom.auto.rawValue
    @State private var ending = false

    private var paused: Bool { recorder.stage == .paused }
    private var silent: Bool { voice == VoiceFrom.off.rawValue }

    var body: some View {
        Grid(horizontalSpacing: 8, verticalSpacing: 8) {
            GridRow {
                button("End", "xmark", WatchInk.bad) { ending = true }
                button(paused ? "Resume" : "Pause", paused ? "play.fill" : "pause.fill", WatchInk.warn) {
                    recorder.togglePause()
                    back()
                }
            }
            GridRow {
                button(silent ? "Voice off" : "Voice on", silent ? "speaker.slash.fill" : "speaker.wave.2.fill", WatchInk.accent) {
                    voice = (silent ? VoiceFrom.auto : .off).rawValue
                }
                button("Lock", "drop.fill", WatchInk.readiness) {
                    back()
                    WKInterfaceDevice.current().enableWaterLock()
                }
            }
        }
        .padding(.horizontal, 6)
        .confirmationDialog("End this?", isPresented: $ending, titleVisibility: .visible) {
            Button("Save it") { recorder.end(save: true) }
            Button("Throw it away", role: .destructive) { recorder.end(save: false) }
            Button("Carry on", role: .cancel) { back() }
        }
    }

    private func button(_ title: String, _ symbol: String, _ tint: Color, _ action: @escaping () -> Void) -> some View {
        VStack(spacing: 3) {
            Button(action: action) {
                Image(systemName: symbol).font(.title3.weight(.semibold)).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .buttonStyle(.bordered)
            .tint(tint)
            .accessibilityLabel(title)
            Text(title).font(WatchInk.label(11)).foregroundStyle(WatchInk.creamSoft).lineLimit(1).accessibilityHidden(true)
        }
    }
}

// MARK: - The figures

enum WorkoutPage: String, Hashable { case now, target, lifts, heart, pace, form, climb }

private struct WorkoutFiguresPages: View {
    @EnvironmentObject private var recorder: WorkoutRecorder
    @State private var page: WorkoutPage = WorkoutDemo.page

    private var pages: [WorkoutPage] {
        guard let choice = recorder.choice else { return [.now] }
        var out: [WorkoutPage] = [.now]
        if !(recorder.guide?.steps.isEmpty ?? true) { out.append(.target) }
        if !choice.lifts.isEmpty { out.append(.lifts) }
        out.append(.heart)
        if choice.sport.travels { out.append(.pace) }
        if choice.sport.isRun { out.append(.form) }
        if choice.sport.travels, !choice.indoors { out.append(.climb) }
        return out
    }

    var body: some View {
        TabView(selection: $page) {
            ForEach(pages, id: \.self) { page in
                Group {
                    switch page {
                    case .now: NowPage()
                    case .target: TargetPage()
                    case .lifts: LiftsPage()
                    case .heart: HeartPage()
                    case .pace: PacePage()
                    case .form: FormPage()
                    case .climb: ClimbPage()
                    }
                }
                .padding(.horizontal, 6)
                .tag(page)
            }
        }
        .tabViewStyle(.verticalPage)
        // Over the strip at the top of the first page, and the foot of the others,
        // where it hides the least.
        .overlay(alignment: page == .now ? .top : .bottom) { banner }
        .animation(.snappy, value: recorder.cue)
    }

    /// What has just been said, for whoever missed it.
    @ViewBuilder private var banner: some View {
        if recorder.stage == .paused {
            Banner(text: "Paused", tint: WatchInk.warn)
        } else if let cue = recorder.cue {
            Banner(text: cue.show, tint: cue.kind.tint)
        }
    }
}

private struct Banner: View {
    let text: String
    let tint: Color

    var body: some View {
        Text(text)
            .font(.system(.footnote, design: .rounded, weight: .bold))
            .foregroundStyle(WatchInk.ground)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(tint, in: Capsule())
            .transition(.scale(scale: 0.9).combined(with: .opacity))
    }
}

private extension WorkoutGuide.Cue.Kind {
    var tint: Color {
        switch self {
        case .slower, .high: return WatchInk.bad
        case .faster, .soon: return WatchInk.warn
        case .good, .done: return WatchInk.good
        case .start, .step, .time, .split: return WatchInk.accent
        }
    }
}

enum WorkoutInk {
    static let zones: [Color] = [WatchInk.creamFaint, WatchInk.accent, WatchInk.good, WatchInk.warn, WatchInk.bad]
    static func zone(_ bpm: Double?, max: Double) -> Color {
        bpm.flatMap { ZoneClock.zone($0, max: max) }.map { zones[$0] } ?? WatchInk.cream
    }
}

/// One figure, as big as the room allows. Numbers line up on the left, where
/// they're read at a glance with the arm swinging.
private struct Big: View {
    let value: String
    var unit: String = ""
    var tint: Color = WatchInk.cream
    var size: CGFloat = 38
    var symbol: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(value)
                .font(.system(size: size, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(tint)
            if let symbol { Image(systemName: symbol).font(.system(size: size * 0.45)).foregroundStyle(tint) }
            Text(unit).font(.system(.caption, design: .rounded, weight: .semibold)).foregroundStyle(WatchInk.creamFaint)
            Spacer(minLength: 0)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.5)
        .accessibilityElement(children: .combine)
    }
}

/// A figure with its name, where several share a page.
private struct Cell: View {
    let name: String
    let value: String
    var unit: String = ""
    var tint: Color = WatchInk.cream

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(name).font(WatchInk.label(11)).foregroundStyle(WatchInk.creamFaint).lineLimit(1).minimumScaleFactor(0.7)
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(value).font(.system(size: 25, weight: .semibold, design: .rounded).monospacedDigit()).foregroundStyle(tint)
                Text(unit).font(WatchInk.label(10)).foregroundStyle(WatchInk.creamFaint)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.5)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

private struct NowPage: View {
    @EnvironmentObject private var recorder: WorkoutRecorder

    private var n: WorkoutFigures { recorder.now }
    private var sport: WristSport { recorder.choice?.sport ?? .other }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let guide = recorder.guide, let step = guide.step, let left = guide.left(at: n.elapsed) {
                StepStrip(guide: guide, step: step, left: left)
                    // Clear of the dots down the side.
                    .padding(.trailing, 10)
                    .padding(.bottom, 2)
            } else {
                Text(recorder.guide?.finished == true ? "Done, still recording" : recorder.choice?.title ?? "")
                    .font(.system(.footnote, design: .rounded, weight: .bold)).foregroundStyle(WatchInk.creamSoft).lineLimit(1)
            }
            Spacer(minLength: 0)
            Big(value: WorkoutWords.clock(n.elapsed), tint: WatchInk.accent, size: 36)
            Big(value: WorkoutWords.whole(n.bpm), unit: "bpm", tint: WorkoutInk.zone(n.bpm, max: recorder.heartMax), symbol: "heart.fill")
            if sport.travels {
                if sport.isRide {
                    Big(value: WorkoutWords.one(n.speed.map { $0 * 3.6 }), unit: "km/h")
                } else {
                    Big(value: WorkoutWords.pace(n.pace), unit: "/km")
                }
                Big(value: WorkoutWords.km(n.metres), unit: "km")
            } else {
                Big(value: WorkoutWords.whole(n.kcal), unit: "kcal")
                Big(value: WorkoutWords.whole(n.bpmMean), unit: "average bpm", size: 28)
            }
            Spacer(minLength: 0)
        }
    }
}

/// Where in the session, and how long is left of this part of it.
private struct StepStrip: View {
    let guide: WorkoutGuide
    let step: WristStep
    let left: Double

    var body: some View {
        VStack(spacing: 3) {
            HStack {
                Text(title).foregroundStyle(WatchInk.cream)
                Spacer(minLength: 4)
                Text(WorkoutWords.clock(left.rounded(.up))).monospacedDigit().foregroundStyle(WatchInk.cream)
            }
            .font(.system(.footnote, design: .rounded, weight: .bold))
            .lineLimit(1)
            GeometryReader { room in
                ZStack(alignment: .leading) {
                    Capsule().fill(WatchInk.cream.opacity(0.18))
                    Capsule().fill(step.tint).frame(width: room.size.width * max(0, min(1, 1 - left / step.seconds)))
                }
            }
            .frame(height: 4)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title), \(WorkoutWords.spell(left)) left")
    }

    private var title: String { guide.rep.map { "\(step.name) \($0.n) of \($0.of)" } ?? step.name }
}

private extension WristStep {
    var tint: Color {
        switch kind {
        case .work: return WatchInk.bad
        case .warm, .cool, .ease: return WatchInk.accent
        case .steady: return WatchInk.good
        }
    }

    var target: String? {
        if let b = bpm { return kind == .work ? "\(Int(b[0]))–\(Int(b[1])) bpm" : "Under \(Int(b[1])) bpm" }
        if let p = pace { return "\(WorkoutWords.pace(p[0]))–\(WorkoutWords.pace(p[1])) /km" }
        return nil
    }
}

/// What is asked for now, whether it's being done, and what comes next.
private struct TargetPage: View {
    @EnvironmentObject private var recorder: WorkoutRecorder

    var body: some View {
        if let guide = recorder.guide {
            VStack(spacing: 4) {
                if let step = guide.step {
                    let left = guide.left(at: recorder.now.elapsed)
                    ZStack {
                        Circle().stroke(step.tint.opacity(0.2), lineWidth: 9)
                        if let left {
                            Circle().trim(from: 0, to: max(0, min(1, left / step.seconds)))
                                .stroke(step.tint, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                                .rotationEffect(.degrees(-90))
                        }
                        VStack(spacing: 0) {
                            Text(guide.rep.map { "\(step.name) \($0.n)/\($0.of)" } ?? step.name)
                                .font(WatchInk.label(12)).foregroundStyle(WatchInk.creamSoft)
                            Text(WorkoutWords.clock(left?.rounded(.up) ?? recorder.now.elapsed))
                                .font(.system(size: 34, weight: .heavy, design: .rounded).monospacedDigit())
                                .foregroundStyle(WatchInk.cream)
                        }
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .padding(14)
                    }
                    if let target = step.target {
                        Text(target).font(.system(.footnote, design: .rounded, weight: .heavy)).foregroundStyle(standing(guide).tint).lineLimit(1)
                    }
                    HStack {
                        Text(guide.next.map { "Next: \($0.name.lowercased()), \(WorkoutWords.clock($0.seconds))" } ?? standing(guide).word)
                            .font(WatchInk.label(12)).foregroundStyle(WatchInk.creamSoft).lineLimit(2).minimumScaleFactor(0.8)
                        Spacer(minLength: 4)
                        if guide.steps.count > 1 {
                            Button { recorder.skipStep() } label: { Image(systemName: "forward.end.fill") }
                                .buttonStyle(.bordered).buttonBorderShape(.circle).controlSize(.small)
                                .accessibilityLabel("Skip to the next part")
                        }
                    }
                } else {
                    Spacer()
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 44)).foregroundStyle(WatchInk.good)
                    Text("All done").font(.system(.title3, design: .rounded, weight: .heavy)).foregroundStyle(WatchInk.cream)
                    Text("Still recording. Swipe right to end it.").font(WatchInk.mono(13)).foregroundStyle(WatchInk.creamSoft).multilineTextAlignment(.center)
                    Spacer()
                }
            }
        }
    }

    private func standing(_ guide: WorkoutGuide) -> (word: String, tint: Color) {
        switch guide.standing(bpm: recorder.now.bpm, pace: recorder.now.pace) {
        case 1: return ("Too hard", WatchInk.bad)
        // Too easy isn't a thing an easy one can be.
        case -1 where guide.step?.kind == .work: return ("Push on", WatchInk.warn)
        case nil: return ("", WatchInk.creamSoft)
        default: return ("On it", WatchInk.good)
        }
    }
}

private struct LiftsPage: View {
    @EnvironmentObject private var recorder: WorkoutRecorder
    @State private var done: Set<Int> = []

    var body: some View {
        ScrollView {
            VStack(spacing: 6) {
                ForEach(Array((recorder.choice?.lifts ?? []).enumerated()), id: \.offset) { i, lift in
                    Button { if done.remove(i) == nil { done.insert(i) } } label: {
                        HStack(alignment: .firstTextBaseline) {
                            Image(systemName: done.contains(i) ? "checkmark.circle.fill" : "circle").foregroundStyle(WatchInk.good)
                            // "3 × 8" stays in one piece.
                            Text(lift.replacingOccurrences(of: " × ", with: "\u{00A0}×\u{00A0}"))
                                .font(.system(.footnote, design: .rounded, weight: .semibold)).foregroundStyle(WatchInk.cream)
                                .multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                        }
                    }
                    .opacity(done.contains(i) ? 0.55 : 1)
                }
            }
        }
    }
}

private struct HeartPage: View {
    @EnvironmentObject private var recorder: WorkoutRecorder

    var body: some View {
        let n = recorder.now
        VStack(alignment: .leading, spacing: 4) {
            Big(value: WorkoutWords.whole(n.bpm), unit: "bpm", tint: WorkoutInk.zone(n.bpm, max: recorder.heartMax), size: 34, symbol: "heart.fill")
            HStack {
                Cell(name: "Average", value: WorkoutWords.whole(n.bpmMean))
                Cell(name: "Highest", value: WorkoutWords.whole(n.bpmMax))
            }
            Spacer(minLength: 0)
            ZoneBars(zones: n.zones, now: n.bpm.flatMap { ZoneClock.zone($0, max: recorder.heartMax) })
        }
    }
}

private struct ZoneBars: View {
    let zones: ZoneClock
    var now: Int?

    var body: some View {
        let most = max(1, zones.seconds.max() ?? 1)
        VStack(spacing: 3) {
            ForEach((0..<5).reversed(), id: \.self) { i in
                HStack(spacing: 5) {
                    Text(ZoneClock.names[i])
                        .foregroundStyle(now == i ? WatchInk.cream : WatchInk.creamFaint)
                        .frame(width: 58, alignment: .leading)
                    GeometryReader { room in
                        Capsule().fill(WorkoutInk.zones[i])
                            .frame(width: max(3, room.size.width * zones.seconds[i] / most))
                    }
                    .frame(height: 7)
                    Text(WorkoutWords.clock(zones.seconds[i])).monospacedDigit().foregroundStyle(WatchInk.creamSoft)
                        .frame(width: 42, alignment: .trailing)
                }
                .font(WatchInk.label(10))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .accessibilityElement(children: .combine)
            }
        }
    }
}

private struct PacePage: View {
    @EnvironmentObject private var recorder: WorkoutRecorder

    var body: some View {
        let n = recorder.now
        let ride = recorder.choice?.sport.isRide ?? false
        VStack(alignment: .leading, spacing: 5) {
            if ride {
                Big(value: WorkoutWords.one(n.speed.map { $0 * 3.6 }), unit: "km/h", size: 40)
                HStack {
                    Cell(name: "Average", value: WorkoutWords.one(n.speedMean.map { $0 * 3.6 }))
                    Cell(name: "Fastest", value: WorkoutWords.one(n.speedMax * 3.6))
                }
                // Only from a meter on the bike, so only with one.
                if n.power != nil || n.cadence != nil {
                    HStack {
                        Cell(name: "Power", value: WorkoutWords.whole(n.power), unit: "W")
                        Cell(name: "Cadence", value: WorkoutWords.whole(n.cadence), unit: "rpm")
                    }
                }
            } else {
                Big(value: WorkoutWords.pace(n.pace), unit: "/km", size: 40)
                HStack {
                    Cell(name: "Average", value: WorkoutWords.pace(n.paceMean))
                    Cell(name: "Distance", value: WorkoutWords.km(n.metres), unit: "km")
                }
            }
            Spacer(minLength: 0)
            if n.splits.isEmpty {
                Text(ride ? "Every 5 km shows here." : "Each kilometre shows here.").font(WatchInk.label(12)).foregroundStyle(WatchInk.creamFaint)
            }
            ForEach(n.splits.suffix(ride ? 2 : 3).reversed()) { split in
                HStack {
                    Text("\(split.n * (ride ? 5 : 1)) km").foregroundStyle(WatchInk.creamFaint)
                    Spacer()
                    Text(WorkoutWords.clock(split.seconds)).foregroundStyle(WatchInk.cream)
                    Text(split.bpm.map { "\(Int($0.rounded()))" } ?? "").foregroundStyle(WatchInk.bad).frame(width: 36, alignment: .trailing)
                }
                .font(.system(.footnote, design: .rounded, weight: .semibold).monospacedDigit())
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// How the running is done. The Watch works these out itself on a wrist, and
/// only for a run outside on the flat enough, so any can be missing.
private struct FormPage: View {
    @EnvironmentObject private var recorder: WorkoutRecorder

    var body: some View {
        let n = recorder.now
        VStack(alignment: .leading, spacing: 8) {
            Big(value: WorkoutWords.whole(n.cadence), unit: "steps a minute", size: 38)
            HStack {
                Cell(name: "Stride", value: n.stride.map { String(format: "%.2f", $0) } ?? "—", unit: "m")
                Cell(name: "Power", value: WorkoutWords.whole(n.power), unit: "W")
            }
            HStack {
                Cell(name: "Foot down", value: WorkoutWords.whole(n.contact), unit: "ms")
                Cell(name: "Bounce", value: WorkoutWords.one(n.bounce), unit: "cm")
            }
            Spacer(minLength: 0)
        }
    }
}

private struct ClimbPage: View {
    @EnvironmentObject private var recorder: WorkoutRecorder

    var body: some View {
        let n = recorder.now
        VStack(alignment: .leading, spacing: 8) {
            Big(value: WorkoutWords.whole(n.climb), unit: "m climbed", size: 38, symbol: "arrow.up.right")
            HStack {
                Cell(name: "Height", value: WorkoutWords.whole(n.altitude), unit: "m")
                Cell(name: "Energy", value: WorkoutWords.whole(n.kcal), unit: "kcal")
            }
            Spacer(minLength: 0)
            Label(signal.text, systemImage: n.fix == nil ? "location.slash.fill" : "location.fill")
                .font(WatchInk.label(12))
                .foregroundStyle(signal.tint)
        }
    }

    private var signal: (text: String, tint: Color) {
        guard let fix = recorder.now.fix else { return ("No GPS yet", WatchInk.warn) }
        return fix <= 20 ? ("GPS good", WatchInk.good) : ("GPS weak, within \(Int(fix)) m", WatchInk.warn)
    }
}

// MARK: - Afterwards

private struct WorkoutSummary: View {
    @EnvironmentObject private var recorder: WorkoutRecorder
    @State private var effort = 0

    private static let words = ["Not said", "1 · Very easy", "2 · Easy", "3 · Easy", "4 · Moderate", "5 · Moderate", "6 · Moderate", "7 · Hard", "8 · Hard", "9 · Very hard", "10 · All out"]

    var body: some View {
        let n = recorder.now
        let sport = recorder.choice?.sport ?? .other
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text(recorder.choice?.title ?? "").font(.system(.title3, design: .rounded, weight: .heavy)).foregroundStyle(WatchInk.cream)
                HStack {
                    Cell(name: "Time", value: WorkoutWords.clock(n.elapsed), tint: WatchInk.accent)
                    if sport.travels { Cell(name: "Distance", value: WorkoutWords.km(n.metres), unit: "km") }
                }
                HStack {
                    Cell(name: "Heart", value: WorkoutWords.whole(n.bpmMean), unit: "average")
                    if sport.isRide {
                        Cell(name: "Speed", value: WorkoutWords.one(n.speedMean.map { $0 * 3.6 }), unit: "km/h")
                    } else if sport.travels {
                        Cell(name: "Pace", value: WorkoutWords.pace(n.paceMean), unit: "/km")
                    }
                }
                HStack {
                    Cell(name: "Energy", value: WorkoutWords.whole(n.kcal), unit: "kcal")
                    if sport.travels, recorder.choice?.indoors == false { Cell(name: "Climb", value: WorkoutWords.whole(n.climb), unit: "m") }
                }
                ZoneBars(zones: n.zones)
                if recorder.takesEffort {
                    Picker("How hard was it?", selection: $effort) {
                        ForEach(0..<Self.words.count, id: \.self) { Text(Self.words[$0]).tag($0) }
                    }
                    .pickerStyle(.navigationLink)
                }
                Button {
                    if effort > 0 { recorder.rate(effort) }
                    recorder.close()
                } label: { Text("Done").frame(maxWidth: .infinity) }
                    .buttonStyle(.borderedProminent)
                    .tint(WatchInk.accent)
                    .foregroundStyle(WatchInk.ground)
                Text("Saved to Apple Health. Your iPhone sends it on.").font(WatchInk.mono(12)).foregroundStyle(WatchInk.creamFaint)
            }
            .padding(.horizontal, 4)
        }
    }
}

import SwiftUI
import WatchKit

/// The screen from the count to the summary. Across: the buttons, the line, the
/// music. The crown, or a finger up and down, changes what the line is drawn from.
struct WorkoutScreen: View {
    enum Side: Hashable { case controls, lifts, line, music }

    @EnvironmentObject private var recorder: WorkoutRecorder
    @State private var side: Side = WorkoutDemo.side

    var body: some View {
        switch recorder.stage {
        case .idle: EmptyView()
        case .asking:
            ProgressView().tint(WatchInk.accent)
        case .counting(let n):
            CountPoster(n: n, title: recorder.choice?.title ?? "")
        case .running, .paused:
            TabView(selection: $side) {
                WorkoutControls { withAnimation { side = home } }.tag(Side.controls)
                if hasLifts { LiftsLine().tag(Side.lifts) }
                LivePage().tag(Side.line)
                // Whatever is playing, on the Watch or the iPhone. It fills the
                // screen alone: nothing may be drawn beside it.
                NowPlayingView().tag(Side.music)
            }
            .tabViewStyle(.page)
            .onAppear { if hasLifts, side == .line, WorkoutDemo.name == nil { side = .lifts } }
        case .saving:
            VStack(spacing: 8) {
                ProgressView().tint(WatchInk.accent)
                Text("Saving to Apple Health").font(WatchInk.mono(13)).foregroundStyle(WatchInk.creamFaint)
            }
        case .saved: WorkoutSummary()
        case .failed(let why):
            let poster = WatchPoster.ink
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    WatchWord(text: "Not recorded", size: 64)
                    Text(why).font(.system(.footnote, design: .rounded, weight: .semibold))
                    Button("Close") { recorder.close() }.buttonStyle(WatchBlock(ink: poster.words, ground: poster.ground))
                }
                .foregroundStyle(poster.words)
                .padding(.horizontal, 6)
            }
            .background(poster.ground.ignoresSafeArea())
        }
    }

    private var hasLifts: Bool { !(recorder.choice?.lifts.isEmpty ?? true) }
    private var home: Side { hasLifts ? .lifts : .line }
}

private struct CountPoster: View {
    let n: Int
    let title: String

    var body: some View {
        let poster = WatchPoster.orange
        GeometryReader { geo in
            let size = geo.size.width * 1.02
            VStack(spacing: 0) {
                Text("\(n)").font(.system(size: size, weight: .black, design: .rounded)).fixedSize()
                    .contentTransition(.numericText(countsDown: true))
                    .frame(width: geo.size.width, height: size * 0.78)
                Text(title).font(.system(.headline, design: .rounded, weight: .heavy)).lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .foregroundStyle(poster.words)
        .background(poster.ground.ignoresSafeArea())
        .animation(.snappy, value: n)
    }
}

// MARK: - The line, going by

enum WorkoutInk {
    /// Very easy to flat out.
    static var zones: [Color] { [WatchInk.creamFaint, WatchInk.accent, WatchInk.good, WatchInk.warn, WatchInk.bad] }
    static func zone(_ zone: Int?) -> Color { zone.map { zones[$0] } ?? WatchInk.creamFaint }
}

private struct LivePage: View {
    @EnvironmentObject private var recorder: WorkoutRecorder
    @State private var crown: Double = 0
    @State private var chosen: WorkoutLens? = WorkoutDemo.lens
    /// Stood back from, so all of it can be seen.
    @State private var whole = WorkoutDemo.name?.hasPrefix("whole") == true
    /// Being led home, and looking at the figures for a moment.
    @State private var aside = false
    @FocusState private var turning: Bool

    private var leading: Bool { recorder.home != nil && !aside }

    private var lenses: [WorkoutLens] {
        guard let choice = recorder.choice else { return [.heart] }
        return WorkoutLens.all(for: choice.sport, indoors: choice.indoors, hasPower: recorder.now.power != nil, hasSegments: !recorder.chase.isEmpty)
    }

    /// Opens on whatever this is held to.
    private var lens: WorkoutLens {
        if let chosen, lenses.contains(chosen) { return chosen }
        return WorkoutLens.pace.holds(recorder.guide?.step) ? .pace : .heart
    }

    var body: some View {
        ZStack {
            if leading, let home = recorder.home {
                HomePage(home: home, facing: recorder.facing)
            } else if whole {
                WholeLine()
            } else {
                StretchView(lens: lens, place: lenses.firstIndex(of: lens) ?? 0, of: lenses.count)
                    .focusable()
                    .focused($turning)
                    .digitalCrownRotation($crown, from: 0, through: Double(max(1, lenses.count - 1)), by: 1, sensitivity: .low,
                                          isContinuous: false, isHapticFeedbackEnabled: true)
                    .simultaneousGesture(DragGesture(minimumDistance: 20).onEnded { drag in
                        let up = -drag.translation.height
                        guard abs(up) > 24, abs(up) > abs(drag.translation.width) * 1.5 else { return }
                        turn(by: up > 0 ? 1 : -1)
                    })
            }
            if let cue = recorder.cue, cue.kind != .soon {
                CuePoster(cue: cue).transition(.opacity)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            if let cue = recorder.cue, cue.kind != .soon { recorder.seen() } else { withAnimation(.snappy) { if recorder.home != nil { aside.toggle() } else { whole.toggle() } } }
        }
        .animation(.easeOut(duration: 0.2), value: recorder.cue)
        .onAppear {
            crown = Double(lenses.firstIndex(of: lens) ?? 0)
            turning = true
        }
        .onChange(of: whole) { _, whole in if !whole { turning = true } }
        .onChange(of: leading) { _, leading in if !leading { turning = true } }
        .onChange(of: recorder.home == nil) { _, _ in aside = false }
        .onChange(of: crown) { _, turned in
            let next = lenses[max(0, min(lenses.count - 1, Int(turned.rounded())))]
            if next != lens { withAnimation(.snappy(duration: 0.35)) { chosen = next } }
        }
    }

    private func turn(by: Int) {
        let at = max(0, min(lenses.count - 1, (lenses.firstIndex(of: lens) ?? 0) + by))
        crown = Double(at)
    }
}

/// From the last stop to the next, and the dot going down it.
private struct StretchView: View {
    let lens: WorkoutLens
    let place: Int
    let of: Int
    @EnvironmentObject private var recorder: WorkoutRecorder
    @Environment(\.isLuminanceReduced) private var dimmed

    private var n: WorkoutFigures { recorder.now }
    private static let swing: CGFloat = 0.26

    private var paused: Bool { recorder.stage == .paused }
    private var step: WristStep? { recorder.guide?.step }
    private var sport: WristSport { recorder.choice?.sport ?? .other }

    var body: some View {
        let stretch = WorkoutStory.stretch(guide: recorder.guide, sport: sport, title: recorder.choice?.title ?? "", at: n.elapsed,
                                           metres: n.metres, speed: n.speedMean.flatMap { mean in n.speed.map { $0 > 0.4 ? mean : 0 } }, splits: n.splits)
        let said = reading
        GeometryReader { geo in
            // All of the screen, from beside the time of day to the page dots.
            // The time's own middle goes with the height above the safe area.
            let inset = geo.safeAreaInsets, wide = geo.size.width, tall = geo.size.height + inset.top + inset.bottom
            let top = max(14, inset.top * 0.75 - 14), foot = tall - max(18, inset.bottom * 0.85)
            let rail = wide * 0.25
            // Never on top of either stop.
            let down = top + (foot - top) * (0.13 + 0.72 * (stretch.done ?? 0.5))
            let bends = recorder.story.bends(lens, step: step, from: stretch.from, now: n.sample)
            let across = rail / 2 + CGFloat(bends.last ?? 0) * rail * Self.swing
            ZStack(alignment: .topLeading) {
                if !dimmed, !paused {
                    // The state of things, before anything is read.
                    RadialGradient(colors: [said.state.opacity(0.42), .clear], center: UnitPoint(x: across / wide, y: down / tall), startRadius: 4, endRadius: wide * 0.78)
                        .padding(.horizontal, -12)
                }
                line(wide: rail, top: top, foot: foot, down: down, across: across, bends: bends, stretch: stretch, tint: paused ? WatchInk.warn : said.state)
                Group {
                    if lens == .zones {
                        ZoneWords(n: n, max: recorder.heartMax, paused: paused, wide: wide)
                    } else if lens == .chase {
                        ChaseWords(standing: recorder.standing, sport: sport, tint: said.state, wide: wide, tall: tall)
                    } else { words(stretch, said, wide: wide, tall: tall) }
                }
                    .padding(.leading, rail + 3)
                    .padding(.trailing, 9)
                    .padding(.top, top - 11)
                    .padding(.bottom, tall - foot - 12)
                    .frame(width: wide)
                lensDots.frame(width: wide, height: tall, alignment: .trailing)
            }
            .frame(width: wide, height: tall)
            .offset(y: -inset.top)
        }
    }

    // MARK: The line

    private func line(wide: CGFloat, top: CGFloat, foot: CGFloat, down: CGFloat, across: CGFloat, bends: [Double], stretch: WorkoutStretch, tint: Color) -> some View {
        let swing = wide * Self.swing, middle = wide / 2
        let zones = recorder.story.zones(from: stretch.from, now: n.sample, max: recorder.heartMax)
        return ZStack(alignment: .topLeading) {
            if lens.holds(step) {
                // What's asked for, as a lane to keep in.
                Capsule().fill(WatchInk.cream.opacity(0.14))
                    .frame(width: swing * 2 * WorkoutStory.edge + 9, height: foot - top)
                    .position(x: middle, y: (top + foot) / 2)
            }
            Path { p in
                p.move(to: CGPoint(x: middle, y: foot - 12))
                p.addLine(to: CGPoint(x: middle, y: min(foot - 12, down + 19)))
            }
            .stroke(WatchInk.cream.opacity(0.6), style: StrokeStyle(lineWidth: 3.5, lineCap: .round, dash: [0.1, 8]))
            TraceShape(bends: TraceVector(bends), swing: swing)
                .stroke(LinearGradient(stops: zones.enumerated().map { .init(color: WorkoutInk.zone($0.element), location: Double($0.offset) / Double(max(1, zones.count - 1))) },
                                       startPoint: .top, endPoint: .bottom),
                        style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
                .frame(width: wide, height: max(1, down - top))
                .offset(y: top)
            WatchMarkView(mark: .dot(WorkoutInk.zone(zones.first ?? nil))).position(x: middle, y: top)
            WatchMarkView(mark: .ring(WatchInk.cream)).position(x: middle, y: foot)
            // Whoever is running.
            Image(systemName: paused ? "pause.fill" : sport.symbol)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(WatchInk.ground)
                .frame(width: 28, height: 28)
                .background(Circle().fill(tint))
                .overlay(Circle().stroke(WatchInk.ground, lineWidth: 2.5))
                .position(x: across, y: down)
        }
        .frame(width: wide, height: foot + 12, alignment: .topLeading)
        .animation(.linear(duration: 0.9), value: down)
        .accessibilityHidden(true)
    }

    // MARK: The words

    private func words(_ stretch: WorkoutStretch, _ said: Reading, wide: CGFloat, tall: CGFloat) -> some View {
        let size = min(wide * 0.5, tall * 0.42) * 0.88
        return VStack(alignment: .leading, spacing: 0) {
            // The time of day is in the other half of this.
            Text(stretch.title)
                .font(.system(size: 15, weight: .heavy, design: .rounded)).foregroundStyle(WatchInk.cream)
                .lineLimit(1).minimumScaleFactor(0.7)
                .frame(width: wide * 0.45, height: 22, alignment: .leading)
            Spacer(minLength: 0)
            Text(said.value)
                .font(.system(size: size, weight: .heavy, design: .rounded))
                .foregroundStyle(said.wrong ? said.state : WatchInk.cream)
                .contentTransition(.numericText())
                .lineLimit(1)
                .minimumScaleFactor(0.4)
                .frame(height: size * 0.8)
                .opacity(paused ? 0.5 : 1)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(said.unit).foregroundColor(WatchInk.creamFaint) + Text(said.verdict.isEmpty ? "" : "  \(said.verdict)").foregroundColor(said.state)
                Spacer(minLength: 2)
                Text(paused ? "Paused" : WorkoutWords.clock(n.elapsed)).monospacedDigit()
                    .foregroundStyle(paused ? WatchInk.warn : WatchInk.creamSoft)
                    .layoutPriority(1)
            }
            .font(.system(size: 14, weight: .bold, design: .rounded))
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            Spacer(minLength: 0)
            chart(said.state)
            Spacer(minLength: 0)
            more(Array(said.more.prefix(1)), size: wide * 0.102)
            Spacer(minLength: 0)
            HStack(alignment: .firstTextBaseline) {
                Text(stretch.next).font(.system(size: 16, weight: .heavy, design: .rounded)).foregroundStyle(WatchInk.creamSoft)
                Spacer(minLength: 4)
                if let left = stretch.left {
                    Text(WorkoutWords.clock(left.rounded(.up))).font(.system(size: 20, weight: .heavy, design: .rounded).monospacedDigit()).foregroundStyle(WatchInk.cream)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(height: 24)
        }
        .opacity(dimmed ? 0.85 : 1)
    }

    private func more(_ figures: [(value: String, unit: String)], size: CGFloat, squeezed: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: squeezed ? 5 : 9) {
            ForEach(Array(figures.enumerated()), id: \.offset) { _, one in
                (Text(one.value).font(.system(size: size, weight: .heavy, design: .rounded).monospacedDigit()).foregroundColor(WatchInk.cream)
                    + Text(" \(one.unit)").font(.system(size: 11, weight: .semibold, design: .rounded)).foregroundColor(WatchInk.creamFaint))
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.5)
        .fixedSize(horizontal: !squeezed, vertical: true)
    }

    /// The rest of this figure, drawn.
    @ViewBuilder
    private func chart(_ tint: Color) -> some View {
        switch lens {
        case .heart: HeartScale(bpm: n.bpm, max: recorder.heartMax, asked: step?.bpm)
        case .pace where n.splits.count > 1: SplitBars(splits: n.splits, max: recorder.heartMax)
        case .pace, .form, .power, .climb: RecentArea(values: recorder.story.recent(lens, now: n.sample), tint: tint)
        case .zones, .chase: EmptyView()
        }
    }

    /// Which of them it's on, beside the crown that turns them.
    private var lensDots: some View {
        VStack(spacing: 3) {
            ForEach(0..<of, id: \.self) { i in
                Capsule().fill(WatchInk.cream.opacity(i == place ? 0.95 : 0.3)).frame(width: 3, height: i == place ? 11 : 4)
            }
        }
        .accessibilityHidden(true)
    }

    private struct Reading {
        let value: String
        let unit: String
        var verdict = ""
        /// Of the whole thing and not of this figure: whether it's what was
        /// asked for, and with nothing asked for, how hard it is.
        let state: Color
        var wrong = false
        var more: [(value: String, unit: String)] = []
    }

    /// Against what this is held to, whichever figure is being looked at.
    private var state: (tint: Color, verdict: String, wrong: Bool, by: WorkoutLens?) {
        let hard = step?.kind == .work
        if let band = step?.bpm, let bpm = n.bpm {
            if bpm > band[1] { return (WatchInk.bad, "\(Int((bpm - band[1]).rounded(.up))) over", true, .heart) }
            if hard, bpm < band[0] { return (WatchInk.warn, "\(Int((band[0] - bpm).rounded(.up))) under", false, .heart) }
            return (WatchInk.good, hard ? "on it" : "under \(Int(band[1]))", false, .heart)
        }
        if step?.bpm == nil, let band = step?.pace, let now = n.pace {
            if now < band[0] { return (WatchInk.bad, "too quick", true, .pace) }
            if now > band[1] { return (WatchInk.warn, "\(Int((now - band[1]).rounded(.up))) s slow", false, .pace) }
            return (WatchInk.good, "on it", false, .pace)
        }
        let zone = n.bpm.flatMap { ZoneClock.zone($0, max: recorder.heartMax) }
        return (zone.map { WorkoutInk.zone($0) } ?? WatchInk.accent, zone.map { ZoneClock.names[$0].lowercased() } ?? "", false, nil)
    }

    private var reading: Reading {
        let state = self.state
        let pace = sport.isRide ? (value: WorkoutWords.one(n.speed.map { $0 * 3.6 }), unit: "km/h") : (value: WorkoutWords.pace(n.pace), unit: "/km")
        let mean = sport.isRide ? (value: WorkoutWords.one(n.speedMean.map { $0 * 3.6 }), unit: "avg") : (value: WorkoutWords.pace(n.paceMean), unit: "avg")
        let far = (value: WorkoutWords.km(n.metres), unit: "km"), beats = (value: WorkoutWords.whole(n.bpm), unit: "bpm")
        func say(_ value: String, _ unit: String, _ more: [(value: String, unit: String)], own: String = "") -> Reading {
            let here = state.by == lens || (state.by == nil && lens == .heart)
            // Too hard is worth saying on any of them.
            let verdict = here ? state.verdict : state.wrong ? (state.by == .heart ? "bpm \(state.verdict)" : state.verdict) : own
            return Reading(value: value, unit: unit, verdict: verdict, state: state.tint, wrong: here && state.wrong, more: more)
        }
        switch lens {
        case .chase:
            let tint = recorder.standing.map(ChaseWords.tint) ?? state.tint
            return Reading(value: "", unit: "", state: tint)
        case .heart, .zones:
            return say(beats.value, beats.unit, sport.travels ? [pace, far] : [(WorkoutWords.whole(n.kcal), "kcal"), (WorkoutWords.whole(n.bpmMean), "avg")])
        case .pace: return say(pace.value, pace.unit, state.by == .pace ? [beats, far] : [far, mean])
        case .form:
            return say(WorkoutWords.whole(n.cadence), "steps/min", [(WorkoutWords.whole(n.contact), "ms"), (WorkoutWords.one(n.bounce), "cm"), (n.stride.map { String(format: "%.2f", $0) } ?? "—", "m")])
        case .power:
            return say(WorkoutWords.whole(n.power), "watts", sport.isRide && n.cadence != nil ? [(WorkoutWords.whole(n.cadence), "rpm"), beats] : [beats, pace])
        case .climb:
            return say(WorkoutWords.whole(n.climb), "m up", [(WorkoutWords.whole(n.altitude), "m high"), (WorkoutWords.whole(n.kcal), "kcal")],
                       own: n.fix == nil ? "no GPS" : (n.fix ?? 0) > 20 ? "weak GPS" : "")
        }
    }

}

/// How long in the zone it's in, and that against the others.
private struct ZoneWords: View {
    let n: WorkoutFigures
    let max: Double
    let paused: Bool
    let wide: CGFloat

    var body: some View {
        let now = n.bpm.flatMap { ZoneClock.zone($0, max: max) }
        VStack(alignment: .leading, spacing: 0) {
            Text(now.map { ZoneClock.names[$0] } ?? "Heart zones").font(.system(size: 15, weight: .heavy, design: .rounded)).foregroundStyle(now.map { WorkoutInk.zones[$0] } ?? WatchInk.cream)
                .lineLimit(1).minimumScaleFactor(0.7)
                .frame(width: wide * 0.45, height: 22, alignment: .leading)
            Text(WorkoutWords.clock(now.map { n.zones.seconds[$0] } ?? n.zones.total))
                .font(.system(size: wide * 0.25, weight: .heavy, design: .rounded).monospacedDigit()).foregroundStyle(WatchInk.cream)
                .lineLimit(1).minimumScaleFactor(0.5)
                .frame(height: wide * 0.24)
                .opacity(paused ? 0.5 : 1)
            ZoneBars(seconds: n.zones.seconds, now: now).padding(.vertical, 8)
            HStack(spacing: 4) {
                Image(systemName: "heart.fill").font(.system(size: 13, weight: .bold)).foregroundStyle(now.map { WorkoutInk.zones[$0] } ?? WatchInk.creamFaint)
                Text(WorkoutWords.whole(n.bpm)).font(.system(size: 20, weight: .heavy, design: .rounded).monospacedDigit()).foregroundStyle(WatchInk.cream)
                if paused {
                    Spacer(minLength: 4)
                    Text("Paused").font(.system(size: 14, weight: .heavy, design: .rounded)).foregroundStyle(WatchInk.warn)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(height: 24)
        }
    }
}

/// Against the best go at the segment it's on, or the next one: a race, and a
/// dial for how hard the rest of it would be.
private struct ChaseWords: View {
    let standing: SegmentChase.Standing?
    let sport: WristSport
    let tint: Color
    let wide: CGFloat
    let tall: CGFloat

    static func tint(_ s: SegmentChase.Standing) -> Color {
        switch s.hope {
        case .on: return WatchInk.good
        case .near: return WatchInk.accent
        case .hard: return WatchInk.warn
        case .unlikely: return WatchInk.bad
        case .gone: return WatchInk.creamFaint
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(standing?.ahead == nil ? "Segment" : "Next segment").font(.system(size: 15, weight: .heavy, design: .rounded)).foregroundStyle(WatchInk.cream)
                .lineLimit(1).minimumScaleFactor(0.7)
                .frame(width: wide * 0.45, height: 22, alignment: .leading)
            Spacer(minLength: 0)
            if let s = standing { chase(s) } else {
                Text("None just here").font(.system(size: 20, weight: .heavy, design: .rounded)).foregroundStyle(WatchInk.creamSoft)
                Spacer(minLength: 0)
            }
        }
    }

    @ViewBuilder
    private func chase(_ s: SegmentChase.Standing) -> some View {
        let size = min(wide * 0.5, tall * 0.42) * 0.8
        Text(s.ahead.map { "\(Int(($0 / 10).rounded()) * 10) m" } ?? s.gapWords ?? "—")
            .font(.system(size: size, weight: .heavy, design: .rounded))
            .foregroundStyle(s.ahead == nil && s.hope != .gone ? tint : WatchInk.cream)
            .contentTransition(.numericText())
            .lineLimit(1).minimumScaleFactor(0.4)
            .frame(height: size * 0.8)
        Spacer(minLength: 2)
        if let race = s.race {
            RaceLanes(you: race.you, best: race.best, symbol: sport.symbol, tint: tint).frame(height: tall * 0.16)
        } else if let ahead = s.ahead {
            ApproachBar(ahead: ahead, tint: tint).frame(height: tall * 0.075)
        }
        Spacer(minLength: 2)
        Text(s.word.prefix(1).uppercased() + s.word.dropFirst())
            .font(.system(size: min(17, wide * 0.13), weight: .heavy, design: .rounded)).foregroundStyle(tint)
            .lineLimit(1).minimumScaleFactor(0.7)
        HopeDial(at: s.dial).frame(height: 18)
        Spacer(minLength: 2)
        HStack(alignment: .firstTextBaseline) {
            Text(s.ask ?? "").font(.system(size: min(16, wide * 0.115), weight: .heavy, design: .rounded)).foregroundStyle(WatchInk.creamSoft)
            Spacer(minLength: 4)
            if let pace = s.pace, s.hope != .gone {
                Text(sport.isRide ? "\(WorkoutWords.one(3600 / pace)) km/h" : WorkoutWords.pace(pace)).font(.system(size: min(18, wide * 0.13), weight: .heavy, design: .rounded).monospacedDigit()).foregroundStyle(WatchInk.cream)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(height: 24)
    }
}

/// The way back: the path that was walked, turned so that up is where the wrist
/// points, and an arrow along it. No map under it, so it needs no signal.
private struct HomePage: View {
    let home: WayHome
    let facing: Double?

    var body: some View {
        let now = home.reading, up = facing ?? 0, tint = now.astray ? WatchInk.warn : WatchInk.accent
        GeometryReader { geo in
            let inset = geo.safeAreaInsets, wide = geo.size.width, tall = geo.size.height + inset.top + inset.bottom
            let me = CGPoint(x: wide * 0.56, y: tall * 0.6)
            ZStack(alignment: .topLeading) {
                Canvas { context, _ in
                    // A hundred and fifty metres is from the middle to the top.
                    let scale = tall * 0.42 / 150, turn = -up * .pi / 180
                    func at(_ p: Flat) -> CGPoint {
                        let d = p - home.here
                        return CGPoint(x: me.x + (d.x * cos(turn) + d.y * sin(turn)) * scale, y: me.y - (d.y * cos(turn) - d.x * sin(turn)) * scale)
                    }
                    func line(_ points: [Flat]) -> Path { Path { $0.addLines(points.map(at)) } }
                    context.stroke(line(home.behind), with: .color(WatchInk.cream.opacity(0.45)), style: StrokeStyle(lineWidth: 3.5, lineCap: .round, dash: [0.1, 8]))
                    context.stroke(line(home.ahead), with: .color(tint), style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round))
                    let end = at(home.path[home.path.count - 1]), spot = CGRect(x: end.x - 12, y: end.y - 12, width: 24, height: 24)
                    context.fill(Path(ellipseIn: spot), with: .color(WatchInk.good))
                    context.draw(Text(Image(systemName: "house.fill")).font(.system(size: 12, weight: .bold)).foregroundColor(WatchInk.ground), at: end)
                }
                // Faint where the words are, so that they can be read.
                .mask(LinearGradient(stops: [.init(color: .white.opacity(0.25), location: 0.3), .init(color: .white, location: 0.42), .init(color: .white, location: 0.8), .init(color: .white.opacity(0.25), location: 0.88)], startPoint: .top, endPoint: .bottom))
                .accessibilityHidden(true)
                Image(systemName: "location.north.fill")
                    .font(.system(size: 24, weight: .heavy))
                    .foregroundStyle(WatchInk.ground)
                    .frame(width: 46, height: 46)
                    .background(Circle().fill(tint))
                    .overlay(Circle().stroke(WatchInk.ground, lineWidth: 3))
                    .rotationEffect(.degrees(Flat.turn(from: up, to: now.bearing)))
                    .position(me)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) {
                    Text("Way back").font(.system(size: 15, weight: .heavy, design: .rounded)).foregroundStyle(WatchInk.creamSoft).frame(height: 22)
                    Text(WayHome.words(now.left)).font(.system(size: 34, weight: .heavy, design: .rounded).monospacedDigit()).foregroundStyle(WatchInk.cream)
                        .shadow(color: .black, radius: 4)
                    Spacer(minLength: 0)
                    Text(now.astray ? "\(WayHome.words(now.off)) off it" : now.turn.map { "\($0.word) in \(WayHome.words($0.metres))" } ?? "Follow the arrow")
                        .font(.system(size: 19, weight: .heavy, design: .rounded)).foregroundStyle(now.astray ? WatchInk.warn : WatchInk.cream)
                        .shadow(color: .black, radius: 4)
                    if facing == nil { Text("North is up").font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundStyle(WatchInk.creamFaint) }
                }
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.leading, 8)
                .padding(.trailing, 6)
                .padding(.top, Swift.max(3, inset.top * 0.75 - 25))
                .padding(.bottom, Swift.max(6, inset.bottom * 0.5))
            }
            .frame(width: wide, height: tall)
            .offset(y: -inset.top)
        }
        .accessibilityElement(children: .combine)
    }
}

/// How far to each side the line is, so that one shape can turn into another.
private struct TraceVector: VectorArithmetic {
    var values: [Double]
    init(_ values: [Double]) { self.values = values }

    static var zero: TraceVector { TraceVector([]) }
    var magnitudeSquared: Double { values.reduce(0) { $0 + $1 * $1 } }
    mutating func scale(by rhs: Double) { values = values.map { $0 * rhs } }
    static func + (a: TraceVector, b: TraceVector) -> TraceVector { both(a, b, +) }
    static func - (a: TraceVector, b: TraceVector) -> TraceVector { both(a, b, -) }
    private static func both(_ a: TraceVector, _ b: TraceVector, _ how: (Double, Double) -> Double) -> TraceVector {
        TraceVector((0..<max(a.values.count, b.values.count)).map { how($0 < a.values.count ? a.values[$0] : 0, $0 < b.values.count ? b.values[$0] : 0) })
    }
}

private struct TraceShape: Shape {
    var bends: TraceVector
    let swing: CGFloat
    var animatableData: TraceVector {
        get { bends }
        set { bends = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let all = bends.values
        guard all.count > 1 else { return Path() }
        let points = all.enumerated().map { i, bend -> CGPoint in
            // Out of the stop, and only then to where it goes.
            let out = min(1, CGFloat(i) / 10), eased = out * out * (3 - 2 * out)
            return CGPoint(x: rect.midX + CGFloat(bend) * swing * eased, y: rect.minY + rect.height * CGFloat(i) / CGFloat(all.count - 1))
        }
        var path = Path()
        path.move(to: points[0])
        for (a, b) in zip(points.dropFirst(), points.dropFirst(2)) {
            path.addQuadCurve(to: CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2), control: a)
        }
        path.addLine(to: points[points.count - 1])
        return path
    }
}

/// What the coach has just said, for whoever raised their wrist at the tap.
private struct CuePoster: View {
    let cue: WorkoutGuide.Cue

    /// Three things are two lines, with what to hold on one of its own.
    private static func whole(_ line: String) -> String {
        let parts = line.components(separatedBy: " · ")
        return parts.count < 3 ? line : parts.dropLast().joined(separator: " · ") + "\n" + (parts.last ?? "")
    }

    private var poster: WatchPoster {
        switch cue.kind {
        case .step: return cue.word == "Hard" ? .orange : .petrol
        case .start, .faster: return .orange
        case .slower, .high: return .pale
        case .good, .done, .best: return .olive
        case .split, .time, .soon, .way: return .sky
        case .chase: return .petrol
        case .astray: return .orange
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Spacer(minLength: 0)
            WatchWord(text: cue.word)
            Text(Self.whole(cue.line)).font(.system(.headline, design: .rounded, weight: .bold)).lineLimit(2).minimumScaleFactor(0.7)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .padding(.horizontal, 8)
        .foregroundStyle(poster.words)
        .background(poster.ground.ignoresSafeArea())
    }
}

// MARK: - All of it

/// Every stop so far, and every one to come, with the time of day it ends.
private struct WholeLine: View {
    @EnvironmentObject private var recorder: WorkoutRecorder

    var body: some View {
        let n = recorder.now
        let stops = recorder.story.stops(guide: recorder.guide, sport: recorder.choice?.sport ?? .other, at: n.elapsed, metres: n.metres,
                                         splits: n.splits, heartMax: recorder.heartMax, clock: Date())
        ScrollViewReader { page in
            ScrollView {
                VStack(spacing: 0) {
                    WorkoutStops(stops: stops, symbol: recorder.choice?.sport.symbol ?? "figure.run")
                }
                .padding(.trailing, 6)
                .padding(.vertical, 4)
            }
            .onAppear { page.scrollTo(stops.first { $0.state == .now }?.id, anchor: .center) }
            .overlay(alignment: .top) { UnderTheTime() }
        }
    }
}

/// What's scrolled up goes dark before it reaches the time of day.
private struct UnderTheTime: View {
    var body: some View {
        LinearGradient(stops: [.init(color: .black, location: 0.72), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom)
            .frame(height: 14)
            .background(alignment: .bottom) { Color.black.frame(height: 80).offset(y: -4) }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

struct WorkoutStops: View {
    let stops: [WorkoutStop]
    let symbol: String
    /// The line comes in from something above.
    var joined = false
    /// And goes on to something below.
    var goesOn = false

    var body: some View {
        ForEach(Array(stops.enumerated()), id: \.element.id) { i, stop in
            WatchLineRow(mark: mark(stop),
                         above: i == 0 ? (joined ? .solid : .none) : stop.state == .later ? .dotted : .solid,
                         below: i == stops.count - 1 ? (goesOn ? .solid : .none) : stops[i + 1].state == .later ? .dotted : .solid,
                         tintAbove: stop.state == .later ? WatchInk.creamSoft : tint(stop),
                         tintBelow: i + 1 < stops.count && stops[i + 1].state == .later ? WatchInk.creamSoft : tint(i + 1 < stops.count ? stops[i + 1] : stop),
                         tall: stop.state == .now ? 50 : 40) {
                WatchStopWords(title: stop.title, detail: stop.detail, figure: stop.figure,
                               ink: stop.state == .later ? WatchInk.creamSoft : WatchInk.cream, strong: stop.state == .now)
            }
            .id(stop.id)
        }
    }

    private func tint(_ stop: WorkoutStop) -> Color { stop.state == .now ? WatchInk.accent : WorkoutInk.zone(stop.zone) }

    private func mark(_ stop: WorkoutStop) -> WatchMark {
        switch stop.state {
        case .done: return .dot(WorkoutInk.zone(stop.zone))
        case .now: return .symbol(symbol, WatchInk.accent)
        case .later: return .ring(stop.hard ? WatchInk.bad : WatchInk.creamSoft)
        }
    }
}

/// The weights, a stop each. Done, it's tapped, and the line goes on to the next.
private struct LiftsLine: View {
    @EnvironmentObject private var recorder: WorkoutRecorder

    var body: some View {
        let lifts = recorder.choice?.lifts ?? [], done = recorder.liftsDone
        let now = lifts.indices.first { !done.contains($0) }
        ScrollView {
            VStack(spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    (Text(WorkoutWords.whole(recorder.now.bpm)).font(.system(.title2, design: .rounded, weight: .heavy).monospacedDigit()).foregroundColor(WatchInk.cream)
                        + Text(" bpm").font(.system(.caption2, design: .rounded, weight: .semibold)).foregroundColor(WatchInk.creamFaint))
                    Spacer()
                    Text(WorkoutWords.clock(recorder.now.elapsed)).font(.system(.body, design: .rounded, weight: .heavy).monospacedDigit()).foregroundStyle(WatchInk.creamSoft)
                }
                .padding(.leading, 6)
                ForEach(Array(lifts.enumerated()), id: \.offset) { i, lift in
                    let parts = lift.split(separator: ",", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
                    let isDone = done.contains(i)
                    Button { withAnimation(.snappy) { recorder.toggleLift(i) } } label: {
                        WatchLineRow(mark: isDone ? .symbol("checkmark", WatchInk.good) : i == now ? .symbol("dumbbell.fill", WatchInk.accent) : .ring(WatchInk.creamSoft),
                                     above: i == 0 ? .none : isDone || i == now ? .solid : .dotted,
                                     below: i == lifts.count - 1 ? .none : done.contains(i + 1) || i + 1 == now ? .solid : .dotted,
                                     tintAbove: isDone || i == now ? WatchInk.good : WatchInk.creamSoft,
                                     tintBelow: done.contains(i + 1) || i + 1 == now ? WatchInk.good : WatchInk.creamSoft,
                                     tall: i == now ? 58 : 42) {
                            VStack(alignment: .leading, spacing: 0) {
                                Text(parts.first ?? lift)
                                    .font(.system(i == now ? .headline : .subheadline, design: .rounded, weight: .heavy))
                                    .foregroundStyle(i == now ? WatchInk.cream : WatchInk.creamSoft)
                                    .strikethrough(isDone)
                                    .lineLimit(2).minimumScaleFactor(0.8)
                                if parts.count > 1 {
                                    Text(parts[1]).font(.system(i == now ? .title3 : .caption, design: .rounded, weight: .bold)).foregroundStyle(i == now ? WatchInk.accent : WatchInk.creamFaint).lineLimit(1)
                                }
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.trailing, 6)
        }
    }
}

// MARK: - The buttons

private struct WorkoutControls: View {
    let back: () -> Void
    @EnvironmentObject private var recorder: WorkoutRecorder
    @AppStorage(WorkoutSetting.voice) private var voice = VoiceFrom.auto.rawValue
    @State private var ending = false
    @State private var coaching = false

    private var leading: Bool { recorder.home != nil }
    private var canCoach: Bool { recorder.guide?.canCoach ?? false }
    private var coached: Bool { recorder.guide?.step?.bpm != nil }
    private var paused: Bool { recorder.stage == .paused }
    private var silent: Bool { voice == VoiceFrom.off.rawValue }

    /// Words, and big enough to hit at a run. The two that matter first.
    var body: some View {
        GeometryReader { geo in
            // Two more, when there's somewhere to go back to or nobody's plan to keep.
            let more = recorder.canGoHome || leading || canCoach
            let gap: CGFloat = more ? 5 : 6, unit = (geo.size.height - gap * (more ? 3 : 2)) / (more ? 11.4 : 10)
            VStack(spacing: gap) {
                Button(paused ? "Carry on" : "Pause") {
                    recorder.togglePause()
                    back()
                }
                .buttonStyle(WatchBlock(ink: WatchPoster.cream.ground, ground: WatchPoster.cream.words, tall: unit * (more ? 3.3 : 4), size: 26))
                Button("End") { ending = true }
                    .buttonStyle(WatchBlock(ink: WatchPoster.orange.ground, ground: WatchPoster.orange.words, tall: unit * (more ? 2.9 : 3.2), size: 24))
                if more {
                    HStack(spacing: gap) {
                        if recorder.canGoHome || leading {
                            Button(leading ? "Found it" : "Way back") {
                                recorder.toggleHome()
                                back()
                            }
                            .buttonStyle(WatchBlock(ink: WatchInk.good, ground: WatchInk.ground, filled: leading, tall: unit * 2.6, size: min(16, unit * 1.4)))
                        }
                        if canCoach {
                            Button("Coach") { coaching = true }
                                .buttonStyle(WatchBlock(ink: WatchInk.accent, ground: WatchInk.ground, filled: coached, tall: unit * 2.6, size: min(16, unit * 1.4)))
                        }
                    }
                }
                HStack(spacing: gap) {
                    Button { voice = (silent ? VoiceFrom.auto : .off).rawValue } label: {
                        Image(systemName: silent ? "speaker.slash.fill" : "speaker.wave.2.fill")
                    }
                    .buttonStyle(WatchBlock(ink: silent ? WatchInk.creamFaint : WatchInk.cream, ground: WatchInk.ground, filled: false, tall: unit * (more ? 2.6 : 2.8)))
                    .accessibilityLabel(silent ? "Voice is off" : "Voice is on")
                    Button {
                        back()
                        WKInterfaceDevice.current().enableWaterLock()
                    } label: { Image(systemName: "drop.fill") }
                        .buttonStyle(WatchBlock(ink: WatchInk.cream, ground: WatchInk.ground, filled: false, tall: unit * (more ? 2.6 : 2.8)))
                        .accessibilityLabel("Lock the screen")
                }
            }
        }
        .padding(.horizontal, 6)
        .padding(.bottom, 6)
        .confirmationDialog("How hard?", isPresented: $coaching, titleVisibility: .visible) {
            ForEach(WorkoutGuide.Effort.allCases) { effort in
                Button(effort.name) {
                    recorder.coach(effort)
                    back()
                }
            }
            if coached {
                Button("No coaching") {
                    recorder.coach(nil)
                    back()
                }
            }
        }
        .confirmationDialog("End this?", isPresented: $ending, titleVisibility: .visible) {
            Button("Save it") { recorder.end(save: true) }
            Button("Throw it away", role: .destructive) { recorder.end(save: false) }
            Button("Carry on", role: .cancel) { back() }
        }
    }
}

// MARK: - Afterwards

/// Where it went, in a ring of how hard it was, and the line out of it through
/// what it came to. The head of an activity on the phone.
private struct WorkoutSummary: View {
    @EnvironmentObject private var recorder: WorkoutRecorder
    @State private var effort = 0

    var body: some View {
        let n = recorder.now, sport = recorder.choice?.sport ?? .other
        GeometryReader { geo in
            let ring = geo.size.width * 0.5
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 8) {
                        RouteRing(shape: RouteShape.points(recorder.track), symbol: sport.symbol, zones: n.zones).frame(width: ring, height: ring)
                        VStack(alignment: .leading, spacing: -3) {
                            Text(sport.travels ? WorkoutWords.km(n.metres) : WorkoutWords.clock(n.elapsed))
                                .font(.system(size: 40, weight: .black, design: .rounded).monospacedDigit()).tracking(-1.5)
                                .lineLimit(1).minimumScaleFactor(0.5)
                            Text(sport.travels ? "km" : "in all").font(.system(.footnote, design: .rounded, weight: .bold)).foregroundStyle(WatchInk.creamFaint)
                        }
                        .foregroundStyle(WatchInk.cream)
                        Spacer(minLength: 0)
                    }
                    WatchLineFall(from: ring / 2)
                    WorkoutStops(stops: stops(n, sport), symbol: "", joined: true)
                    asks.padding(.top, 10)
                }
                .padding(.horizontal, 4)
                .padding(.top, 12)
            }
            .defaultScrollAnchor(WorkoutDemo.name == "saved-foot" ? .bottom : .top)
            .overlay(alignment: .top) { UnderTheTime() }
        }
    }

    private func stops(_ n: WorkoutFigures, _ sport: WristSport) -> [WorkoutStop] {
        var out: [WorkoutStop] = []
        func add(_ title: String, _ figure: String, _ detail: String? = nil, zone: Int? = 1) {
            out.append(WorkoutStop(id: title, title: title, detail: detail, figure: figure, state: .done, zone: zone))
        }
        if sport.travels {
            add("Time", WorkoutWords.clock(n.elapsed))
            if sport.isRide { add("Speed", WorkoutWords.one(n.speedMean.map { $0 * 3.6 }), "km/h, \(WorkoutWords.one(n.speedMax * 3.6)) at most") } else { add("Pace", WorkoutWords.pace(n.paceMean), "a kilometre") }
        }
        if let mean = n.bpmMean { add("Heart", WorkoutWords.whole(mean), n.bpmMax.map { "up to \(Int($0.rounded()))" }, zone: ZoneClock.zone(mean, max: recorder.heartMax)) }
        if sport.travels, recorder.choice?.indoors == false { add("Climb", WorkoutWords.whole(n.climb), "metres", zone: 2) }
        add("Energy", WorkoutWords.whole(n.kcal), "kcal", zone: 3)
        return out
    }

    @ViewBuilder private var asks: some View {
        let ink = WatchPoster.cream.ground
        VStack(alignment: .leading, spacing: 6) {
            if recorder.takesEffort {
                Text("How hard was it?").font(.system(.headline, design: .rounded, weight: .heavy)).foregroundStyle(WatchInk.cream)
                Text("1 hardly anything, 10 all you had").font(.system(.caption2, design: .rounded, weight: .medium)).foregroundStyle(WatchInk.creamFaint)
                Grid(horizontalSpacing: 4, verticalSpacing: 4) {
                    ForEach([1, 6], id: \.self) { from in
                        GridRow {
                            ForEach(from..<(from + 5), id: \.self) { i in
                                Button("\(i)") { effort = effort == i ? 0 : i }
                                    .buttonStyle(WatchBlock(ink: ink, ground: WatchInk.ground, filled: effort == i, tall: 36))
                            }
                        }
                    }
                }
            }
            Button("Done") {
                if effort > 0 { recorder.rate(effort) }
                recorder.close()
            }
            .buttonStyle(WatchBlock(ink: WatchInk.accent, ground: WatchInk.ground))
            .padding(.top, 4)
            Text("It’s in Apple Health. Your iPhone sends it on to SR.").font(.system(.caption2, design: .rounded, weight: .medium)).foregroundStyle(WatchInk.creamFaint)
        }
    }
}

/// North up, in a ring of the time it took by how hard the heart was going.
private struct RouteRing: View {
    let shape: [CGPoint]
    let symbol: String
    let zones: ZoneClock

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height), line = side * 0.095
            ZStack {
                Circle().stroke(WatchInk.cream.opacity(0.14), lineWidth: line).padding(line / 2)
                ForEach(0..<5, id: \.self) { i in
                    let total = max(1, zones.total), before = zones.seconds.prefix(i).reduce(0, +)
                    Circle().trim(from: before / total, to: (before + zones.seconds[i]) / total)
                        .stroke(WorkoutInk.zones[i], lineWidth: line)
                        .rotationEffect(.degrees(-90))
                        .padding(line / 2)
                }
                if shape.count > 1 {
                    Canvas { context, size in
                        let room = size.width * 0.52, off = (size.width - room) / 2
                        let points = shape.map { CGPoint(x: off + $0.x * room, y: off + $0.y * room) }
                        var path = Path()
                        path.addLines(points)
                        context.stroke(path, with: .color(WatchInk.cream), style: StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round))
                        for (at, open) in [(points.last, true), (points.first, false)] {
                            guard let at else { continue }
                            let spot = Path(ellipseIn: CGRect(x: at.x - 4, y: at.y - 4, width: 8, height: 8))
                            context.stroke(spot, with: .color(WatchInk.ground), lineWidth: 4)
                            context.fill(spot, with: .color(open ? WatchInk.ground : WatchInk.cream))
                            if open { context.stroke(spot, with: .color(WatchInk.cream), lineWidth: 2) }
                        }
                    }
                } else {
                    Image(systemName: symbol).font(.system(size: side * 0.3, weight: .semibold)).foregroundStyle(WatchInk.cream)
                }
            }
            .frame(width: side, height: side)
        }
        .accessibilityHidden(true)
    }
}

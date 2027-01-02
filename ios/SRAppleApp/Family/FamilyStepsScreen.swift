import Charts
import SwiftUI

/// Steps, on the line: where you stand, the day climbing against the days
/// behind it, everyone on the board, how lately has gone, where today is
/// heading, and the ground it has covered.
///
/// The site refreshes the board every fifteen minutes from each person's
/// companion uploads and pushes whoever is knocked off the top; this page is
/// where that push lands. Your own row takes this iPhone's Apple Health count
/// when it is ahead of the board's, and says so ("live").
///
/// What it says is decided in `StepsLine.swift`. The owner's site has a page
/// about steps as well, with the year, what goes with it and four weeks ahead,
/// and this opens it; anybody else's year is their own phone's, and is here.
struct FamilyStepsScreen: View {
    @ObservedObject private var store = FamilyStepsStore.shared
    @ObservedObject private var landgrab = LandgrabStore.shared
    @StateObject private var own = StepsOwn()
    /// The board has been asked for since this page came to the front.
    @State private var asked = false
    @AppStorage(HomeLayout.key) private var homeLayout = ""
    /// How much more than last year, in hundredths. Theirs, on this phone.
    @AppStorage("steps.year.percent") private var percent = StepsYear.usual
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var router: Router

    /// Re-read while the page is open: the board moves every fifteen minutes.
    static let refreshInterval: Duration = .seconds(120)
    private let hue = SR.Hue.steps

    var body: some View {
        ReadPage(title: "Steps", ramp: [hue.onPage], identifier: "family-steps-screen", refresh: { await pull() }) {
            if board == nil, !asked || !store.loaded {
                ReadWaiting(state: .loading, what: "The step board", retry: again)
            } else {
                let climb = own.climb(count: count)
                head(climb).srPoster(0)
                race.srPoster(1, room: 10, foot: 8)
                lately(climb).srPoster(2, foot: own.days.isEmpty && !hasYear ? 0 : 8)
                ground.srPoster(3, foot: 8)
            }
        }
        // Its own task, so it runs beside the step board's, never after it.
        .task { await landgrab.load() }
        .task { await own.load() }
        // Every other phone in the family, asked for its count and place now.
        .task { await store.askEveryone() }
        .animation(.snappy, value: store.asking)
        // Polled in front only; restarted with a fresh read on the way back.
        .task(id: scenePhase != .background) {
            guard scenePhase != .background else { return }
            asked = false
            await store.load()
            asked = true
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.refreshInterval)
                guard !Task.isCancelled else { break }
                await store.load()
                await own.refresh()
            }
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            Task { await landgrab.load() }
            // The two together, or the picture counts past its own sentence.
            Task {
                await store.load()
                await own.refresh()
            }
        }
    }

    private func pull() async {
        // Not awaited: the pull ends when the step board is back.
        Task { await LandgrabStore.shared.load() }
        async let board: Void = store.load()
        async let mine: Void = own.load()
        _ = await (board, mine)
    }

    private func again() {
        Task { await store.load() }
    }

    /// The board, if it is today's. One left in memory overnight is last
    /// night's race, and no news of this morning.
    private var board: FamilyStepsBoard? { store.shown.flatMap { FamilySteps.isToday($0) ? $0 : nil } }

    /// Yours, as the sentence says it, so the picture under it says no other.
    private var count: Int { board?.mine?.steps ?? 0 }

    /// The site keeps a page about the owner's own steps, and nobody else's.
    private var hasYear: Bool {
        AccessStore.ownerSite && AccessStore.shared.viewingAs == nil && AccessStore.shared.allows(.health)
    }

    // MARK: Where you stand

    private var sentence: LineSentence {
        guard board == nil, let message = store.message else { return StepsLine.sentence(board) }
        return LineSentence(runs: [.init("The step board didn\u{2019}t come.", .bad), .init(" \(message)")])
    }

    private func head(_ climb: StepsClimb?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ReadTop(sentence: sentence, identifier: "steps-hero")
            if let climb { StepsClimbHead(climb: climb, hue: hue) }
        }
    }

    // MARK: Everyone

    private var race: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let board {
                if !board.people.isEmpty {
                    let faces = FamilyFaces()
                    SRLineHeading(text: ["Today", StepsLine.updated(board)?.lowercased()].compactMap { $0 }.joined(separator: ", "))
                    if let asking = store.asking { waking(asking) }
                    ForEach(StepsLine.race(board, now: Date())) { racer($0, faces) }
                }
                if let won = StepsLine.yesterday(board, mine: own.days.last ?? nil) {
                    SRStopRow(stop: SRStop(mark: .symbol("trophy.fill", hue), title: won.title, detail: won.detail, figure: won.figure, tint: hue.onPage))
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(won.spoken)
                        .accessibilityIdentifier("steps-yesterday")
                }
                if board.mine == nil {
                    ReadSays(text: "Your steps reach the board from this app\u{2019}s Apple Health upload. Turn on Activity in Settings, Apple Health.",
                             identifier: "steps-join")
                }
            }
        }
    }

    private func racer(_ racer: StepsLine.Racer, _ faces: FamilyFaces) -> some View {
        ReadShareRow(mark: .face(id: racer.id, subject: faces.subject(named: racer.name), name: racer.name, faces: faces), title: racer.title,
                     detail: racer.detail, figure: racer.figure, share: racer.share, hue: hue, quiet: !racer.me)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(racer.spoken)
            .accessibilityIdentifier("steps-row-\(racer.id)")
    }

    private func waking(_ asking: Int) -> some View {
        SRLineRow(mark: nil) {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Asking \(asking == 1 ? "1 phone" : "\(asking) phones") for their steps and where they are")
                    .font(SR.Text.secondary(14))
                    .foregroundStyle(SR.inkMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .transition(.opacity)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("steps-asking")
    }

    // MARK: Yours

    @ViewBuilder
    private func lately(_ climb: StepsClimb?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            let stops = StepsLine.lately(own.days, today: own.today)
            if !stops.isEmpty {
                lastYear
                SRLineHeading(text: "Yours, lately")
                ForEach(stops) { ReadStopRow(stop: $0, hue: hue, symbol: "figure.walk") }
            }
            if !hasYear { year }
            if let midnight = climb?.stop {
                SRLineHeading(text: "What\u{2019}s ahead")
                ReadStopRow(stop: midnight, hue: hue, symbol: "figure.walk", later: true)
            }
            if hasYear {
                SRLineHeading(text: "Further in")
                ReadDoor(title: "Your year in steps", detail: "Month by month, what goes with a good day, and four weeks ahead", symbol: "chart.xyaxis.line",
                         hue: hue, identifier: "steps-year", open: openYear)
            }
        }
    }

    /// The month against the same one last year, and what to aim for because of it.
    @ViewBuilder
    private var lastYear: some View {
        SRLineHeading(text: "Against last year")
        if let year = StepsYear(own.past, today: own.today, percent: percent) {
            ReadStopRow(stop: year.today(count), hue: hue, symbol: "target")
                .accessibilityIdentifier("steps-target")
            ForEach([year.soFar, year.year].compactMap { $0 }) { ReadStopRow(stop: $0, hue: hue, symbol: "calendar") }
            SRLineRow(mark: .symbol("slider.horizontal.3", hue), tint: hue.onPage) {
                Stepper(value: $percent, in: StepsYear.range) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(percent == 0 ? "Match last year" : "\(percent)% more than last year").font(SR.Text.title()).foregroundStyle(SR.ink)
                        Text(year.why(percent)).font(SR.Text.secondary(13)).foregroundStyle(SR.inkMuted).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .accessibilityIdentifier("steps-percent")
        } else {
            ReadSays(text: "This iPhone wasn\u{2019}t counting enough last \(ReadWords.months[own.today.month - 1]) to set you a target from it. Keep it with you, and next year it will have one.",
                     identifier: "steps-no-year")
        }
    }

    /// Off this phone, for somebody the site keeps no page about.
    @ViewBuilder
    private var year: some View {
        let kept = StepsLine.months(own.days, today: own.today), week = StepsLine.weekdays(own.days, today: own.today)
        let months = ReadColumns.months(kept, format: .steps, fromZero: true), days = ReadColumns.weekdays(week, format: .steps, fromZero: true)
        if months.drawable || days.drawable {
            SRLineHeading(text: "The long view")
            if months.drawable {
                ReadColumnsStop(stop: ReadStop(key: "months", title: "Month by month", detail: StepsLine.ends(kept) ?? "Your average day in each"), columns: months, hue: hue)
            }
            if days.drawable {
                ReadColumnsStop(stop: ReadStop(key: "weekdays", title: "Days of the week", detail: StepsLine.ends(week)), columns: days, hue: hue)
            }
        }
    }

    /// On Health's own stack, where everything further in from it opens.
    private func openYear() {
        if router.tab != .health { router.show(.health) }
        router.push(HealthRoute.measure("steps"), on: .health)
    }

    // MARK: The ground

    /// Landgrab reads its own endpoint and draws nothing until it has a board,
    /// so it can never hold up or break the steps above it.
    private var ground: some View {
        VStack(alignment: .leading, spacing: 0) {
            FamilyCoachStops(hue: hue)
            LandgrabSection()
            FamilyShowOnToday(isOn: HomeShowsBinding.binding(.steps, raw: $homeLayout), what: "Your steps so far, in the line at the top.", onLine: true)
                .padding(.top, 14)
        }
    }
}

/// What this iPhone knows of its own steps: eight weeks by the hour, and a year
/// by the day. Only ever whoever is holding it, so nothing at all while the
/// owner is looking at the app as somebody else.
@MainActor
final class StepsOwn: ObservableObject {
    /// 24 to a day, oldest first; the last is today.
    @Published private(set) var hours: [[Double]] = []
    /// Oldest first and ending yesterday; nil where the phone had none.
    @Published private(set) var days: [Double?] = []
    /// The same, and as much again before it: last year's, for this year's target.
    @Published private(set) var past: [Double?] = []
    /// When they were read.
    @Published private(set) var at = Date()

    private static let year = 365, twoYears = 762

    var today: ReadWords.Day { StepsLine.day(at) }

    func load() async {
        guard AccessStore.shared.viewingAs == nil else {
            hours = []
            days = []
            past = []
            return
        }
        let now = Date()
        async let hourly = LiveSteps.hours(days: StepsClimb.window, now: now)
        async let daily = LiveSteps.before(days: Self.twoYears, now: now)
        let read = await hourly, counted = await daily
        guard !Task.isCancelled else { return }
        hours = read
        past = StepsLine.days(counted)
        days = Array(past.suffix(Self.year))
        at = now
    }

    /// Today again; the days behind it only once it is another day.
    func refresh() async {
        let now = Date()
        guard !hours.isEmpty, AccessStore.shared.viewingAs == nil, Calendar.current.isDate(now, inSameDayAs: at) else { return await load() }
        guard let today = await LiveSteps.hours(days: 0, now: now).last, !hours.isEmpty else { return }
        hours[hours.count - 1] = today
        at = now
    }

    /// `count`: what the page says today comes to.
    func climb(count: Int) -> StepsClimb? {
        guard let today = hours.last else { return nil }
        // By the clock: a day the clocks change is not 24 hours long.
        let parts = Calendar.current.dateComponents([.hour, .minute], from: at)
        let climb = StepsClimb(today: today, at: Double(parts.hour ?? 0) + Double(parts.minute ?? 0) / 60, count: count, past: Array(hours.dropLast()))
        return climb.drawable ? climb : nil
    }
}

// MARK: - The day's climb

/// The day at the head of the page, whose own line goes on to be the page's.
private struct StepsClimbHead: View {
    let climb: StepsClimb
    let hue: SR.Hue
    @State private var touched: Double?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ReadReading(reading: climb.reading(touched))
                .padding(.bottom, 6)
            StepsClimbView(climb: climb, ramp: [hue.onPage], touched: $touched)
                .srLampHere()
            Color.clear.frame(height: ReadDraw.sweep)
        }
        .padding(.horizontal, SRLine.trailing)
    }
}

/// Today climbing against your usual day, and dotted on to midnight: the shape
/// Activities draws a year in (`YearChartView`).
struct StepsClimbView: View {
    let climb: StepsClimb
    var ramp: [Color] = []
    @Binding var touched: Double?
    @Environment(\.srPoster) private var poster
    @ScaledMetric(relativeTo: .caption) private var gutter: CGFloat = 38

    var body: some View {
        let ink = SRThread.first(ramp, on: poster), behind = poster?.ground ?? SR.paper, later = poster?.line ?? SR.Hue.trips.onPage
        VStack(alignment: .leading, spacing: 3) {
            Chart {
                ReadGrid(scale: climb.scale, format: .steps)
                usual
                ahead(later)
                today(ink)
                RuleMark(x: .value("Hour", climb.at), yStart: .value("Foot", climb.scale.floor), yEnd: .value("Now", climb.reached))
                    .foregroundStyle(ink)
                    .lineStyle(StrokeStyle(lineWidth: SRThread.width))
                PointMark(x: .value("Hour", climb.at), y: .value("Steps", climb.reached))
                    .symbol { ReadEnd(colour: ink, behind: behind) }
                if let touched {
                    RuleMark(x: .value("Hour", min(24, max(0, touched))))
                        .foregroundStyle(SR.inkGhost)
                        .lineStyle(StrokeStyle(lineWidth: 1))
                }
            }
            .modifier(ReadPlot(x: 0...24, scale: climb.scale, lead: gutter, end: ReadDraw.end, tall: ReadDraw.tall))
            .srChartTouch($touched)
            .overlay {
                // Now is wherever in the day it is.
                GeometryReader { geo in
                    ReadLeave()
                        .position(x: gutter + CGFloat(climb.across) * max(0, geo.size.width - gutter - ReadDraw.end), y: geo.size.height)
                }
                .allowsHitTesting(false)
            }
            ReadFoot(words: climb.letters.map { .init(id: $0.day, text: $0.text, across: Double($0.day) / 24) }, lead: gutter)
        }
        .animation(nil, value: touched)
        .readAloud("Steps today", touched == nil ? climb.spoken : climb.reading(touched).spoken, identifier: "steps-climb") { step in
            touched = min(24, max(0, (touched ?? climb.at) + Double(step)))
        }
    }

    /// The middle half of the days behind it, quiet, and the middle one with its
    /// name on it.
    @ChartContentBuilder
    private var usual: some ChartContent {
        ForEach(climb.usual) { rung in
            AreaMark(x: .value("Hour", Double(rung.hour)), yStart: .value("Low", rung.low), yEnd: .value("High", rung.high), series: .value("Day", "usual range"))
                .foregroundStyle(SR.inkMuted.opacity(ReadDraw.shade(poster)))
        }
        ForEach(climb.usual) { rung in
            LineMark(x: .value("Hour", Double(rung.hour)), y: .value("Steps", rung.middle), series: .value("Day", "usual"))
                .foregroundStyle(SR.inkMuted)
                .lineStyle(StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
        }
        if let named = climb.named {
            PointMark(x: .value("Hour", Double(named.rung.hour)), y: .value("Steps", named.rung.middle))
                .symbolSize(0)
                .annotation(position: named.under ? .bottomTrailing : .topLeading, spacing: 2) {
                    Text("usual")
                        .font(SR.mono(11))
                        .foregroundStyle(SR.inkMuted)
                }
        }
    }

    @ChartContentBuilder
    private func ahead(_ later: Color) -> some ChartContent {
        if let ahead = climb.ahead {
            AreaMark(x: .value("Hour", climb.at), yStart: .value("Low", climb.reached), yEnd: .value("High", climb.reached), series: .value("Day", "reach"))
                .foregroundStyle(later.opacity(ReadDraw.shade(poster)))
            AreaMark(x: .value("Hour", 24.0), yStart: .value("Low", ahead.low), yEnd: .value("High", ahead.high), series: .value("Day", "reach"))
                .foregroundStyle(later.opacity(ReadDraw.shade(poster)))
            LineMark(x: .value("Hour", climb.at), y: .value("Steps", climb.reached), series: .value("Day", "ahead"))
                .foregroundStyle(later)
                .lineStyle(StrokeStyle(lineWidth: SRThread.width, lineCap: .round, dash: [0.1, 7]))
            LineMark(x: .value("Hour", 24.0), y: .value("Steps", ahead.value), series: .value("Day", "ahead"))
                .foregroundStyle(later)
                .lineStyle(StrokeStyle(lineWidth: SRThread.width, lineCap: .round, dash: [0.1, 7]))
        }
    }

    @ChartContentBuilder
    private func today(_ ink: Color) -> some ChartContent {
        ForEach(climb.now) { dot in
            LineMark(x: .value("Hour", dot.hour), y: .value("Steps", dot.value), series: .value("Day", "today"))
                .foregroundStyle(ink)
                .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
        }
    }
}

/// "Show on Home", at the foot of Steps and Tasks — the same switch as
/// Settings → Home. `what`: a sentence on what it puts there.
struct FamilyShowOnToday: View {
    @Binding var isOn: Bool
    let what: String
    /// On a page drawn on the line there is no card for it to sit in.
    var onLine = false

    var body: some View {
        Group {
            if onLine {
                SRLineRow(mark: .symbol("house.fill", .steps), tint: SR.Hue.steps.onPage) { toggle }
            } else {
                toggle
                    .padding(.horizontal, SR.cardPadding)
                    .padding(.vertical, 12)
                    .srGlassCard(.paper)
            }
        }
        .accessibilityIdentifier("show-on-today")
    }

    private var toggle: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Show on Home")
                    .font(SR.Text.title())
                    .foregroundStyle(SR.ink)
                Text("\(what) On this phone only.")
                    .font(SR.Text.secondary(13))
                    .foregroundStyle(SR.inkMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .tint(SR.accent)
    }
}

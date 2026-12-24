import CoreLocation
import SwiftUI

// What the pages about routes share (`RouteLine.swift` has their words): your
// outings, for a route to be put beside; what it would be for you; its climb;
// and the picture of how far each of a list of them is.

extension ReadPath {
    /// The newest of your outings, as many as the site gives at once.
    static let past = TrailPath.activities(limit: 200)
}

/// The list does not say when it was made, and has no "this morning" in it.
extension ActivitiesPage: ReadDated { var generatedAt: String { "" } }

/// Your outings, for a route to be put beside.
struct RouteBeside {
    let rows: [ActivityRow]
    let log: RouteLine.Log

    /// `page` is nil until it has come, and when it did not: what Activities
    /// already has does instead.
    @MainActor
    init(_ page: ActivitiesPage?) {
        let rows = page?.activities ?? ActivitiesStore.shared.rows
        let today = ReadWords.Day(ActivityDay.key(Date())) ?? ReadWords.Day(year: 2026, month: 1, day: 1)
        self.rows = rows
        log = RouteLine.Log(outings: rows.compactMap { $0.past }, whole: page.map { $0.nextBefore == nil } ?? false,
                            known: page != nil || !rows.isEmpty, today: today)
    }

    func row(_ id: String) -> ActivityRow? { rows.first { $0.id == id } }
}

private extension ActivityRow {
    /// What the pure words need of it.
    var past: RouteLine.Past? {
        guard let day = ActivityDay.key(self).flatMap({ ReadWords.Day($0) }), let metres = distanceM else { return nil }
        return RouteLine.Past(id: id, sport: Sport.key(activityType), day: day, metres: metres, seconds: timeS, climb: elevationGainM)
    }
}

extension PlannedRouteSummary {
    /// What the pure words need of it.
    var measured: RouteLine.Route { RouteLine.Route(sport: Sport.key(sport), metres: distanceM, climb: ascentM, seconds: durationS) }
}

extension RouteWay {
    init(route: [RoutePoint], metres: Double) {
        let track: [(lat: Double, lng: Double, ele: Double?)] = route.map { point in (lat: point.lat, lng: point.lng, ele: point.ele) }
        self.init(track, metres: metres)
    }
}

extension RouteSport {
    /// All of them, to pick from.
    static let chips: [SRChip] = allCases.map { SRChip(id: $0.rawValue, title: $0.label, icon: $0.icon) }
}

/// A page's own answers, under its sentence.
struct RouteAnswers<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        SRFlowLayout(spacing: 10) { content }
            .padding(.horizontal, SRLine.trailing)
            .padding(.bottom, 20)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A stop that is there to be read rather than glanced at, so however many
/// lines its words run to, none of them is cut.
struct RouteSaid: View {
    let stop: ReadStop
    let hue: SR.Hue
    let symbol: String

    var body: some View {
        SRStopRow(stop: drawn)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(stop.spoken)
            .accessibilityIdentifier("read-\(stop.key)")
    }

    private var drawn: SRStop {
        var drawn = stop.drawn(hue, symbol: symbol)
        // Under a figure they have the width of the page. A small chart is as
        // tall as they are, and under that they would be a gap away.
        drawn.long = stop.trend == nil
        return drawn
    }
}

// MARK: - For you

/// What a route would be for you: how long it would take, how it is beside what
/// you do, what it would make of the week, and the last one like it.
struct RouteForYou: View {
    let route: RouteLine.Route
    let beside: RouteBeside
    /// Where it starts, for when it gets dark there.
    let from: CLLocationCoordinate2D?
    /// It comes back there.
    let loops: Bool
    /// The page has opened on its climb.
    var headed = false

    var body: some View {
        let log = beside.log, hue = Sport.hue(route.sport)
        let time = RouteLine.time(route, log), place = RouteLine.place(route, log), climb = RouteLine.climb(route, log, headed: headed)
        let week = RouteLine.week(route, log), like = RouteLine.like(route, log)
        let few = log.known && time == nil && place == nil && like == nil
        VStack(alignment: .leading, spacing: 0) {
            // Its pace lately and the light are never here without the time.
            if few || time != nil || place != nil || climb != nil || week != nil { SRLineHeading(text: "What it would be for you") }
            if let time { RouteSaid(stop: time, hue: hue, symbol: "clock.fill") }
            if let pace = RouteLine.lately(route.sport, log) { RouteSaid(stop: pace, hue: hue, symbol: "speedometer") }
            if let place { OutingPlaceStop(place: place, symbol: "ruler.fill", hue: hue) }
            if let climb { RouteSaid(stop: climb, hue: .wildmind, symbol: "mountain.2.fill") }
            if let week { RouteSaid(stop: week, hue: hue, symbol: "calendar") }
            if let light { RouteSaid(stop: light, hue: ReadMark.hue("daylight"), symbol: "sun.horizon.fill") }
            if few { ReadSays(text: RouteLine.tooFew(route.sport, log), identifier: "route-few") }
            if let like, let row = beside.row(like.outing.id) {
                SRLineHeading(text: like.heading)
                OutingStop(row: row)
                ReadSays(text: like.words, identifier: "route-like")
            }
        }
    }

    /// When to be off by to be back in the light: today, or tomorrow once it is
    /// too late today. Only near enough to home for this phone's clock to be
    /// the one it will be walked by.
    private var light: ReadStop? {
        guard let from, let takes = RouteLine.takes(route, beside.log) else { return nil }
        let now = Date(), calendar = Calendar.current, place = SRSun.Place(latitude: from.latitude, longitude: from.longitude)
        let ahead = Double(calendar.timeZone.secondsFromGMT(for: now)) / 3600
        guard abs(ahead - from.longitude / 15) < 2.5 else { return nil }
        for days in [0.0, 1.0] {
            guard case .rises(let rise, sets: let set) = SRSun.day(at: now, place, plus: days) else { return nil }
            if days == 0, set.addingTimeInterval(-takes.seconds) < now { continue }
            let clock = calendar.dateComponents([.hour, .minute], from: set)
            return RouteLine.light(sunset: Double(clock.hour ?? 0) + Double(clock.minute ?? 0) / 60, hours: set.timeIntervalSince(rise) / 3600,
                                   takes: takes.seconds, loop: loops, tomorrow: !calendar.isDate(set, inSameDayAs: now))
        }
        return nil
    }
}

// MARK: - Its climb

/// The climb of a route as the head of its page: the ground from the start to
/// the finish, and the page's line coming down off the end of it.
struct RouteClimbHead: View {
    let way: RouteWay
    let route: RouteLine.Route
    let down: Double?
    let ramp: [Color]
    @State private var touched: Double?

    var body: some View {
        let trace = way.trace, dot = touched.flatMap { trace.nearest($0) }
        VStack(alignment: .leading, spacing: 0) {
            ReadReading(reading: way.reading(dot, route, down: down))
                .padding(.bottom, 6)
            ReadTraceView(chart: trace, name: "Height", colour: SR.Hue.wildmind.onPage, filled: true, ramp: ramp, leaves: true,
                          said: way.aloud(route, down: down), identifier: "route-climb", touched: $touched)
                .srLampHere()
            Color.clear.frame(height: ReadDraw.sweep)
        }
        .padding(.horizontal, SRLine.trailing)
    }
}

/// The same on the line, for a page that has its map for a head.
struct RouteGround: View {
    let way: RouteWay
    @State private var touched: Double?

    var body: some View {
        let trace = way.trace, dot = touched.flatMap { trace.nearest($0) }
        ReadPicture(symbol: "mountain.2.fill", hue: .wildmind, title: "The ground", detail: dot.map { trace.spoken($0) } ?? way.half) {
            ReadTraceView(chart: trace, name: "Height", colour: SR.Hue.wildmind.onPage, filled: true, identifier: "route-climb", touched: $touched)
        }
    }
}

// MARK: - How far each of them is

/// A list of routes as the head of its page: each one's number, standing as far
/// along the line as the route goes, and the line going on down the page.
struct RouteSpreadHead: View {
    let spread: RouteSpread
    /// What each is for, in the list's order.
    let sports: [String]
    let ramp: [Color]
    /// Each of them, and how far it is.
    let aloud: String
    let identifier: String
    @Environment(\.srPoster) private var poster

    private static let bend: CGFloat = 16
    /// However many stand on one another, no taller than this.
    private static let most: CGFloat = 120

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 3) {
                Text(words.heldTogether)
                    .font(SR.Text.secondary(14))
                    .foregroundStyle(SR.inkMuted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 10)
                picture
                ReadFoot(words: ticks, end: end)
            }
            .srLampHere()
            .readAloud("How far each of them is", aloud, identifier: identifier)
            Color.clear.frame(height: ReadDraw.sweep)
        }
        .padding(.horizontal, SRLine.trailing)
    }

    private var words: String {
        let what = spread.numbered ? "How far each of them is, by its number below" : "How far each of them is"
        return what + (spread.note.map { ". \($0)" } ?? "")
    }

    private var size: CGFloat { spread.numbered ? 28 : 12 }
    private var step: CGFloat { min(size + 4, Self.most / CGFloat(max(1, spread.levels - 1))) }
    /// How far down the line is.
    private var level: CGFloat { CGFloat(spread.levels - 1) * step + size / 2 + 2 }
    /// Between the end of the scale and the right-hand edge, where it turns.
    private var end: CGFloat { ReadDraw.end + Self.bend + size / 2 }

    private var ticks: [ReadFoot.Word] {
        spread.scale.ticks.filter { spread.scale.up($0) < 0.94 }.enumerated().map { index, tick in
            ReadFoot.Word(id: index, text: ReadWords.tick(tick, .km) + " km", across: spread.scale.up(tick))
        }
    }

    private var picture: some View {
        GeometryReader { geo in
            let room = max(0, geo.size.width - end)
            ZStack(alignment: .topLeading) {
                ForEach(ticks) { tick in
                    Rectangle()
                        .fill(SR.inkGhost)
                        .frame(width: 1, height: 6)
                        .position(x: room * CGFloat(tick.across), y: level + 8)
                }
                RouteSpreadLine(level: level, end: ReadDraw.end, bend: Self.bend)
                    .stroke(SRThread.first(ramp, on: poster), style: StrokeStyle(lineWidth: SRThread.width, lineCap: .round, lineJoin: .round))
                ForEach(spread.marks) { mark in
                    sign(mark)
                        .position(x: room * CGFloat(mark.across), y: level - CGFloat(mark.level) * step)
                }
            }
        }
        .frame(height: level + Self.bend + 6)
        .overlay(alignment: .bottomTrailing) { ReadLeave().padding(.trailing, ReadDraw.end - 0.5) }
    }

    @ViewBuilder
    private func sign(_ mark: RouteSpread.Mark) -> some View {
        let hue = Sport.hue(sports.indices.contains(mark.id - 1) ? sports[mark.id - 1] : "walk")
        if spread.numbered {
            SRStopMarkView(mark: .number(mark.id, hue))
        } else {
            Circle()
                .fill(poster?.mark ?? hue.onPage)
                .overlay(Circle().stroke(poster?.ground ?? SR.paper, lineWidth: 1.5))
                .frame(width: size, height: size)
        }
    }
}

/// Along, and round the corner at the end of it to where the page's line starts.
private struct RouteSpreadLine: Shape {
    let level: CGFloat
    let end: CGFloat
    let bend: CGFloat

    func path(in rect: CGRect) -> Path {
        let right = rect.maxX - end
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: level))
        path.addLine(to: CGPoint(x: right - bend, y: level))
        path.addQuadCurve(to: CGPoint(x: right, y: level + bend), control: CGPoint(x: right, y: level))
        path.addLine(to: CGPoint(x: right, y: rect.maxY))
        return path
    }
}

import SwiftUI

/// Today, one lane per person whose day this phone may see.
struct FamilyDayModel: Equatable {
    struct Row: Equatable, Identifiable {
        let subject: String
        let name: String
        let isSelf: Bool
        let day: FamilyDayMath.Day
        let peakKm: Double
        var id: String { subject }

        var title: String { isSelf ? "You" : HomeFacts.first(name) }
        /// "Home all day", or the furthest they have been.
        var summary: String {
            peakKm < FamilyDayMath.homeKm ? "Home all day" : "Furthest \(FamilyOrbitMath.formatKm(peakKm))"
        }

        func reading(at t: Double) -> String {
            guard let km = FamilyDayMath.km(day, at: t) else { return "No signal" }
            return km < FamilyDayMath.homeKm ? "Home" : "\(FamilyOrbitMath.formatKm(km)) away"
        }
    }

    let rows: [Row]
    let start: Double
    let end: Double
    let maxKm: Double
    var span: Double { end - start }

    static func make(view: HouseholdView, watch: [WatchedPlace]?, now: Date = Date()) -> FamilyDayModel? {
        // Somebody in all day has no trail, and is still somebody's answer.
        let withDays = view.people.filter { person in
            guard let today = person.today else { return false }
            return today.trail.count > 1 || (person.status == "home" && today.minutesOut == 0)
        }
        guard !withDays.isEmpty else { return nil }
        let homeFix = FamilyOrbitMath.home(people: view.people, watch: watch)
        let window = FamilyDayMath.window(now: now, trails: withDays.compactMap { $0.today?.trail })
        let rows = withDays.compactMap { person -> Row? in
            var trail = (person.today?.trail ?? []).filter { $0.count >= 3 }
            // Where they are now is newer than the trail, which goes quiet
            // while a phone sits still: a day at school is not over at nine.
            if let pin = person.position, let at = FamilyPerson.isoDate(pin.at)?.timeIntervalSince1970, at > trail.last?[2] ?? 0 {
                trail.append([pin.lat, pin.lon, at])
            }
            guard let home = homeFix ?? trail.first.map({ GeoPoint(lat: $0[0], lon: $0[1]) }) else { return nil }
            let samples = trail.map { fix in
                FamilyDayMath.Sample(t: fix[2] - window.start,
                                     km: FamilyOrbitMath.distanceKm(home, GeoPoint(lat: fix[0], lon: fix[1])),
                                     lat: fix[0], lon: fix[1])
            }
            let day = FamilyDayMath.day(samples, end: window.end - window.start)
            guard !day.stretches.isEmpty else { return nil }
            return Row(subject: person.subject, name: person.name, isSelf: person.isSelf, day: day,
                       peakKm: day.stretches.flatMap { $0 }.map(\.km).max() ?? 0)
        }
        guard !rows.isEmpty else { return nil }
        return FamilyDayModel(rows: rows, start: window.start, end: window.end, maxKm: max(rows.map(\.peakKm).max() ?? 0, 2))
    }
}

/// Everyone's day, by how far from home: a face, a name and their furthest,
/// over a line that lies flat at home and climbs as they go. Each has a lane
/// of their own (they used to overlap, and a tall day hid the one behind it)
/// on one scale and one clock, so a glance down the page says who was out when.
/// A finger along it reads everybody at that time.
struct FamilyDayLanes: View {
    let model: FamilyDayModel
    let colours: [String: Color]
    let faces: FamilyFaces
    let openPerson: (String) -> Void
    @State private var finger: CGFloat?
    @ScaledMetric(relativeTo: .body) private var scaledFace: CGFloat = 34
    @ScaledMetric(relativeTo: .caption) private var hourRoom: CGFloat = 46
    @ScaledMetric(relativeTo: .caption) private var axisHeight: CGFloat = 18
    @Environment(\.srPoster) private var poster

    private static let lane: CGFloat = 56
    /// Room at the right for the dot that is now.
    private static let end: CGFloat = 7
    private var face: CGFloat { min(scaledFace, 48) }
    private var gap: CGFloat { max(8, SRLine.words - SRLine.rail - face / 2) }
    private var lead: CGFloat { face + gap }
    /// What puts the faces on the page's own rail, and the lines under its words.
    static func inset(face: CGFloat) -> CGFloat { max(4, SRLine.rail - face / 2) }

    var body: some View {
        GeometryReader { geo in
            let width = max(1, geo.size.width - lead - Self.end)
            let across = finger.map { min(max($0 - lead, 0), width) }
            let touched = across.map { Double($0 / width) * model.span }
            VStack(alignment: .leading, spacing: 0) {
                ForEach(model.rows) { row in
                    lane(row, width: width, touched: touched)
                }
                hours(width: width, touched: touched)
            }
            .background(alignment: .topLeading) { grid(width: width) }
            // Anywhere right of the faces, words and all: a line is a thin
            // thing to have to hit.
            .overlay(alignment: .topLeading) {
                Color.clear
                    .frame(width: width + Self.end, height: lanesHeight)
                    .srFinger { point in finger = point.map { $0.x + lead } }
                    .offset(x: lead)
            }
            .overlay(alignment: .topLeading) {
                if let across {
                    Rectangle().fill(SR.inkSecondary)
                        .frame(width: 1, height: lanesHeight)
                        .offset(x: lead + across)
                        .allowsHitTesting(false)
                }
            }
        }
        .frame(height: lanesHeight + axisHeight)
        .padding(.leading, Self.inset(face: face))
        .padding(.trailing, SRLine.trailing - Self.end)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("family-day")
    }

    private var head: CGFloat { axisHeight + 4 }
    private var rowHeight: CGFloat { head + Self.lane + 14 }
    private var lanesHeight: CGFloat { rowHeight * CGFloat(model.rows.count) }

    // MARK: A lane

    private func lane(_ row: FamilyDayModel.Row, width: CGFloat, touched: Double?) -> some View {
        HStack(alignment: .bottom, spacing: gap) {
            Button {
                SRHaptic.tap()
                openPerson(row.subject)
            } label: {
                FamilyFace(subject: row.subject, id: row.subject, name: row.name, size: face, faces: faces)
                    .frame(width: face, height: Self.lane, alignment: .bottom)
                    .contentShape(Rectangle())
            }
            .buttonStyle(SRPressStyle())
            .accessibilityLabel("\(row.title): \(row.summary)")
            .accessibilityHint("Opens their page")
            .accessibilityIdentifier("family-day-\(row.subject)")
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(row.title)
                        .font(SR.Text.title(15))
                        .foregroundStyle(SR.ink)
                    Spacer(minLength: 0)
                    Text(touched.map { row.reading(at: $0) } ?? row.summary)
                        .font(SR.Text.mono(13))
                        .foregroundStyle(touched == nil ? SR.inkSecondary : SR.ink)
                        .contentTransition(.identity)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(width: width, height: axisHeight)
                FamilyDayLine(day: row.day, span: model.span, maxKm: model.maxKm, colour: ink(row.subject),
                              behind: poster?.ground ?? SR.paper, end: Self.end)
                    .equatable()
                    .frame(width: width + Self.end, height: Self.lane)
            }
            .accessibilityHidden(true)
        }
        .frame(height: rowHeight, alignment: .top)
    }

    /// A person's colour here. Two of Posters' own people are the colour of a
    /// poster: there they are moved until they show.
    private func ink(_ subject: String) -> Color {
        let colour = colours[subject] ?? SR.accent
        guard let poster else { return colour }
        return SRRGB.color(poster.poster.own(SRRGB.hex(of: colour)).mark)
    }

    // MARK: The clock

    private struct Tick: Identifiable {
        let id: Int
        let x: CGFloat
    }

    private func ticks(width: CGFloat) -> [Tick] {
        let step = FamilyDayMath.hourStep(span: model.span, width: Double(width), room: Double(hourRoom))
        let from = Date(timeIntervalSince1970: model.start), calendar = Calendar.current
        return stride(from: 0, to: 24, by: step).compactMap { hour in
            guard let at = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: from) else { return nil }
            let t = at.timeIntervalSince1970 - model.start
            guard t >= 0, t <= model.span else { return nil }
            return Tick(id: hour, x: CGFloat(t / model.span) * width)
        }
    }

    private func grid(width: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(ticks(width: width)) { tick in
                Rectangle().fill(SR.ink.opacity(0.08))
                    .frame(width: 1, height: lanesHeight)
                    .offset(x: lead + tick.x)
            }
        }
        .accessibilityHidden(true)
    }

    /// The hours, and "Now" at the end of them; under a finger, its time.
    private func hours(width: CGFloat, touched: Double?) -> some View {
        ZStack(alignment: .topLeading) {
            if let touched {
                hour(Self.clock(model.start + touched), at: CGFloat(touched / model.span) * width, width: width, colour: SR.ink)
            } else {
                ForEach(ticks(width: width).filter { $0.x < width - hourRoom * 0.9 }) { tick in
                    hour(String(format: "%02d:00", tick.id), at: tick.x, width: width, colour: SR.inkMuted)
                }
                hour("Now", at: width, width: width, colour: SR.inkSecondary)
            }
        }
        .frame(height: axisHeight)
        .accessibilityHidden(true)
    }

    private func hour(_ text: String, at x: CGFloat, width: CGFloat, colour: Color) -> some View {
        Text(text)
            .font(SR.Text.mono(12))
            .foregroundStyle(colour)
            .lineLimit(1)
            .fixedSize()
            .frame(width: hourRoom)
            // Never off either end of the lanes.
            .offset(x: lead + min(max(x - hourRoom / 2, -hourRoom * 0.1), width + Self.end - hourRoom))
    }

    private static func clock(_ t: Double) -> String {
        Date(timeIntervalSince1970: t).formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits))
    }
}

/// One person's line. Equatable, so a finger moving over the lanes repaints
/// only the words.
private struct FamilyDayLine: View, Equatable {
    let day: FamilyDayMath.Day
    let span: Double
    let maxKm: Double
    let colour: Color
    let behind: Color
    let end: CGFloat

    var body: some View {
        Canvas { context, size in
            let foot = size.height - 5, top: CGFloat = 4, width = size.width - end
            func point(_ sample: FamilyDayMath.Sample) -> CGPoint {
                CGPoint(x: CGFloat(sample.t / span) * width,
                        y: foot - CGFloat(FamilyDayMath.height(km: sample.km, maxKm: maxKm)) * (foot - top))
            }
            // Home, all day long, under everything.
            var ground = Path()
            ground.move(to: CGPoint(x: 0, y: foot))
            ground.addLine(to: CGPoint(x: width, y: foot))
            context.stroke(ground, with: .color(SR.ink.opacity(0.12)), style: StrokeStyle(lineWidth: 2, lineCap: .round))
            for gap in day.gaps {
                var unseen = Path()
                unseen.move(to: point(gap.from))
                unseen.addLine(to: point(gap.to))
                context.stroke(unseen, with: .color(colour.opacity(0.7)), style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [0.1, 5]))
            }
            for stretch in day.stretches {
                guard let first = stretch.first, let last = stretch.last else { continue }
                let line = Self.curve(stretch.map(point))
                var area = line
                area.addLine(to: CGPoint(x: point(last).x, y: foot))
                area.addLine(to: CGPoint(x: point(first).x, y: foot))
                area.closeSubpath()
                context.fill(area, with: .linearGradient(Gradient(colors: [colour.opacity(0.45), colour.opacity(0.06)]),
                                                         startPoint: CGPoint(x: 0, y: top), endPoint: CGPoint(x: 0, y: foot)))
                context.stroke(line, with: .color(colour), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            }
            // Where they are now, or were when last heard from.
            if let last = day.stretches.last?.last {
                let at = point(last)
                context.fill(Path(ellipseIn: CGRect(x: at.x - 6.5, y: at.y - 6.5, width: 13, height: 13)), with: .color(behind))
                context.fill(Path(ellipseIn: CGRect(x: at.x - 4.5, y: at.y - 4.5, width: 9, height: 9)), with: .color(colour))
            }
        }
    }

    private static func curve(_ points: [CGPoint]) -> Path {
        let slopes = FamilyDayMath.slopes(points.map { .init(x: Double($0.x), y: Double($0.y)) })
        var path = Path()
        for (i, p) in points.enumerated() {
            guard i > 0 else { path.move(to: p); continue }
            let a = points[i - 1], third = (p.x - a.x) / 3
            path.addCurve(to: p, control1: CGPoint(x: a.x + third, y: a.y + CGFloat(slopes[i - 1]) * third),
                          control2: CGPoint(x: p.x - third, y: p.y - CGFloat(slopes[i]) * third))
        }
        return path
    }
}

import SwiftUI

// The app's one shape, drawn (John, 2026-12-22, of Home: "i want the same
// design system approach to flow through"): a sentence at the top of a page,
// and one line running down through its stops. What each page says is decided
// in pure code (`LineModel.swift` and the page's own file); these views only
// draw it, so a stop on Chat or Health is the stop Home draws, to the point.
//
// The line itself is drawn one of two ways. A page whose rows are all there
// has one path, through where every mark really landed (`srLine`). A list or a
// transcript makes and drops its rows as it scrolls, so there each row draws
// its own length and they meet edge to edge (`LineSpan`).
//
// A feature's hue is drawn here as `onPage` or `mark`, never `base`, which is
// for filling and is too dim on a dark page. On a poster (`SRGround.swift`) a
// mark, a trend and the line all take the poster's own colours, and only what
// means something (late, done, the accent) keeps the one it was given.

// MARK: - The sentence

/// The top of a page in words, wrapping as one sentence.
struct SRLead: View {
    let sentence: LineSentence
    let identifier: String
    var size: CGFloat = 25

    var body: some View {
        words
            .lineSpacing(2)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityLabel(sentence.spoken)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier(identifier)
    }

    private var words: Text {
        sentence.runs.reduce(Text(verbatim: "")) { text, run in
            text + Text(verbatim: run.text.heldTogether)
                .font(SRType.rounded(size, run.weight == .plain ? .semibold : .heavy, .title2))
                .foregroundColor(Self.colour(run.weight))
        }
    }

    private static func colour(_ weight: LineSentence.Weight) -> Color {
        switch weight {
        case .plain: return SR.inkSecondary
        case .strong: return SR.ink
        case .good: return SR.good
        case .bad: return SR.error
        }
    }
}

// MARK: - A stop

/// Where a stop sits on the line, drawn.
enum SRStopMark {
    /// Something that is happening, or waiting.
    case dot(Color)
    /// Not today, or nothing to do.
    case ring(Color)
    /// A place that is always there: its own symbol on its own colour.
    case symbol(String, SR.Hue)
    /// A place in an order, on its feature's colour.
    case number(Int, SR.Hue)
    /// Today's rings, as far round as each has got.
    case goals([Double])
    /// Somebody's.
    case face(id: String, subject: String?, name: String, faces: FamilyFaces)
}

struct SRStopMarkView: View {
    let mark: SRStopMark
    @Environment(\.srPoster) private var poster

    var body: some View {
        // What a mark is cut out of: the page the line runs behind it on.
        let behind = poster?.ground ?? SR.paper
        switch mark {
        case .dot(let colour):
            Circle()
                .fill(poster?.drawn(colour) ?? colour)
                .overlay(Circle().stroke(behind, lineWidth: 2.5))
                .frame(width: 18, height: 18)
                .accessibilityHidden(true)
        case .ring(let colour):
            Circle()
                .fill(behind)
                .overlay(Circle().strokeBorder(poster?.drawn(colour) ?? colour, lineWidth: 4))
                .frame(width: 18, height: 18)
                .accessibilityHidden(true)
        case .symbol(let name, let hue):
            SRSymbolMark(symbol: name, hue: hue)
                .overlay(Circle().stroke(behind, lineWidth: 1.5))
        case .number(let place, let hue):
            SRSymbolMark(symbol: "", hue: hue, number: place)
                .overlay(Circle().stroke(behind, lineWidth: 1.5))
        case .goals(let shares):
            SRGoalRings(shares: shares)
                .frame(width: 30, height: 30)
        case .face(let id, let subject, let name, let faces):
            FamilyFace(subject: subject, id: id, name: name, size: 28, faces: faces)
        }
    }
}

/// A symbol on a disc of its feature's colour, drawn on the page: a stop on
/// the line, or the mark beside a row.
struct SRSymbolMark: View {
    let symbol: String
    let hue: SR.Hue
    var size: CGFloat = 28
    var glyph: CGFloat = 13
    /// In place of the symbol.
    var number: Int? = nil
    @Environment(\.srPoster) private var poster

    var body: some View {
        sign
            .foregroundStyle(ink)
            .frame(width: size, height: size)
            .background { disc }
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var sign: some View {
        if let number {
            Text("\(number)")
                .font(SRType.rounded(glyph + 3, .heavy, .subheadline).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .padding(.horizontal, 3)
        } else {
            Image(systemName: symbol).font(.system(size: glyph, weight: .bold))
        }
    }

    /// The reader's own colour for this feature, on this poster.
    private var own: (mark: UInt32, onMark: UInt32)? {
        guard let poster, let picked = hue.own else { return nil }
        return poster.poster.own(picked)
    }

    private var ink: Color {
        guard let poster else { return hue.onMark }
        return own.map { SRRGB.color($0.onMark) } ?? poster.onMark
    }

    @ViewBuilder
    private var disc: some View {
        if let poster {
            Circle().fill(own.map { SRRGB.color($0.mark) } ?? poster.mark)
        } else {
            Circle().fill(hue.mark)
        }
    }
}

/// The house everybody is drawn round, on Home and on Family.
struct SRHouseMark: View {
    var symbol = "house.fill"
    let size: CGFloat
    /// The symbol's share of it.
    var glyph: CGFloat = 0.38
    var halo: CGFloat = 14
    @Environment(\.srPoster) private var poster

    var body: some View {
        let paint = SRPaint.current
        ZStack {
            if let poster {
                Circle().fill(poster.mark)
            } else {
                Circle()
                    .fill(paint.house)
                    .shadow(color: paint.houseHalo, radius: halo)
            }
            Image(systemName: symbol)
                .font(.system(size: size * glyph, weight: .bold))
                .foregroundStyle(poster?.onMark ?? paint.onHouse)
        }
        .frame(width: size, height: size)
    }
}

/// Today's rings small enough to be a mark: outermost first, as they nest.
struct SRGoalRings: View {
    let shares: [Double]
    @Environment(\.srPoster) private var poster

    /// Move, Exercise, Stand, wherever they are drawn on a page.
    static func tints(on poster: SRPosterInk?) -> [Color] {
        guard let poster else { return SRPaint.current.rings }
        let own = SR.Hue.move.own.map { SRRGB.color(poster.poster.own($0).mark) }
        return [own ?? poster.mark, poster.two, poster.three]
    }

    var body: some View {
        let tints = Self.tints(on: poster), behind = poster?.ground ?? SR.paper
        Canvas { context, size in
            context.fill(Path(ellipseIn: CGRect(origin: .zero, size: size)), with: .color(behind))
            for (index, share) in shares.prefix(3).enumerated() {
                let radius = min(size.width, size.height) / 2 - 2 - CGFloat(index) * 4.4
                let centre = CGPoint(x: size.width / 2, y: size.height / 2)
                let whole = Path(ellipseIn: CGRect(x: centre.x - radius, y: centre.y - radius, width: radius * 2, height: radius * 2))
                context.stroke(whole, with: .color(tints[index].opacity(0.22)), lineWidth: 3.2)
                guard share > 0.01 else { continue }
                var done = Path()
                done.addArc(center: centre, radius: radius, startAngle: .degrees(-90),
                            endAngle: .degrees(-90 + 360 * min(1, share)), clockwise: false)
                context.stroke(done, with: .color(tints[index]), style: StrokeStyle(lineWidth: 3.2, lineCap: .round))
            }
        }
        .accessibilityHidden(true)
    }
}

/// A stop's tiny picture, under its figure.
struct SRTrend: View {
    let trend: LineTrend
    let colour: Color
    @Environment(\.srPoster) private var poster

    var body: some View {
        let colour = poster?.drawn(self.colour) ?? self.colour, rings = SRGoalRings.tints(on: poster)
        Canvas { context, size in
            switch trend {
            case .days(let values):
                let points = LineTrend.points(values, in: size, inset: 2.5)
                guard let first = points.first, let last = points.last else { return }
                var path = Path()
                path.move(to: first)
                for point in points.dropFirst() { path.addLine(to: point) }
                context.stroke(path, with: .color(colour.opacity(0.55)), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
                context.fill(Path(ellipseIn: CGRect(x: last.x - 2.5, y: last.y - 2.5, width: 5, height: 5)), with: .color(colour))
            case .bars(let values):
                let bars = LineTrend.bars(values, in: size)
                for (index, bar) in bars.enumerated() {
                    context.fill(Path(roundedRect: bar, cornerRadius: 1.5), with: .color(index == bars.count - 1 ? colour : colour.opacity(0.4)))
                }
            case .goals(let shares):
                for (index, share) in shares.prefix(3).enumerated() {
                    let track = CGRect(x: 0, y: CGFloat(index) * 5.5, width: size.width, height: 3)
                    let tint = rings[index]
                    context.fill(Path(roundedRect: track, cornerRadius: 1.5), with: .color(tint.opacity(0.22)))
                    let done = CGRect(x: 0, y: track.minY, width: max(3, track.width * min(1, max(0, share))), height: 3)
                    context.fill(Path(roundedRect: done, cornerRadius: 1.5), with: .color(tint))
                }
            }
        }
        .frame(width: 56, height: 15)
        .accessibilityHidden(true)
    }
}

/// One stop, in the words and colours it is drawn with. A page keeps its own
/// pure model of what its stops are; this is only how one looks.
struct SRStop {
    let mark: SRStopMark
    let title: String
    /// A small symbol after the title: a pinned thread's pin.
    var badge: String? = nil
    var detail: String? = nil
    /// At the right: "16:32", "Late", "52 bpm".
    var figure: String? = nil
    var figureColour: Color = SR.ink
    var trend: LineTrend? = nil
    var trendColour: Color = SR.accent
    /// Lines the title and the detail may each run to.
    var titleLines = 1
    var detailLines = 1
    /// It is there to be read rather than glanced at, so its words have the
    /// whole width, under the title and the figure, and not a column beside it.
    var long = false
    /// Not today: the line runs to it dotted.
    var later = false
    /// The colour the line has turned by here; nil leaves it to the page's ramp.
    var tint: Color? = nil
}

enum SRLine {
    /// How far in from the edge the line runs.
    static let rail: CGFloat = 38
    /// Where the words beside it start.
    static let words: CGFloat = rail + 28
    /// The page's right-hand edge.
    static let trailing: CGFloat = 24
}

/// A stop, drawn: its mark on the line, what it is, a word more, and a figure
/// with its trend. Not a button: the page wraps it in whatever a tap does, in
/// the `.plain` style, because a press style that shrinks the row pulls its
/// mark off the line.
struct SRStopRow: View {
    let stop: SRStop
    var span: LineSpan? = nil
    var ramp: [Color] = []
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.srPoster) private var poster

    private var large: Bool { typeSize.isAccessibilitySize }

    var body: some View {
        SRLineRow(mark: stop.mark, later: stop.later, tint: stop.tint, span: span, ramp: ramp, alignment: stop.long ? .top : .center) {
            if stop.long, !large { read } else { glanced }
        }
    }

    private var glanced: some View {
        HStack(spacing: 13) {
            VStack(alignment: .leading, spacing: 1) {
                SRStopWords(title: stop.title, badge: stop.badge, detail: stop.detail,
                            titleLines: stop.titleLines, detailLines: stop.detailLines)
                // No room beside the title at the largest sizes: under it.
                if large { figure }
            }
            Spacer(minLength: 0)
            if !large, stop.figure != nil || stop.trend != nil { ending }
        }
    }

    /// The title and the figure on one line, and everything there is to say
    /// about them under both.
    private var read: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 13) {
                SRStopWords(title: stop.title, badge: stop.badge, titleLines: stop.titleLines)
                Spacer(minLength: 0)
                if stop.figure != nil || stop.trend != nil { ending }
            }
            if let detail = stop.detail {
                SRStopDetail(text: detail, lines: stop.detailLines)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        // Beside its mark, not over it, with air before the next.
        .padding(.top, 4)
        .padding(.bottom, 10)
    }

    private var ending: some View {
        VStack(alignment: .trailing, spacing: 4) {
            figure
            if let trend = stop.trend { SRTrend(trend: trend, colour: stop.trendColour) }
        }
        .layoutPriority(1)
    }

    /// A figure is type: on a poster it is late, or done, or it is ink.
    private var figureColour: Color {
        poster == nil || SRPaint.current.means(stop.figureColour) ? stop.figureColour : SR.ink
    }

    @ViewBuilder
    private var figure: some View {
        if let text = stop.figure {
            Text(text)
                .font(SRType.rounded(18, .heavy, .headline).monospacedDigit())
                .foregroundStyle(figureColour)
                .lineLimit(1)
                .fixedSize()
        }
    }
}

/// A stop's words: what it is, and a line more. Its own view for the rows with
/// something other than a figure at the end (faces, a countdown, a chart).
struct SRStopWords: View {
    let title: String
    var badge: String? = nil
    var detail: String? = nil
    var titleLines = 1
    var detailLines = 1
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let large = typeSize.isAccessibilitySize
        VStack(alignment: .leading, spacing: 1) {
            heading
                .font(SRType.rounded(17, .bold, .headline))
                .foregroundStyle(SR.ink)
                .lineLimit(large ? max(3, titleLines) : titleLines)
            if let detail { SRStopDetail(text: detail, lines: detailLines) }
        }
        .multilineTextAlignment(.leading)
    }

    private var heading: Text {
        guard let badge else { return Text(verbatim: title) }
        return Text(verbatim: title + " ")
            + Text(Image(systemName: badge)).font(SR.Text.secondary(12)).foregroundColor(SR.inkMuted)
    }
}

/// The line more, or the few of them.
struct SRStopDetail: View {
    let text: String
    var lines = 1
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Text(text.heldTogether)
            .font(SR.Text.secondary(14))
            .foregroundStyle(SR.inkSecondary)
            .lineLimit(most)
            .multilineTextAlignment(.leading)
            .accessibilityLabel(text)
    }

    /// The largest type is for reading, and a stop with more to say than a line
    /// says all of it there.
    private var most: Int? {
        guard typeSize.isAccessibilitySize else { return lines }
        return lines > 1 ? nil : 3
    }
}

/// An answer under a sentence or a stop: "See the alert", "Join". `icon`: a
/// small symbol before it, for the one that asks for Face ID.
struct SRAnswer: View {
    let title: String
    var icon: String? = nil
    var ink: Color = SR.ink
    var fill: Color = SR.surface
    var busy = false

    var body: some View {
        HStack(spacing: 7) {
            if let icon { Image(systemName: icon).font(.system(size: 14, weight: .semibold)).accessibilityHidden(true) }
            Text(title).font(SR.Text.title(16))
        }
        .foregroundStyle(ink)
        .lineLimit(1)
        .opacity(busy ? 0 : 1)
        .overlay { if busy { ProgressView().controlSize(.small).tint(ink) } }
        .padding(.horizontal, 20)
        .frame(minHeight: SR.tapTarget)
        .background(Capsule().fill(fill))
        .contentShape(Capsule())
    }
}

/// Anything beside the line: a mark, and `content` where a stop's words go.
struct SRLineRow<Content: View>: View {
    let mark: SRStopMark?
    var later = false
    var tint: Color? = nil
    /// Set where rows draw their own length of the line.
    var span: LineSpan? = nil
    var ramp: [Color] = []
    var alignment: VerticalAlignment = .center
    @ViewBuilder let content: Content
    @ScaledMetric(relativeTo: .headline) private var height: CGFloat = 60

    var body: some View {
        HStack(alignment: alignment, spacing: 13) {
            Group {
                if let mark { SRStopMarkView(mark: mark) } else { Color.clear }
            }
            .frame(width: 30, height: 30)
            .anchorPreference(key: SRLineAnchors.self, value: .center) { anchor in
                mark == nil ? [] : [.init(anchor: anchor, later: later, tint: tint)]
            }
            content
        }
        .padding(.leading, SRLine.rail - 15)
        .padding(.trailing, SRLine.trailing)
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, minHeight: mark == nil ? nil : height, alignment: .leading)
        .transformAnchorPreference(key: SRLineAnchors.self, value: .top) { points, top in
            for index in points.indices { points[index].top = top }
        }
        .modifier(SRSpanBehind(span: span, ramp: ramp))
        .contentShape(Rectangle())
    }
}

/// A few quiet words between two stretches of the line: what is under them.
struct SRLineHeading: View {
    let text: String
    var span: LineSpan? = nil
    var ramp: [Color] = []

    var body: some View {
        Text(text.heldTogether)
            .font(SR.Text.label(13))
            .foregroundStyle(SR.inkMuted)
            .anchorPreference(key: SRLineAnchors.self, value: .top) { [.init(anchor: $0, heading: true)] }
            .padding(.leading, SRLine.words)
            .padding(.trailing, SRLine.trailing)
            .padding(.top, 18)
            .padding(.bottom, 2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .modifier(SRSpanBehind(span: span, ramp: ramp))
            .accessibilityLabel(text)
            .accessibilityAddTraits(.isHeader)
    }
}

// MARK: - The line, one path

/// Where the line starts and where each stop's mark landed, top to bottom.
struct SRLineAnchors: PreferenceKey {
    struct Point {
        let anchor: Anchor<CGPoint>
        var later = false
        /// What the line leaves from: the house on Home, the rings on Health.
        var start = false
        var tint: Color? = nil
        /// The top of this stop's row, where its words may begin.
        var top: Anchor<CGPoint>? = nil
        /// Not a stop: the top left of a section painted as a poster.
        var poster: SRPosterInk? = nil
        /// Not a stop: the middle of what the page is drawn round, and lit from.
        var lamp = false
        /// Not a stop: the top of a heading, whose words the line keeps clear
        /// of on its way over to the first stop under it.
        var heading = false
    }

    static let defaultValue: [Point] = []

    static func reduce(value: inout [Point], nextValue: () -> [Point]) { value += nextValue() }
}

extension View {
    /// One line behind this page, through every mark on it; and behind that,
    /// what the page stands on that has to scroll with it: its light, or its
    /// posters.
    ///
    /// `ramp` is the page's own colours, for a look whose line has none.
    /// `urgent` starts it in red in any look.
    func srLine(_ ramp: [Color], urgent: Bool = false) -> some View {
        backgroundPreferenceValue(SRLineAnchors.self) { anchors in
            SRLineBehind(anchors: anchors, ramp: ramp, urgent: urgent)
        }
    }

    /// The line leaves from here.
    func srLineStart(_ from: Anchor<CGPoint>.Source = .center) -> some View {
        anchorPreference(key: SRLineAnchors.self, value: from) { [.init(anchor: $0, start: true)] }
    }

    /// The page is drawn round this, and its light sits behind it.
    func srLampHere() -> some View {
        transformAnchorPreference(key: SRLineAnchors.self, value: .center) { points, centre in
            points.append(.init(anchor: centre, lamp: true))
        }
    }
}

private struct SRLineBehind: View {
    let anchors: [SRLineAnchors.Point]
    let ramp: [Color]
    let urgent: Bool
    @Environment(\.srPage) private var page
    /// Set when the whole line is on one poster, as Games' and More's are.
    @Environment(\.srPoster) private var poster

    var body: some View {
        GeometryReader { geo in
            let pieces = SRPosterWall.pieces(anchors, in: geo)
            let turns: [SRThread.Turn] = pieces.isEmpty ? poster.map { [SRThread.Turn(from: 0, colour: $0.line)] } ?? []
                : pieces.map { SRThread.Turn(from: $0.top, colour: $0.ink.line) }
            ZStack(alignment: .topLeading) {
                if !pieces.isEmpty {
                    SRPosterWall(pieces: pieces, size: geo.size)
                } else if let page, page.hasCentre {
                    // Nothing to be drawn round today (nobody to put in an
                    // orbit): from the corner, as any other page is lit.
                    let lamp = anchors.first(where: \.lamp)
                    SRLampLight(page: page, heart: lamp != nil)
                        .position(lamp.map { geo[$0.anchor] } ?? CGPoint(x: 120, y: 30))
                }
                SRThread(points: stops(in: geo), ramp: colours, turns: turns)
            }
        }
    }

    private var colours: [Color] {
        var colours = SRPaint.current.thread ?? ramp
        if urgent, !colours.isEmpty { colours[0] = SR.error }
        return colours
    }

    private func stops(in geo: GeometryProxy) -> [SRThread.Point] {
        var points = anchors.filter { $0.poster == nil && !$0.lamp && !$0.heading }.map { point in
            SRThread.Point(at: geo[point.anchor], later: point.later, start: point.start, tint: point.tint, top: point.top.map { geo[$0].y })
        }
        if let start = points.first(where: \.start)?.at.y, let first = points.firstIndex(where: { !$0.start }) {
            let over = anchors.filter(\.heading).map { geo[$0.anchor].y }.filter { $0 > start && $0 < points[first].at.y }
            if let top = over.min() { points[first].top = min(points[first].top ?? top, top) }
        }
        return points
    }
}

/// The posters behind a page, edge to edge. Each runs from the top of its own
/// section to the foot of the page with the next painted over it, so there is
/// never a hairline between two; the first runs on up and the last on down,
/// further than a page can be pulled.
struct SRPosterWall: View {
    struct Piece {
        let top: CGFloat
        let ink: SRPosterInk
    }

    static func pieces(_ anchors: [SRLineAnchors.Point], in geo: GeometryProxy) -> [Piece] {
        anchors.compactMap { point in point.poster.map { Piece(top: geo[point.anchor].y, ink: $0) } }
            .sorted { $0.top < $1.top }
    }

    let pieces: [Piece]
    let size: CGSize
    private static let beyond: CGFloat = 1_500

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(Array(pieces.enumerated()), id: \.offset) { index, piece in
                let top = index == 0 ? -Self.beyond : piece.top
                Rectangle()
                    .fill(piece.ink.ground)
                    .frame(width: size.width, height: max(0, size.height + Self.beyond - top))
                    .offset(y: top)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The line itself: out of where it starts, over to the edge, and down through
/// every stop; dotted on the way to anything that is not today. Behind
/// everything, still, and one line, drawn in lengths (`LineCut`).
struct SRThread: View {
    struct Point: Equatable {
        let at: CGPoint
        let later: Bool
        let start: Bool
        let tint: Color?
        /// The top of its row; nil for a mark with no row of its own.
        var top: CGFloat? = nil
    }

    /// Where the line changes colour all at once: from this far down.
    struct Turn: Equatable {
        let from: CGFloat
        let colour: Color
    }

    let points: [Point]
    /// Its colours from the start to the last stop that has none of its own;
    /// from there down it turns each stop's as it passes.
    let ramp: [Color]
    /// On posters it has one colour to each instead, and turns where they meet,
    /// so it can always be seen.
    var turns: [Turn] = []

    static let width: CGFloat = 3.5

    var body: some View {
        let stops = points.filter { !$0.start }
        let from = points.first(where: \.start)?.at
        ZStack(alignment: .topLeading) {
            ForEach(Array(LineCut.pieces(from: from, stops: stops.map(\.at)).enumerated()), id: \.offset) { _, piece in
                Canvas { context, _ in
                    context.translateBy(x: -piece.minX, y: -piece.minY)
                    draw(from, stops, in: context)
                }
                .frame(width: piece.width, height: piece.height)
                .offset(x: piece.minX, y: piece.minY)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// The whole of it, in the page's own measure.
    private func draw(_ from: CGPoint?, _ stops: [Point], in context: GraphicsContext) {
        guard let first = stops.first, let last = stops.last else { return }
        var path = Path()
        if let from {
            let curve = HomeOrbitLayout.fall(from: from, to: first.at, words: SRLine.words - Self.width,
                                             top: first.top ?? first.at.y - 30)
            path.move(to: from)
            path.addCurve(to: curve.end, control1: curve.control1, control2: curve.control2)
            path.addLine(to: first.at)
        } else {
            path.move(to: first.at)
        }
        var dots = Path()
        for (a, b) in zip(stops, stops.dropFirst()) {
            if b.later {
                dots.move(to: CGPoint(x: a.at.x, y: a.at.y + 20))
                dots.addLine(to: CGPoint(x: b.at.x, y: b.at.y - 14))
            } else {
                // On from something days away: pick the line up there.
                if a.later { path.move(to: a.at) }
                path.addLine(to: b.at)
            }
        }
        let top = from ?? first.at
        let end = CGPoint(x: top.x, y: max(last.at.y, top.y + 200))
        let along = turns.isEmpty ? colours(stops, top: top.y, end: end.y) : turned(top: top.y, end: end.y)
        let shading = GraphicsContext.Shading.linearGradient(Gradient(stops: along), startPoint: top, endPoint: end)
        context.stroke(path, with: shading, style: StrokeStyle(lineWidth: Self.width, lineCap: .round, lineJoin: .round))
        context.stroke(dots, with: turns.isEmpty ? .color(SR.Hue.trips.onPage) : shading,
                       style: StrokeStyle(lineWidth: Self.width, lineCap: .round, dash: [0.1, 9]))
    }

    private func turned(top: CGFloat, end: CGFloat) -> [Gradient.Stop] {
        func along(_ y: CGFloat) -> CGFloat { min(1, max(0, (y - top) / max(1, end - top))) }
        var all: [Gradient.Stop] = []
        for (index, turn) in turns.enumerated() {
            let next = index + 1 < turns.count ? turns[index + 1].from : end
            all.append(.init(color: turn.colour, location: index == 0 ? 0 : along(turn.from)))
            all.append(.init(color: turn.colour, location: along(next)))
        }
        return all
    }

    private func colours(_ stops: [Point], top: CGFloat, end: CGFloat) -> [Gradient.Stop] {
        let tall = max(1, end - top)
        let tinted = stops.filter { $0.tint != nil }
        // Nothing tinted: the ramp is the whole line.
        let rampEnd = tinted.isEmpty ? 1 : min(1, max(0.05, ((stops.last { $0.tint == nil }?.at.y ?? top) - top) / tall))
        let steps = max(1, ramp.count - 1)
        var all = ramp.enumerated().map { Gradient.Stop(color: $0.element, location: rampEnd * CGFloat($0.offset) / CGFloat(steps)) }
        for stop in tinted {
            guard let tint = stop.tint else { continue }
            all.append(.init(color: tint, location: min(1, max(all.last?.location ?? 0, (stop.at.y - top) / tall))))
        }
        return all
    }
}

// MARK: - The line, a row at a time

/// One row's own length of the line, behind it.
struct SRSpanBehind: ViewModifier {
    let span: LineSpan?
    let ramp: [Color]

    func body(content: Content) -> some View {
        if let span {
            content.backgroundPreferenceValue(SRLineAnchors.self) { anchors in
                GeometryReader { geo in
                    SRSpanLine(span: span, mark: anchors.first { !$0.heading }.map { geo[$0.anchor] }, ramp: ramp)
                }
            }
        } else {
            content
        }
    }
}

struct SRSpanLine: View {
    let span: LineSpan
    /// Where this row's mark is; nil for a row the line only passes.
    let mark: CGPoint?
    /// The colours of the whole line this is a length of: `ChatInk`'s, which
    /// are the look's own where it has them.
    let ramp: [Color]
    @Environment(\.srPoster) private var poster

    var body: some View {
        let ramp = poster.map { [$0.line, $0.line] } ?? self.ramp
        Canvas { context, size in
            let x = mark?.x ?? SRLine.rail, y = mark?.y ?? size.height / 2
            // Every row's share of one gradient: where two meet, both are the
            // same colour, however tall either is.
            let shading = GraphicsContext.Shading.linearGradient(
                Gradient(colors: ramp.isEmpty ? [SR.accent, SR.accent] : ramp),
                startPoint: CGPoint(x: x, y: -CGFloat(span.index) * size.height),
                endPoint: CGPoint(x: x, y: CGFloat(max(1, span.count) - span.index) * size.height)
            )
            var solid = Path(), dots = Path()
            // A row it only passes, dotted, is one run from edge to edge.
            let passing = mark == nil && span.above == .dotted && span.below == .dotted
            if passing {
                dots.move(to: CGPoint(x: x, y: 4.5))
                dots.addLine(to: CGPoint(x: x, y: max(4.5, size.height - 4.5)))
            }
            switch span.above {
            case .none: break
            case .solid:
                // A point past the middle: two lengths that only meet there
                // leave a hairline in a row with no mark over the join.
                solid.move(to: CGPoint(x: x, y: 0))
                solid.addLine(to: CGPoint(x: x, y: span.below == .solid ? y + 1 : y))
            case .dotted where passing: break
            case .dotted:
                // Half a gap in from the edge, as the row above starts its own.
                dots.move(to: CGPoint(x: x, y: 4.5))
                dots.addLine(to: CGPoint(x: x, y: max(4.5, y - 14)))
            }
            switch span.below {
            case .none: break
            case .solid:
                solid.move(to: CGPoint(x: x, y: y))
                solid.addLine(to: CGPoint(x: x, y: size.height))
            case .dotted where passing: break
            case .dotted:
                // From the foot up, so the gap across the join is one gap.
                dots.move(to: CGPoint(x: x, y: size.height - 4.5))
                dots.addLine(to: CGPoint(x: x, y: min(size.height - 4.5, y + 16)))
            }
            // Square ends: the row above and the row below carry on from them.
            context.stroke(solid, with: shading, style: StrokeStyle(lineWidth: SRThread.width, lineCap: .butt))
            context.stroke(dots, with: shading, style: StrokeStyle(lineWidth: SRThread.width, lineCap: .round, dash: [0.1, 9]))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

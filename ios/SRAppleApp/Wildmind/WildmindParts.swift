import SwiftUI

// What Wildmind's longer pages are built from: the app's one line, and the few
// things on it only these pages have.
//
// The kit draws a page's line as one picture the height of the page
// (`srLine`), or a row at a time (`LineSpan`). Stats, the inventions and an
// invention's page are several screens tall, so here each row carries its own
// length of the line as a plain strip, on the same rail at the same width, and
// they meet edge to edge.

// MARK: - The line

/// One row's length of the line. The line turns this row's colour on the way
/// down to its mark, and keeps it from there on.
struct WildmindRail: ViewModifier {
    /// The colour it comes in with; nil where the line begins at this mark.
    var before: Color?
    let colour: Color
    /// It goes on below.
    var after = true

    func body(content: Content) -> some View {
        content.backgroundPreferenceValue(SRLineAnchors.self) { anchors in
            GeometryReader { geo in
                // A row with no mark is one the line only passes.
                let mark = anchors.first.map { geo[$0.anchor].y }
                strip(mark: mark, height: geo.size.height)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    private func strip(mark: CGFloat?, height: CGFloat) -> some View {
        let turn = mark ?? (after ? 0 : height)
        return ZStack(alignment: .topLeading) {
            if let before {
                LinearGradient(colors: [before, colour], startPoint: .top, endPoint: .bottom)
                    .frame(width: SRThread.width, height: max(0, turn))
            }
            if after {
                colour
                    .frame(width: SRThread.width, height: max(0, height - turn))
                    .offset(y: turn)
            }
        }
        .frame(width: SRThread.width, height: max(0, height), alignment: .topLeading)
        .offset(x: SRLine.rail - SRThread.width / 2)
    }
}

extension View {
    func wildmindRail(from before: Color?, _ colour: Color, after: Bool = true) -> some View {
        modifier(WildmindRail(before: before, colour: colour, after: after))
    }
}

/// The line from the foot of a page's picture over to the rail, ending on the
/// rail at the foot of this view: the first row carries on from there.
struct WildmindFall: View {
    let colours: [Color]
    /// Where it leaves the picture, across a page this wide.
    var from: (CGFloat) -> CGFloat = { $0 / 2 }
    var height: CGFloat = 46

    var body: some View {
        Canvas { context, size in
            let start = CGPoint(x: from(size.width), y: 0)
            let end = CGPoint(x: SRLine.rail, y: size.height)
            var path = Path()
            path.move(to: start)
            path.addCurve(to: end, control1: CGPoint(x: start.x, y: size.height * 0.78), control2: CGPoint(x: end.x, y: size.height * 0.12))
            context.stroke(path, with: .linearGradient(Gradient(colors: colours), startPoint: start, endPoint: end),
                           style: StrokeStyle(lineWidth: SRThread.width, lineCap: .butt))
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Rows

/// A stop whose mark is one of their inventions: the kit's row, to the point,
/// with a picture where the symbol goes.
struct WildmindThingRow<Content: View>: View {
    let id: String
    var need: String? = nil
    var drawable = true
    var tint: Color? = nil
    var size: CGFloat = 42
    @ViewBuilder let content: Content
    @ScaledMetric(relativeTo: .headline) private var height: CGFloat = 60

    var body: some View {
        // The round is wider than the kit's mark and hangs over its place, so
        // the words stay where every other stop's are; past what that leaves
        // room for, they move over.
        HStack(alignment: .center, spacing: 13 + max(0, size - 46) / 2) {
            WildmindStill(id: id, need: need, drawable: drawable, size: size)
                .frame(width: 30, height: 30)
                .anchorPreference(key: SRLineAnchors.self, value: .center) { [.init(anchor: $0, tint: tint)] }
            content
        }
        .padding(.leading, SRLine.rail - 15)
        .padding(.trailing, SRLine.trailing)
        .padding(.vertical, 5)
        .frame(maxWidth: .infinity, minHeight: height, alignment: .leading)
        .transformAnchorPreference(key: SRLineAnchors.self, value: .top) { points, top in
            for index in points.indices { points[index].top = top }
        }
        .contentShape(Rectangle())
    }
}

/// One part of a long page: its symbol on the line, what it is, and whatever it
/// holds under that.
struct WildmindPart<Content: View>: View {
    let symbol: String
    let hue: SR.Hue
    let title: String
    var detail: String? = nil
    var figure: String? = nil
    @ViewBuilder let content: Content

    var body: some View {
        SRLineRow(mark: .symbol(symbol, hue), alignment: .top) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline, spacing: 13) {
                    SRStopWords(title: title, detail: detail, titleLines: 2, detailLines: 4)
                    Spacer(minLength: 0)
                    if let figure {
                        Text(figure)
                            .font(SRType.rounded(18, .heavy, .headline).monospacedDigit())
                            .foregroundStyle(SR.ink)
                            .fixedSize()
                    }
                }
                .padding(.top, 4)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                content
            }
        }
        .padding(.vertical, 8)
    }
}

/// Words under a part, as they are set on every one of these pages.
struct WildmindSays: View {
    let text: String
    var strong = false
    var quiet = false

    init(_ text: String, strong: Bool = false, quiet: Bool = false) {
        self.text = text
        self.strong = strong
        self.quiet = quiet
    }

    var body: some View {
        Text(text)
            .font(strong ? SR.Text.bodyMedium(16) : quiet ? SR.Text.secondary(14) : SR.Text.body(16))
            .foregroundStyle(strong ? SR.ink : quiet ? SR.inkMuted : SR.inkSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Somebody's own words, with a rule down the side in their colour.
struct WildmindQuote: View {
    let text: String
    let who: String?
    let name: String?

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            RoundedRectangle(cornerRadius: 1.5)
                .fill(WildmindTone.of(who: who))
                .frame(width: 3)
            VStack(alignment: .leading, spacing: 4) {
                Text("\u{201C}\(text)\u{201D}")
                    .font(SR.Text.body(16))
                    .italic()
                    .foregroundStyle(SR.ink)
                    .fixedSize(horizontal: false, vertical: true)
                if let name {
                    Text(name)
                        .font(SR.Text.label(13))
                        .foregroundStyle(SR.inkMuted)
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - The two of them

/// Whose mark it is: JKai's is filled and Wren's is open, so the two are never
/// told apart by their colours alone.
struct WildmindDot: View {
    let who: String
    var size: CGFloat = 9

    var body: some View {
        let colour = WildmindTone.of(who: who)
        Group {
            if who == WildmindWho.companion {
                Circle().strokeBorder(colour, lineWidth: size * 0.3)
            } else {
                Circle().fill(colour)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// A name after its mark.
struct WildmindName: View {
    let who: String
    let name: String

    var body: some View {
        HStack(spacing: 6) {
            WildmindDot(who: who)
            Text(name)
                .font(SR.Text.title(15))
                .foregroundStyle(SR.ink)
                .lineLimit(1)
        }
    }
}

/// The two of them on each measure, back to back from the middle: JKai to the
/// left and Wren to the right, as their rings are.
struct WildmindSides: View {
    let pairs: [WildmindLine.Pair]
    let names: (main: String, companion: String)
    /// Out of a whole (vitals), so what is missing is drawn as well.
    var whole = false
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .headline) private var figureWidth: CGFloat = 58

    var body: some View {
        let large = typeSize.isAccessibilitySize
        VStack(alignment: .leading, spacing: large ? 16 : 11) {
            if !large { head }
            ForEach(pairs) { pair in
                Group {
                    if large { stacked(pair) } else { row(pair) }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(pair.spoken(names))
            }
        }
    }

    private var head: some View {
        HStack {
            WildmindName(who: WildmindWho.main, name: names.main)
            Spacer(minLength: 8)
            WildmindName(who: WildmindWho.companion, name: names.companion)
        }
        .accessibilityHidden(true)
    }

    private func row(_ pair: WildmindLine.Pair) -> some View {
        VStack(spacing: 2) {
            Text(pair.label)
                .font(SR.Text.secondary(14))
                .foregroundStyle(SR.inkSecondary)
                .lineLimit(1)
                .frame(maxWidth: .infinity)
            HStack(spacing: 8) {
                figure(pair.main).frame(width: figureWidth, alignment: .leading)
                HStack(spacing: 2) {
                    WildmindBar(share: pair.main?.share, colour: SR.accent, whole: whole, leading: false)
                    WildmindBar(share: pair.companion?.share, colour: SR.accentInk, whole: whole, leading: true)
                }
                figure(pair.companion).frame(width: figureWidth, alignment: .trailing)
            }
        }
    }

    /// One under the other, once a figure is as wide as its bar.
    private func stacked(_ pair: WildmindLine.Pair) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(pair.label)
                .font(SR.Text.title(17))
                .foregroundStyle(SR.ink)
            one(WildmindWho.main, names.main, pair.main)
            one(WildmindWho.companion, names.companion, pair.companion)
        }
    }

    private func one(_ who: String, _ name: String, _ side: WildmindLine.Pair.Side?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                WildmindName(who: who, name: name)
                Spacer(minLength: 8)
                figure(side)
            }
            WildmindBar(share: side?.share, colour: WildmindTone.of(who: who), whole: whole, leading: true)
        }
    }

    private func figure(_ side: WildmindLine.Pair.Side?) -> some View {
        Text(side?.figure ?? "\u{2013}")
            .font(SRType.rounded(15, .heavy, .subheadline).monospacedDigit())
            .foregroundStyle(side.map { WildmindTone.ink($0.tone) } ?? SR.inkGhost)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }
}

/// One bar, from its flat end to its round one.
struct WildmindBar: View {
    /// 0…1; nil when nothing is known.
    let share: Double?
    let colour: Color
    /// Draw what it is a part of behind it.
    var whole = false
    /// It starts at the leading edge.
    var leading = true
    /// Only the outline: a figure nobody should lean on.
    var hollow = false
    var height: CGFloat = 12

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: leading ? .leading : .trailing) {
                if whole { shape.fill(colour.opacity(0.14)) }
                if let share, share > 0 {
                    let wide = max(3, geo.size.width * CGFloat(min(1, share)))
                    Group {
                        if hollow {
                            shape.strokeBorder(colour, lineWidth: 1.5)
                        } else {
                            shape.fill(colour)
                        }
                    }
                    .frame(width: wide)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: leading ? .leading : .trailing)
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }

    private var shape: UnevenRoundedRectangle {
        let round: CGFloat = 4
        return leading
            ? UnevenRoundedRectangle(topLeadingRadius: 0, bottomLeadingRadius: 0, bottomTrailingRadius: round, topTrailingRadius: round, style: .continuous)
            : UnevenRoundedRectangle(topLeadingRadius: round, bottomLeadingRadius: round, bottomTrailingRadius: 0, topTrailingRadius: 0, style: .continuous)
    }
}

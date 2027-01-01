import SwiftUI

// The phone's one shape, at the size of a wrist: a line down the edge through
// its stops, solid where things have happened and dotted where they haven't
// (`Design/SRLine.swift` there). And the coach's other voice, the poster: one
// word as wide as the screen on a flat colour (`Health/Coach/Bill.swift`).

// MARK: - A stop on the line

enum WatchMark {
    /// A place that is always there.
    case symbol(String, Color)
    /// Something that happened.
    case dot(Color)
    /// Not yet.
    case ring(Color)
}

struct WatchMarkView: View {
    let mark: WatchMark
    /// What the line behind it runs on.
    var behind: Color = WatchInk.ground

    var body: some View {
        switch mark {
        case .symbol(let name, let colour):
            Image(systemName: name)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(behind)
                .frame(width: 25, height: 25)
                .background(Circle().fill(colour))
                .overlay(Circle().stroke(behind, lineWidth: 1.5))
        case .dot(let colour):
            Circle().fill(colour).frame(width: 13, height: 13).background(Circle().fill(behind).padding(-2))
        case .ring(let colour):
            Circle().fill(behind).overlay(Circle().strokeBorder(colour, lineWidth: 3)).frame(width: 13, height: 13)
        }
    }
}

/// A row beside the line. Each draws its own length of it, from its top edge to
/// its foot, so a list of them with nothing between is one line.
struct WatchLineRow<Content: View>: View {
    enum Length { case none, solid, dotted }

    static var rail: CGFloat { 14 }

    let mark: WatchMark
    var above: Length = .solid
    var below: Length = .solid
    var tintAbove: Color = WatchInk.accent
    var tintBelow: Color = WatchInk.accent
    var behind: Color = WatchInk.ground
    var tall: CGFloat = 42
    @ViewBuilder let content: Content

    var body: some View {
        content
            .frame(maxWidth: .infinity, minHeight: tall, alignment: .leading)
            .padding(.leading, Self.rail * 2 + 7)
            .background(alignment: .leading) {
                ZStack {
                    Canvas { context, size in
                        let x = size.width / 2, y = size.height / 2
                        draw(above, from: 0, to: y, x: x, tint: tintAbove, edge: 0, in: context)
                        draw(below, from: y, to: size.height, x: x, tint: tintBelow, edge: size.height, in: context)
                    }
                    WatchMarkView(mark: mark, behind: behind)
                }
                .frame(width: Self.rail * 2)
                .accessibilityHidden(true)
            }
    }

    private func draw(_ length: Length, from: CGFloat, to: CGFloat, x: CGFloat, tint: Color, edge: CGFloat, in context: GraphicsContext) {
        var path = Path()
        switch length {
        case .none: return
        case .solid:
            path.move(to: CGPoint(x: x, y: from))
            path.addLine(to: CGPoint(x: x, y: to))
            context.stroke(path, with: .color(tint), lineWidth: 3.5)
        case .dotted:
            // Half a gap in from the edge, so that across the join it's one gap.
            let out = edge == 0
            path.move(to: CGPoint(x: x, y: out ? 4 : edge - 4))
            path.addLine(to: CGPoint(x: x, y: out ? max(4, to - 13) : min(edge - 4, from + 13)))
            context.stroke(path, with: .color(tint), style: StrokeStyle(lineWidth: 3.5, lineCap: .round, dash: [0.1, 8]))
        }
    }
}

/// What a stop says: what it is, a word more, and its figure at the right.
struct WatchStopWords: View {
    let title: String
    var detail: String?
    var figure: String?
    var unit: String?
    var ink: Color = WatchInk.cream
    var strong = false

    var body: some View {
        HStack(alignment: .center, spacing: 6) {
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.system(strong ? .body : .subheadline, design: .rounded, weight: .bold)).foregroundStyle(ink)
                if let detail {
                    // With no room for both, the first of them, and not half of the second.
                    ViewThatFits(in: .horizontal) {
                        Text(detail)
                        Text(detail.components(separatedBy: " · ").first ?? detail)
                    }
                    .font(.system(.caption2, design: .rounded, weight: .medium))
                    .foregroundStyle(ink.opacity(0.62))
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            Spacer(minLength: 0)
            if let figure {
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text(figure).font(.system(strong ? .title3 : .body, design: .rounded, weight: .heavy).monospacedDigit()).foregroundStyle(ink)
                    if let unit { Text(unit).font(.system(.caption2, design: .rounded, weight: .semibold)).foregroundStyle(ink.opacity(0.62)) }
                }
                .lineLimit(1)
                .fixedSize()
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Out of something round and over to the edge, where the line goes down.
struct WatchLineFall: View {
    /// The middle of what it leaves.
    let from: CGFloat
    var tint: Color = WatchInk.accent
    var tall: CGFloat = 20

    var body: some View {
        Canvas { context, size in
            var path = Path()
            path.move(to: CGPoint(x: from, y: 0))
            path.addCurve(to: CGPoint(x: 14, y: size.height), control1: CGPoint(x: from, y: size.height * 0.75), control2: CGPoint(x: 14, y: size.height * 0.2))
            context.stroke(path, with: .color(tint), lineWidth: 3.5)
        }
        .frame(height: tall)
        .accessibilityHidden(true)
    }
}

// MARK: - The poster

/// The coach's posters, the same in every palette, as they are on the phone.
enum WatchPoster: String {
    case ink, orange, petrol, pale, olive, sky, cream

    init(_ name: String?) { self = name.flatMap(WatchPoster.init(rawValue:)) ?? .petrol }

    private var hexes: (ground: UInt32, words: UInt32) {
        switch self {
        case .ink: return (0x1A1008, 0xF4EEE4)
        case .orange: return (0xE98639, 0x1A1008)
        case .petrol: return (0x075B67, 0xF4EEE4)
        case .pale: return (0x7DB8C2, 0x1A1008)
        case .olive: return (0x45532F, 0xF4EEE4)
        case .sky: return (0x0D2B2C, 0xF4EEE4)
        case .cream: return (0xEDE4D4, 0x1A1008)
        }
    }

    /// For the whole screen. The time of day is white, whatever it's over.
    var full: WatchPoster { self == .cream ? .ink : self }

    var ground: Color { WatchInk.hex(hexes.ground) }
    var words: Color { WatchInk.hex(hexes.words) }
}

/// A word or two across the whole width, whatever their length.
struct WatchWord: View {
    let text: String
    var size: CGFloat = 92
    /// A word to a line, where there's the height for it.
    var stacked = true

    var body: some View {
        let lines = stacked ? text.split(separator: " ").map(String.init) : [text]
        VStack(alignment: .leading, spacing: -size * 0.12) {
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                Text(line.uppercased())
                    .font(.system(size: lines.count > 2 ? size * 0.6 : lines.count > 1 ? size * 0.78 : size, weight: .black, design: .rounded))
                    .tracking(-size * 0.03)
                    .lineLimit(1)
                    .minimumScaleFactor(0.2)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
    }
}

/// A button as the coach draws them: a flat block, or the outline of one.
struct WatchBlock: ButtonStyle {
    let ink: Color
    let ground: Color
    var filled = true
    var tall: CGFloat = 44
    /// Most are the size of what's around them.
    var size: CGFloat?

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(size.map { .system(size: $0, weight: .black, design: .rounded) } ?? .system(.body, design: .rounded, weight: .heavy))
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .foregroundStyle(filled ? ground : ink)
            .frame(maxWidth: .infinity, minHeight: tall)
            .background(RoundedRectangle(cornerRadius: 10).fill(filled ? ink : .clear))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(ink, lineWidth: filled ? 0 : 2))
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

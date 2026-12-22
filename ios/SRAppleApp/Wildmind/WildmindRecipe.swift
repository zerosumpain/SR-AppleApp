import SwiftUI

// How an invention is made, drawn in the page's own line.
//
// Each material runs into the line from the side in its own colour, as a stream
// runs into a river; the work is the stops it passes; the thing stands where
// they end; and what it does runs out of it again on the other side. It is the
// whole of the thing in one look: this, worked on like this, gives that, and
// that is what it is good for.
//
// The materials, the steps and what it does are the valley's own record of it
// (`WildmindThings.materials`, `.steps`); nothing is drawn that is not there.

struct WildmindRecipe: View {
    let x: WildmindExplained
    let hue: SR.Hue
    /// The page ends here.
    let last: Bool

    private var line: Color { WildmindTone.drawn(hue) }

    var body: some View {
        let recipe = x.recipe
        let materials = WildmindThings.materials(recipe)
        let steps = WildmindThings.steps(recipe)
        VStack(alignment: .leading, spacing: 0) {
            ForEach(materials) { WildmindMaterialRow(material: $0, line: line) }
            ForEach(steps) { step($0) }
            if recipe == nil, let summary = x.summary {
                SRLineRow(mark: .symbol("hammer.fill", hue)) {
                    WildmindSays(summary.uppercasedFirst)
                    Spacer(minLength: 0)
                }
                .wildmindRail(from: line, line)
            }
            thing
            ForEach(Array(x.does.enumerated()), id: \.offset) { index, does in
                WildmindEffectRow(text: does, line: line, last: last && index == x.does.count - 1)
            }
        }
    }

    // MARK: The work

    @ViewBuilder
    private func step(_ step: WildmindThings.Step) -> some View {
        if let thing = step.thing, thing.invented {
            NavigationLink(value: WildmindPage.invention(thing.id)) { row(step) }
                .buttonStyle(.plain)
                .wildmindRail(from: line, line)
                .accessibilityHint("Opens \(thing.name)")
        } else {
            row(step)
                .wildmindRail(from: line, line)
                .accessibilityElement(children: .combine)
        }
    }

    private func row(_ step: WildmindThings.Step) -> some View {
        SRLineRow(mark: .symbol(step.symbol, hue)) {
            Text(step.text)
                .font(SR.Text.body(16))
                .foregroundStyle(SR.ink)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if let thing = step.thing, thing.invented {
                WildmindStill(id: thing.id, need: WildmindFeeds.entry(thing.id)?.solves, size: 40)
            }
        }
    }

    // MARK: The thing

    private var thing: some View {
        WildmindThingRow(id: x.id, need: x.need?.key, drawable: x.picture, size: 60) {
            VStack(alignment: .leading, spacing: 1) {
                Text(x.name)
                    .font(SRType.rounded(19, .heavy, .title3))
                    .foregroundStyle(SR.ink)
                    .fixedSize(horizontal: false, vertical: true)
                if let under {
                    Text(under)
                        .font(SR.Text.secondary(14))
                        .foregroundStyle(SR.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 8)
        .wildmindRail(from: line, line, after: !(last && x.does.isEmpty))
        .accessibilityElement(children: .combine)
    }

    /// "4 at a time. What it does:". A page with no recipe has already said
    /// what this part of it is.
    private var under: String? {
        let headed = x.recipe != nil || x.summary != nil
        let words = [WildmindThings.yields(x.recipe), headed && !x.does.isEmpty ? "What it does:" : nil].compactMap { $0 }
        return words.isEmpty ? nil : words.joined(separator: ". ")
    }
}

/// One material, with its stream running into the line.
private struct WildmindMaterialRow: View {
    let material: WildmindThings.Material
    let line: Color

    private static let round: CGFloat = 38
    private var hue: SR.Hue { WildmindTone.family(material.family) }

    var body: some View {
        if let id = material.link {
            NavigationLink(value: WildmindPage.invention(id)) { row }
                .buttonStyle(.plain)
                .wildmindRail(from: line, line)
                .accessibilityLabel(spoken)
                .accessibilityHint("One of their own. Opens it")
                .accessibilityIdentifier("wildmind-material-\(id)")
        } else {
            row
                .wildmindRail(from: line, line)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spoken)
        }
    }

    private var spoken: String { "\(material.amount) \(material.name.midSentence)" }

    private var row: some View {
        HStack(spacing: 12) {
            Group {
                if let id = material.link {
                    WildmindStill(id: id, need: WildmindFeeds.entry(id)?.solves, size: Self.round)
                } else {
                    Image(systemName: material.family.symbol)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(hue.onFill)
                        .frame(width: Self.round, height: Self.round)
                        .background { Circle().fill(hue.gradient) }
                        .overlay { Circle().stroke(SR.paper, lineWidth: 1.5) }
                }
            }
            Text(material.name)
                .font(SR.Text.bodyMedium(16))
                .foregroundStyle(SR.ink)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Text(material.amount)
                .font(SRType.rounded(18, .heavy, .headline).monospacedDigit())
                .foregroundStyle(SR.ink)
        }
        .padding(.leading, SRLine.words + 6)
        .padding(.trailing, SRLine.trailing)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
        .background { WildmindStream(from: tint, to: line, start: SRLine.words + 6 + Self.round / 2, into: true) }
        .contentShape(Rectangle())
    }

    private var tint: Color {
        guard let id = material.link else { return WildmindTone.drawn(hue) }
        return WildmindTone.drawn(WildmindTone.need(WildmindFeeds.entry(id)?.solves))
    }
}

/// One thing it does, running out of the line.
private struct WildmindEffectRow: View {
    let text: String
    let line: Color
    let last: Bool

    private static let start: CGFloat = SRLine.words + 4

    var body: some View {
        Text(text)
            .font(SR.Text.bodyMedium(16))
            .foregroundStyle(SR.ink)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.leading, Self.start + 14)
            .padding(.trailing, SRLine.trailing)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            .background { WildmindStream(from: line, to: line, start: Self.start, into: false) }
            .modifier(WildmindRailUnless(ends: last, line: line))
    }
}

/// The last thing on a page runs out of the line, and the line ends there: the
/// stream is what is left of it.
private struct WildmindRailUnless: ViewModifier {
    let ends: Bool
    let line: Color

    func body(content: Content) -> some View {
        if ends { content } else { content.wildmindRail(from: line, line) }
    }
}

/// A stream between the line and something beside it: into the line, going down
/// with it, or out of it, with a head on it to say which way it runs.
private struct WildmindStream: View {
    let from: Color
    let to: Color
    /// How far across the thing beside the line is.
    let start: CGFloat
    let into: Bool

    var body: some View {
        Canvas { context, size in
            let rail = SRLine.rail, middle = size.height / 2
            let beside = CGPoint(x: start, y: middle)
            let on = CGPoint(x: rail, y: into ? size.height : 0)
            var path = Path()
            path.move(to: beside)
            if into {
                let near = CGPoint(x: rail + 24, y: middle)
                path.addLine(to: near)
                path.addCurve(to: on, control1: CGPoint(x: rail + 7, y: middle), control2: CGPoint(x: rail, y: middle + (size.height - middle) * 0.35))
            } else {
                let near = CGPoint(x: rail + 20, y: middle)
                path.addLine(to: near)
                path.addCurve(to: on, control1: CGPoint(x: rail + 5, y: middle), control2: CGPoint(x: rail, y: middle * 0.62))
            }
            context.stroke(path, with: .linearGradient(Gradient(colors: [from, to]), startPoint: beside, endPoint: on),
                           style: StrokeStyle(lineWidth: SRThread.width, lineCap: .round, lineJoin: .round))
            guard !into else { return }
            var head = Path()
            head.move(to: CGPoint(x: beside.x - 5, y: middle - 5.5))
            head.addLine(to: CGPoint(x: beside.x + 1, y: middle))
            head.addLine(to: CGPoint(x: beside.x - 5, y: middle + 5.5))
            context.stroke(head, with: .color(from), style: StrokeStyle(lineWidth: SRThread.width, lineCap: .round, lineJoin: .round))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

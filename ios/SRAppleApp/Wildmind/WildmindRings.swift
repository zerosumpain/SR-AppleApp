import SwiftUI

/// The picture the Wildmind page's line leaves from: the two of them side by
/// side, each a ring of six readings with how they are in the middle.
///
/// A stretch of the ring is one reading, as full as it is out of 100, and turns
/// amber and then red in the valley's own bands (under 35, under 15). They
/// stand next to each other so the question the page is opened with, "are they
/// all right", is answered before a word is read; the figures are on Stats.
struct WildmindRings: View {
    let main: WildmindDigest.Person?
    let companion: WildmindDigest.Person?
    let names: (main: String, companion: String)

    var body: some View {
        HStack(spacing: 0) {
            WildmindRing(who: WildmindWho.main, name: names.main, person: main)
                .srLineStart(.bottom)
            // They share the valley: one line runs through both.
            LinearGradient(colors: [WildmindRing.tint(WildmindWho.main, main), WildmindRing.tint(WildmindWho.companion, companion)],
                           startPoint: .leading, endPoint: .trailing)
                .frame(width: 36, height: SRThread.width)
                .clipShape(Capsule())
                // Into the space between two stretches of each ring.
                .padding(.horizontal, -7)
            WildmindRing(who: WildmindWho.companion, name: names.companion, person: companion)
        }
        .frame(maxWidth: 372)
        .padding(.horizontal, SRLine.trailing - 4)
        .frame(maxWidth: .infinity)
    }
}

struct WildmindRing: View {
    let who: String
    let name: String
    /// Nil until the valley has said, and from one that does not say.
    let person: WildmindDigest.Person?

    private static let readings: [(key: String, symbol: String)] = [
        ("health", "heart.fill"), ("satiety", "fork.knife"), ("hydration", "drop.fill"),
        ("energy", "bolt.fill"), ("warmth", "thermometer.medium"), ("morale", "face.smiling"),
    ]
    private static let width: CGFloat = 10

    /// Their own colour; grey for the dead.
    static func tint(_ who: String, _ person: WildmindDigest.Person?) -> Color {
        person?.alive == false ? SR.inkGhost : WildmindTone.of(who: who)
    }

    var body: some View {
        ZStack {
            Canvas { context, size in draw(context, size) }
            VStack(spacing: 1) {
                Text(name)
                    .font(SRType.rounded(20, .heavy, .title3))
                    .foregroundStyle(SR.ink)
                    .lineLimit(1)
                if let person {
                    let worst = WildmindLine.lows(person).first
                    Text(WildmindLine.state(person))
                        .font(SR.Text.label(13))
                        .foregroundStyle(!person.alive || worst?.grave == true ? SR.error : worst != nil ? SR.warn : SR.inkSecondary)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                }
            }
            .minimumScaleFactor(0.75)
            .frame(maxWidth: 88)
        }
        .aspectRatio(1, contentMode: .fit)
        // The ring is a fixed size, so its words are too, up to here; the
        // stops under it say the same at any size.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityIdentifier("wildmind-ring-\(who)")
    }

    private var spoken: String {
        guard let person else { return name }
        let parts = [WildmindLine.state(person)] + person.vitals.map { "\($0.label.midSentence) \(Int($0.value.rounded()))" }
        return "\(name). \(parts.filter { !$0.isEmpty }.joined(separator: ", "))"
    }

    private func draw(_ context: GraphicsContext, _ size: CGSize) {
        let centre = CGPoint(x: size.width / 2, y: size.height / 2)
        let radius = min(size.width, size.height) / 2 - Self.width / 2 - 1
        let colour = Self.tint(who, person)
        // Room between two stretches for both their round ends, and air.
        let gap = Double((Self.width + 7) / max(1, radius)) * 180 / .pi
        let span = 360 / Double(Self.readings.count) - gap
        let stroke = StrokeStyle(lineWidth: Self.width, lineCap: .round)
        for (index, reading) in Self.readings.enumerated() {
            let middle = -90 + 360 / Double(Self.readings.count) * Double(index)
            let from = middle - span / 2
            let value = person?.alive == false ? nil : person?.vital(reading.key)
            let low = value.flatMap { WildmindLine.low(reading.key, $0) }
            let ink = low.map { $0.grave ? SR.error : SR.warn } ?? colour
            context.stroke(Self.arc(centre, radius, from, from + span), with: .color(ink.opacity(0.18)), style: stroke)
            if let value, value > 0 {
                context.stroke(Self.arc(centre, radius, from, from + span * min(1, value / 100)), with: .color(ink), style: stroke)
            }
            let angle = middle * .pi / 180, inner = Double(radius) - 17
            let at = CGPoint(x: centre.x + CGFloat(cos(angle) * inner), y: centre.y + CGFloat(sin(angle) * inner))
            let glyph = Text(Image(systemName: reading.symbol))
                .font(.system(size: 10, weight: .bold))
                .foregroundColor(low == nil ? SR.inkMuted : ink)
            context.draw(glyph, at: at)
        }
    }

    private static func arc(_ centre: CGPoint, _ radius: CGFloat, _ from: Double, _ to: Double) -> Path {
        var path = Path()
        path.addArc(center: centre, radius: radius, startAngle: .degrees(from), endAngle: .degrees(to), clockwise: false)
        return path
    }
}

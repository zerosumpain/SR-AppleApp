import SwiftUI

// The small charts of a workout (John, 2027-01-02: "less number heavy, and more
// visual"). One big figure on each screen, and the rest of it drawn.

/// Time in each zone as five bars, easiest to hardest, the one it's in lit.
struct ZoneBars: View {
    let seconds: [Double]
    let now: Int?

    var body: some View {
        let most = max(1, seconds.max() ?? 1)
        GeometryReader { geo in
            HStack(alignment: .bottom, spacing: 4) {
                ForEach(0..<5, id: \.self) { i in
                    let here = i == now, tint = WorkoutInk.zones[i]
                    RoundedRectangle(cornerRadius: 5)
                        .fill(tint.opacity(here || now == nil ? 1 : 0.75))
                        // A zone never been in is a sliver, so that there are always five.
                        .frame(height: seconds[i] < 1 && !here ? 4 : max(10, geo.size.height * seconds[i] / most))
                        .overlay { if here { RoundedRectangle(cornerRadius: 5).strokeBorder(WatchInk.cream, lineWidth: 2.5) } }
                        .shadow(color: here ? tint.opacity(0.8) : .clear, radius: 6)
                        .frame(maxHeight: .infinity, alignment: .bottom)
                }
            }
            .animation(.easeOut(duration: 0.5), value: now)
        }
        .accessibilityElement()
        .accessibilityLabel("Time in each zone")
        .accessibilityValue((0..<5).map { "\(ZoneClock.names[$0]), \(WorkoutWords.clock(seconds[$0]))\($0 == now ? ", now" : "")" }.joined(separator: ". "))
    }
}

/// The five zones as a scale, and where the heart is on it. What's asked for is
/// the bar over the top.
struct HeartScale: View {
    let bpm: Double?
    let max: Double
    let asked: [Double]?

    private func place(_ bpm: Double) -> Double { Swift.min(1, Swift.max(0, (bpm / max - 0.5) / 0.5)) }

    var body: some View {
        GeometryReader { geo in
            let wide = geo.size.width, now = bpm.flatMap { ZoneClock.zone($0, max: max) }
            ZStack(alignment: .topLeading) {
                HStack(spacing: 2) {
                    ForEach(0..<5, id: \.self) { i in RoundedRectangle(cornerRadius: 3).fill(WorkoutInk.zones[i].opacity(i == now ? 1 : 0.6)) }
                }
                .frame(height: 12)
                .offset(y: 8)
                if let asked, asked.count == 2 {
                    Capsule().fill(WatchInk.cream.opacity(0.8)).frame(width: Swift.max(6, wide * (place(asked[1]) - place(asked[0]))), height: 3).offset(x: wide * place(asked[0]), y: 1)
                }
                if let bpm {
                    Capsule().fill(WatchInk.cream).frame(width: 5, height: 20)
                        .overlay(Capsule().stroke(WatchInk.ground, lineWidth: 1.5))
                        .offset(x: (wide - 5) * place(bpm), y: 4)
                }
            }
        }
        .frame(height: 25)
        .accessibilityHidden(true)
    }
}

/// The last few kilometres, quicker taller.
struct SplitBars: View {
    let splits: [SplitBook.Split]
    let max: Double

    var body: some View {
        let last = Array(splits.suffix(6)), slow = last.map(\.seconds).max() ?? 1, quick = last.map(\.seconds).min() ?? 1
        HStack(alignment: .bottom, spacing: 3) {
            ForEach(last) { one in
                RoundedRectangle(cornerRadius: 3)
                    .fill(WorkoutInk.zone(one.bpm.flatMap { ZoneClock.zone($0, max: max) }))
                    .frame(height: slow - quick < 1 ? 22 : 10 + 18 * (slow - one.seconds) / (slow - quick))
            }
        }
        .frame(height: 28, alignment: .bottom)
        .accessibilityHidden(true)
    }
}

/// The last five minutes of a figure.
struct RecentArea: View {
    let values: [Double]
    let tint: Color

    var body: some View {
        Canvas { context, size in
            guard values.count > 1 else { return }
            let points = values.enumerated().map { CGPoint(x: size.width * Double($0.offset) / Double(values.count - 1), y: 2 + (size.height - 4) * (1 - $0.element)) }
            let line = Path { $0.addLines(points) }
            var under = line
            under.addLine(to: CGPoint(x: size.width, y: size.height))
            under.addLine(to: CGPoint(x: 0, y: size.height))
            context.fill(under, with: .color(tint.opacity(0.3)))
            context.stroke(line, with: .color(tint), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
        }
        .frame(height: 28)
        .accessibilityHidden(true)
    }
}

/// This go and the best one, side by side down the segment.
struct RaceLanes: View {
    let you: Double
    let best: Double
    let symbol: String
    let tint: Color

    var body: some View {
        VStack(spacing: 3) {
            lane(best, "star.fill", WatchInk.cream.opacity(0.75))
            lane(you, symbol, tint)
        }
        .accessibilityHidden(true)
    }

    private func lane(_ share: Double, _ icon: String, _ ink: Color) -> some View {
        GeometryReader { geo in
            let head = geo.size.height
            ZStack(alignment: .leading) {
                Capsule().fill(WatchInk.cream.opacity(0.13))
                Capsule().fill(ink).frame(width: head + (geo.size.width - head) * share)
                    .overlay(alignment: .trailing) {
                        Image(systemName: icon).font(.system(size: head * 0.62, weight: .bold)).foregroundStyle(WatchInk.ground).frame(width: head, height: head)
                    }
            }
        }
    }
}

/// The way to the start of the next one, closing in on the flag.
struct ApproachBar: View {
    let ahead: Double
    let tint: Color

    var body: some View {
        HStack(spacing: 5) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(WatchInk.cream.opacity(0.13))
                    Capsule().fill(tint).frame(width: max(geo.size.height, geo.size.width * (1 - min(1, ahead / 600))))
                }
            }
            Image(systemName: "flag.fill").font(.system(size: 14, weight: .bold)).foregroundStyle(WatchInk.cream)
        }
        .accessibilityHidden(true)
    }
}

/// How hard the best would be from here: on for it, close, hard, a long way off.
struct HopeDial: View {
    let at: Double?

    private static var inks: [Color] { [WatchInk.good, WatchInk.accent, WatchInk.warn, WatchInk.bad] }

    var body: some View {
        GeometryReader { geo in
            let here = at.map { min(3, Int($0 * 4)) }
            ZStack(alignment: .leading) {
                HStack(spacing: 2) {
                    ForEach(0..<4, id: \.self) { i in RoundedRectangle(cornerRadius: 3).fill(Self.inks[i].opacity(i == here ? 1 : 0.35)) }
                }
                .padding(.vertical, 3)
                if let at {
                    Capsule().fill(WatchInk.cream).frame(width: 5)
                        .overlay(Capsule().stroke(WatchInk.ground, lineWidth: 1.5))
                        .offset(x: (geo.size.width - 5) * at)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

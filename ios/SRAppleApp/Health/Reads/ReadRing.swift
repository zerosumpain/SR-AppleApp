import SwiftUI

/// A whole in its parts: a ring, how many there are in the middle of it, and
/// each part by name beside it. The page's line leaves from its foot.
struct ReadRing: View {
    struct Part: Identifiable {
        /// What it means, which each look draws in its own colours.
        enum Shade { case good, level, watch, bad }

        let name: String
        let count: Int
        let shade: Shade
        var id: String { name }
    }

    let parts: [Part]
    /// "compared": what the number in the middle counts.
    let counts: String
    let hue: SR.Hue
    /// Quiet words under the parts: what is not in the ring.
    var note: String? = nil
    let identifier: String
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.srPoster) private var poster

    private var all: Int { parts.reduce(0) { $0 + $1.count } }

    private func colour(_ shade: Part.Shade) -> Color {
        switch shade {
        case .good: return poster?.mark ?? SR.good
        case .level: return (poster?.mark ?? hue.onPage).opacity(0.42)
        case .watch: return poster?.two ?? SR.warn
        case .bad: return poster?.drawn(SR.error) ?? SR.error
        }
    }

    var body: some View {
        let large = typeSize.isAccessibilitySize
        let layout = large
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 20))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 22))
        layout {
            if large { key }
            ring
                .frame(width: 176, height: 176)
                .srLineStart(.bottom)
                .srLampHere()
            if !large { key }
        }
        .padding(.horizontal, SRLine.trailing)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Of \(HomeBriefing.grouped(all)) \(counts), " + parts.map { "\($0.count) \($0.name)" }.joined(separator: ", ") + (note.map { ". \($0)" } ?? ""))
        .accessibilityIdentifier(identifier)
    }

    private var ring: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height), line = side * 0.1
            ZStack {
                Circle().stroke(SR.line, lineWidth: line).padding(line / 2)
                ForEach(arcs) { arc in
                    Circle()
                        .trim(from: arc.from, to: arc.to)
                        .stroke(colour(arc.shade), style: StrokeStyle(lineWidth: line, lineCap: .butt))
                        .rotationEffect(.degrees(-90))
                        .padding(line / 2)
                }
                VStack(spacing: -2) {
                    Text(HomeBriefing.grouped(all))
                        .font(SRType.rounded(side * 0.2, .heavy, .largeTitle).monospacedDigit())
                        .foregroundStyle(SR.ink)
                    Text(counts)
                        .font(SR.Text.label(12))
                        .foregroundStyle(SR.inkSecondary)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .frame(width: side * 0.62)
            }
            .frame(width: side, height: side)
        }
    }

    private struct Arc: Identifiable {
        let id: String
        let shade: Part.Shade
        let from: Double
        let to: Double
    }

    private var arcs: [Arc] {
        guard all > 0 else { return [] }
        let there = parts.filter { $0.count > 0 }, gap = there.count > 1 ? 0.008 : 0
        var at = 0.0
        return there.map { part in
            let from = at
            at += Double(part.count) / Double(all)
            return Arc(id: part.id, shade: part.shade, from: from, to: max(from + 0.004, at - gap))
        }
    }

    private var key: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(parts) { part in
                HStack(alignment: .firstTextBaseline, spacing: 9) {
                    Circle().fill(colour(part.shade)).frame(width: 9, height: 9)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(HomeBriefing.grouped(part.count))
                            .font(SRType.rounded(18, .heavy, .headline).monospacedDigit())
                            .foregroundStyle(SR.ink)
                        Text(part.name)
                            .font(SR.Text.secondary(14))
                            .foregroundStyle(SR.inkSecondary)
                    }
                }
            }
            if let note {
                Text(note)
                    .font(SR.Text.mono(12))
                    .foregroundStyle(SR.inkMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// A score out of a hundred, or a share of anything, on the line: its name, its
/// figure, and how far along it is.
struct ReadShareRow: View {
    let mark: SRStopMark
    let title: String
    var detail: String?
    let figure: String
    /// 0 to 1.
    let share: Double
    let hue: SR.Hue
    /// One of several, and not the one the page is about.
    var quiet: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

    init(mark: SRStopMark, title: String, detail: String? = nil, figure: String, share: Double, hue: SR.Hue, quiet: Bool = false) {
        self.mark = mark
        self.title = title
        self.detail = detail
        self.figure = figure
        self.share = share
        self.hue = hue
        self.quiet = quiet
    }

    init(title: String, detail: String? = nil, figure: String, share: Double, symbol: String, hue: SR.Hue) {
        self.init(mark: .symbol(symbol, hue), title: title, detail: detail, figure: figure, share: share, hue: hue)
    }

    var body: some View {
        // No room beside the title at the largest sizes: under it.
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 1))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 13))
        SRLineRow(mark: mark, tint: hue.onPage) {
            VStack(alignment: .leading, spacing: 7) {
                layout {
                    SRStopWords(title: title, detail: detail, titleLines: 2, detailLines: 3)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(figure)
                        .font(SRType.rounded(18, .heavy, .headline).monospacedDigit())
                        .foregroundStyle(SR.ink)
                        .fixedSize()
                }
                ReadBar(share: share, colour: hue.onPage)
                    .opacity(quiet ? 0.55 : 1)
            }
        }
    }
}

/// How far along something is.
struct ReadBar: View {
    let share: Double
    let colour: Color
    @Environment(\.srPoster) private var poster

    var body: some View {
        let colour = poster?.drawn(self.colour) ?? self.colour
        Capsule()
            .fill(colour.opacity(0.2))
            .frame(height: 6)
            .overlay(alignment: .leading) {
                GeometryReader { geo in
                    Capsule().fill(colour).frame(width: max(6, geo.size.width * min(1, max(0, share))))
                }
            }
            .accessibilityHidden(true)
    }
}

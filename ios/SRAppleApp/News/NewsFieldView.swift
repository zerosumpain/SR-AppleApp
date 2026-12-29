import SwiftUI

/// Popularity, speed and relevance in one picture: up is more talked about,
/// right is gaining faster, and a filled dot is about something of the reader's.
///
/// A finger is wider than a dot, so the whole picture takes the tap and gives it
/// to the nearest one, and the story is written out underneath.
struct NewsFieldView: View {
    let dots: [NewsLine.Dot]
    @Binding var picked: String?
    @Environment(\.srPoster) private var poster

    private static let height: CGFloat = 250
    private static let inset: CGFloat = 18
    /// Room for a numbered dot and a hair round it, on the narrowest phone.
    static let gap = (x: 25.0 / 270, y: 25.0 / Double(height - inset * 2))

    private var shown: NewsLine.Dot? { dots.first { $0.id == picked } ?? dots.first { $0.place == 1 } ?? dots.first }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            GeometryReader { geo in
                ZStack(alignment: .topLeading) {
                    grid(geo.size)
                    // The least first, so a numbered one is never under another.
                    ForEach(dots.reversed()) { dot in
                        mark(dot).position(at(dot, in: geo.size))
                    }
                }
                .contentShape(Rectangle())
                .gesture(SpatialTapGesture().onEnded { tap in pick(tap.location, in: geo.size) })
            }
            .frame(height: Self.height)
            // The stories themselves are all below, each with its three figures.
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(dots.count) stories by how popular they are and how fast they are moving")
            .accessibilityIdentifier("news-field")
            key
            if let shown { story(shown) }
        }
        .padding(.horizontal, SRLine.trailing)
        .padding(.top, 8)
    }

    private func at(_ dot: NewsLine.Dot, in size: CGSize) -> CGPoint {
        CGPoint(x: Self.inset + dot.x * (size.width - Self.inset * 2), y: size.height - Self.inset - dot.y * (size.height - Self.inset * 2))
    }

    private func pick(_ point: CGPoint, in size: CGSize) {
        func far(_ dot: NewsLine.Dot) -> CGFloat {
            let place = at(dot, in: size)
            return hypot(place.x - point.x, place.y - point.y)
        }
        guard let nearest = dots.min(by: { far($0) < far($1) }), far(nearest) < 44 else { return }
        SRHaptic.select()
        picked = nearest.id
    }

    private func grid(_ size: CGSize) -> some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(SR.inkMuted.opacity(0.35), lineWidth: 1)
            VStack {
                HStack { Text("More talked about"); Spacer(minLength: 0) }
                Spacer(minLength: 0)
                HStack { Spacer(minLength: 0); Text("Gaining faster") }
            }
            .font(SR.Text.label(12))
            .foregroundStyle(SR.inkMuted)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .padding(8)
        }
        .frame(width: size.width, height: size.height)
    }

    @ViewBuilder
    private func mark(_ dot: NewsLine.Dot) -> some View {
        let chosen = dot.id == shown?.id
        Group {
            if let place = dot.place {
                SRSymbolMark(symbol: "", hue: SR.Hue.news, size: 23, glyph: 10, number: place)
            } else {
                disc(lit: dot.lit).frame(width: 14, height: 14)
            }
        }
        .overlay { if chosen { Circle().stroke(SR.ink, lineWidth: 2).padding(-4) } }
    }

    /// Filled or hollow, so it is told without the colour.
    @ViewBuilder
    private func disc(lit: Bool) -> some View {
        let ink = poster?.drawn(SR.Hue.news.onPage) ?? SR.Hue.news.onPage, behind = poster?.ground ?? SR.paper
        if lit {
            Circle().fill(ink).overlay(Circle().stroke(behind, lineWidth: 1.5))
        } else {
            Circle().fill(behind).overlay(Circle().strokeBorder(SR.inkSecondary, lineWidth: 2))
        }
    }

    private var key: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                disc(lit: true).frame(width: 14, height: 14)
                Text("About something you follow or keep notes on")
            }
            HStack(spacing: 8) {
                disc(lit: false).frame(width: 14, height: 14)
                Text(dots.contains { $0.place != nil } ? "Any other story. The numbered ones are to look at first." : "Any other story")
            }
        }
        .font(SR.Text.secondary(14))
        .foregroundStyle(SR.inkSecondary)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityHidden(true)
    }

    private func story(_ dot: NewsLine.Dot) -> some View {
        NavigationLink(value: dot.story) {
            HStack(spacing: 13) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(dot.story.title).font(SRType.rounded(17, .bold, .headline)).foregroundStyle(SR.ink)
                    Text(detail(dot.story)).font(SR.Text.secondary(14)).foregroundStyle(SR.inkSecondary)
                    if let why = dot.story.correlation?.why, !why.isEmpty {
                        Text(why).font(SR.Text.secondary(14)).foregroundStyle(SR.inkSecondary)
                    }
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if let line = dot.story.pulse?.line, line.count > 2 { SRTrend(trend: .days(line), colour: SR.Hue.news.onPage) }
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundStyle(SR.inkMuted).accessibilityHidden(true)
            }
            .frame(minHeight: SR.tapTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("news-field-story")
    }

    private func detail(_ story: NewsStory) -> String {
        [NewsLine.provenance(story, ago: ""), NewsLine.perHour(story.pulse), NewsLine.trendSaid(story.pulse)].compactMap { $0 }.joined(separator: ", ")
    }
}

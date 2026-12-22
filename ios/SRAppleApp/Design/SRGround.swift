import SwiftUI

// What a page stands on.
//
// The paper, or a look's own sky, lit by ONE soft colour. It used to be lit by
// three features at once, and where Home's red met its blue the page went
// brown. On Home, Family and Health the light sits on what the page is drawn
// round (the house, the rings) and scrolls with it, so `srLine` draws it; on
// any other page it comes from the top corner, and is drawn here.
//
// Posters has no light. Each section of a main page is a flat colour from edge
// to edge (`srPoster`), and what is drawn on it takes that poster's colours
// instead of the page's.
//
// All of it still, and drawn once: nothing here moves while the screen is idle.

/// Which way a pushed page's light leans. A main page says which it is.
enum SRMood {
    /// Home, Family, games: the family's colour.
    case warm
    /// Chat: almost nothing. Reading copy wants a quiet ground.
    case quiet
    /// Health's.
    case vital
    /// News, Flows, Wildmind: blue.
    case wire

    var page: SRPage {
        switch self {
        case .warm: return .family
        case .quiet: return .chat
        case .vital: return .health
        case .wire: return .wire
        }
    }

    /// How strongly. Reading screens stay faint.
    var strength: Double { self == .quiet ? 0.45 : 1 }
}

struct SRGround: View {
    var mood: SRMood = .warm
    /// Set on the six main pages.
    var page: SRPage? = nil
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let paint = SRPaint.current, dark = scheme == .dark
        ZStack {
            if let page, let first = paint.poster(0, on: page, dark: dark), let last = paint.poster(.max, on: page, dark: dark) {
                // The posters themselves scroll. Behind them, for a list pulled
                // past its end or too short to reach the foot.
                VStack(spacing: 0) {
                    first.ground
                    last.ground
                }
            } else {
                if let sky = paint.palette.scene.sky?.at(dark: dark) {
                    LinearGradient(colors: sky.map { SRRGB.color($0) }, startPoint: .top, endPoint: .bottom)
                } else {
                    SR.paper
                }
                if dark, paint.palette.scene.stars { SRStars() }
                if let lamp = paint.palette.lamp(on: page ?? mood.page, dark: dark) { lights(lamp, paint.glow) }
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func lights(_ lamp: SRLamp, _ glow: Double) -> some View {
        GeometryReader { geo in
            if let second = lamp.second {
                SRLight(colour: second, strength: lamp.secondStrength * glow, radius: 300)
                    .position(x: geo.size.width, y: 120)
            }
            if page?.hasCentre != true {
                SRLight(colour: lamp.colour, strength: lamp.strength * glow * (page == nil ? mood.strength : 1), radius: 400)
                    .position(x: 120, y: 30)
            }
        }
    }
}

/// One soft light, strongest at its middle and gone at its edge: a view with
/// its own bounds, not a Canvas, which would cut it off at the page's.
struct SRLight: View {
    let colour: UInt32
    let strength: Double
    let radius: CGFloat

    static func fall(_ colour: UInt32, _ strength: Double) -> Gradient {
        Gradient(stops: [
            .init(color: SRRGB.color(colour, alpha: strength), location: 0),
            .init(color: SRRGB.color(colour, alpha: strength * 0.42), location: 0.45),
            .init(color: SRRGB.color(colour, alpha: 0), location: 1),
        ])
    }

    var body: some View {
        RadialGradient(gradient: Self.fall(colour, strength), center: .center, startRadius: 0, endRadius: radius)
            .frame(width: radius * 2, height: radius * 2)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// The light behind what a page is drawn round, with its bright heart.
struct SRLampLight: View {
    let page: SRPage
    var heart = true
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let paint = SRPaint.current
        if let lamp = paint.palette.lamp(on: page, dark: scheme == .dark) {
            ZStack {
                // Family's page is cut off just above its orbit, so its light
                // is held inside that.
                SRLight(colour: lamp.colour, strength: lamp.strength * paint.glow, radius: page == .family ? 230 : 330)
                if heart, let core = lamp.core, lamp.coreStrength > 0 {
                    SRLight(colour: core, strength: lamp.coreStrength * paint.glow, radius: 130)
                }
            }
        }
    }
}

/// Daylight's night: ten small stars, where they were drawn. (The picker draws
/// the same ones, smaller.)
struct SRStars: View {
    static let sky: [(x: CGFloat, y: CGFloat, radius: CGFloat, light: Double)] = [
        (60, 268, 0.9, 0.5), (96, 300, 0.7, 0.35), (330, 262, 1, 0.55), (366, 330, 0.8, 0.4), (352, 402, 0.7, 0.3),
        (74, 420, 0.8, 0.35), (300, 520, 0.7, 0.25), (220, 120, 0.8, 0.3), (280, 58, 0.7, 0.3), (120, 60, 0.8, 0.35),
    ]

    var body: some View {
        Canvas { context, size in
            for star in Self.sky {
                let at = CGPoint(x: star.x / 402 * size.width, y: star.y / 874 * size.height)
                let dot = CGRect(x: at.x - star.radius, y: at.y - star.radius, width: star.radius * 2, height: star.radius * 2)
                context.fill(Path(ellipseIn: dot), with: .color(.white.opacity(star.light)))
            }
        }
    }
}

extension View {
    /// The screen's ground, edge to edge, under a scroll view or a list. The six
    /// main pages say which they are, and get their posters in that look.
    func srGround(_ mood: SRMood = .warm, page: SRPage? = nil) -> some View {
        self
            .scrollContentBackground(.hidden)
            .modifier(SRPosterTop())
            .background { SRGround(mood: mood, page: page) }
            .environment(\.srPage, page)
            // A sheet opened from a poster is not on it.
            .environment(\.srPoster, nil)
    }
}

// MARK: - Posters

extension View {
    /// Section `index` of a main page, top to bottom: a poster of its own in the
    /// look made of them, and nothing at all in any other. A section that is
    /// not there today leaves its number unused, so the ones around it still
    /// differ. The section must run the full width of the page, inside `srLine`.
    ///
    /// `room` is what it needs above it there and `foot` below, so nothing
    /// touches the poster's edge. A heading brings its own. Both zero for a
    /// section with nothing in it, which is then no poster at all.
    func srPoster(_ index: Int, room: CGFloat = 0, foot: CGFloat = 0) -> some View {
        modifier(SRPosterSection(index: index, room: room, foot: foot))
    }

    /// The posters behind a page whose line is only the top of it (Games,
    /// More), on the stack that holds the line and the rest. Elsewhere `srLine`
    /// does this itself.
    func srPosterWall() -> some View { modifier(SRPosterWallBehind()) }

    /// Something above a page's line, outside it (a card that is only there
    /// until a phone is connected): in the first poster's colours, and in front
    /// of it, since that one runs on up behind everything over it.
    func srAbovePosters() -> some View { modifier(SRAbovePosters()) }
}

private struct SRPosterSection: ViewModifier {
    let index: Int
    let room: CGFloat
    let foot: CGFloat
    @Environment(\.srPage) private var page
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        if let page, let poster = SRPaint.current.poster(index, on: page, dark: scheme == .dark) {
            content
                .padding(.top, room)
                .padding(.bottom, foot)
                .modifier(SRPosterColours(poster: poster))
                .transformAnchorPreference(key: SRLineAnchors.self, value: .topLeading) { points, top in
                    points.append(.init(anchor: top, poster: poster))
                }
        } else {
            content
        }
    }
}

private struct SRPosterWallBehind: ViewModifier {
    func body(content: Content) -> some View {
        if SRPaint.current.isPosters {
            content.backgroundPreferenceValue(SRLineAnchors.self) { anchors in
                GeometryReader { geo in
                    SRPosterWall(pieces: SRPosterWall.pieces(anchors, in: geo), size: geo.size)
                }
            }
        } else {
            content
        }
    }
}

private struct SRAbovePosters: ViewModifier {
    @Environment(\.srPage) private var page
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        content
            .modifier(SRPosterColours(poster: page.flatMap { SRPaint.current.poster(0, on: $0, dark: scheme == .dark) }))
            .zIndex(1)
    }
}

/// What is drawn on a poster takes its colours. Every token is a light value
/// and a dark one, so the scheme is all it takes for the words to be ink or
/// cream; the marks and the line read `srPoster`.
struct SRPosterColours: ViewModifier {
    let poster: SRPosterInk?

    func body(content: Content) -> some View {
        if let poster {
            content.environment(\.srPoster, poster).environment(\.colorScheme, poster.scheme)
        } else {
            content
        }
    }
}

/// The bar over a page of posters, in the first one's colour. It stays put as
/// the page goes by under it, as the site's own does: the clock, the mark and
/// the buttons are in the phone's mode, and would be lost on a poster that is
/// not. iOS 26 fades what passes under a bar, which would smear the flat colours.
private struct SRPosterTop: ViewModifier {
    @Environment(\.srPage) private var page
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        if let page, page != .family, let first = SRPaint.current.poster(0, on: page, dark: scheme == .dark) {
            content
                .modifier(SRNoTopFade())
                .safeAreaInset(edge: .top, spacing: 0) {
                    Color.clear.frame(height: 1).background(first.ground, ignoresSafeAreaEdges: .top)
                }
        } else {
            content
        }
    }
}

private struct SRNoTopFade: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.scrollEdgeEffectHidden(true, for: .top)
        } else {
            content
        }
    }
}

/// Behind a strip pinned under that bar (`srPinnedStrip`): the same colour.
struct SRPosterPlate: ViewModifier {
    @Environment(\.srPage) private var page
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        if let page, let first = SRPaint.current.poster(0, on: page, dark: scheme == .dark) {
            content.background(first.ground, ignoresSafeAreaEdges: .top)
        } else {
            content
        }
    }
}

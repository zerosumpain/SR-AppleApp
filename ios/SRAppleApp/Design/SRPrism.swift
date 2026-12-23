import SwiftUI

/// Colour beyond the one accent: a hue per feature and per family member.
///
/// A page and the family on it are read by colour before they are read by
/// label — "the coral one is Family", "the blue thread is Sam" — so the colours
/// are fixed per thing, never picked per screen.
///
/// A hue is two things. FILLED, as a tile or a button, it is a two-stop
/// gradient with `onFill` type on it: white wherever white holds 3:1 at the
/// gradient's middle, and the palette's dark ink on the brighter fills
/// (`SRHueSpec.typeColour`). DRAWN, straight on the page, it is `onPage`, and a
/// symbol's disc is `mark`. Every hue comes from the reader's palette.
extension SR {
    struct Hue: Equatable {
        /// The deeper stop of a FILL: a tile, a button, a pin. Tuned to carry
        /// `onFill`, not to be seen against the page: on a dark one it is a
        /// smudge. Anything drawn on the page itself is `onPage`.
        let base: Color
        /// The brighter stop.
        let glow: Color
        /// Type on the fill.
        let onFill: Color
        /// The hue again, on a disc or a capsule of `onFill` on that fill: a
        /// tile's symbol, its Play.
        let onDisc: Color
        /// The hue drawn straight on the page: a line, a dot, a figure, a
        /// chart. Moved from `base` only as far as it takes to read there, in
        /// either mode (`SRInks`), so it can be type.
        let onPage: Color
        /// A small mark's disc on the page, top left to bottom right.
        let markTop: Color
        let markFoot: Color
        /// The symbol in it.
        let onMark: Color
        /// The hue drawn on the ink band, which is dark in both modes.
        let onBand: Color
        /// What the reader re-picked it as, if they did.
        let own: UInt32?

        var gradient: LinearGradient {
            LinearGradient(colors: [glow, base], startPoint: .topLeading, endPoint: .bottomTrailing)
        }

        /// The disc under a symbol on the line, or anywhere on the page.
        var mark: LinearGradient {
            LinearGradient(colors: [markTop, markFoot], startPoint: .topLeading, endPoint: .bottomTrailing)
        }

        /// The hue at 14%: a chip's or a track's ground.
        var wash: Color { onPage.opacity(0.14) }

        /// The soft shadow under a fill, in its own colour; none in a flat look.
        func shade(_ strength: Double) -> Color {
            SRPaint.current.isFlat ? .clear : base.opacity(strength)
        }

        // The reader's palette (`SRPalette.swift`), with any feature's colour
        // they re-picked laid over it.
        static var family: Hue { SRPaint.current.hue(.family) }
        static var health: Hue { SRPaint.current.hue(.health) }
        static var steps: Hue { SRPaint.current.hue(.steps) }
        static var trips: Hue { SRPaint.current.hue(.trips) }
        static var tasks: Hue { SRPaint.current.hue(.tasks) }
        static var backlog: Hue { SRPaint.current.hue(.backlog) }
        static var messages: Hue { SRPaint.current.hue(.messages) }
        static var games: Hue { SRPaint.current.hue(.games) }
        static var chat: Hue { SRPaint.current.hue(.chat) }
        static var news: Hue { SRPaint.current.hue(.news) }
        static var daydream: Hue { SRPaint.current.hue(.daydream) }
        static var flows: Hue { SRPaint.current.hue(.flows) }
        static var alerts: Hue { SRPaint.current.hue(.alerts) }
        static var wildmind: Hue { SRPaint.current.hue(.wildmind) }
        static var move: Hue { SRPaint.current.hue(.move) }
        /// The activity rings, as one feature among others: Move's. Where
        /// features are grey it is grey with them, because Move's is then the
        /// colour of what is waiting (`SRScene.loud`), unless the reader has
        /// picked it one.
        static var rings: Hue {
            let paint = SRPaint.current
            return paint.isGrey && !paint.palette.picked.contains(.move) ? health : move
        }
        /// Settings, which is no feature: the palette's own ink.
        static var settings: Hue { SRPaint.current.settings }
    }

    /// One colour per person, in a fixed order.
    ///
    /// Eight per palette, chosen to stay apart from one another on both
    /// grounds, and none of them the accent — a person is never the thing the
    /// screen is asking you to press. A household larger than eight wraps; nobody's household
    /// is that large yet.
    enum PersonHue {
        static var all: [Color] { SRPaint.current.people }

        /// A colour per subject, stable for as long as the household is: the
        /// subjects sorted, each taking the next colour. Sorting by subject
        /// rather than by the list's order means a person keeps their colour
        /// when somebody else starts or stops sharing.
        static func assign(_ subjects: [String]) -> [String: Color] {
            let colours = all
            var out: [String: Color] = [:]
            for (index, subject) in Array(Set(subjects)).sorted().enumerated() {
                out[subject] = colours[index % colours.count]
            }
            return out
        }
    }
}

import Foundation

// The family's best at the games each phone plays by itself. A high score on
// Snake was only ever seen by the person who set it; the site already keeps a
// board for scores phones send, so each phone sends its best and shows
// everybody's. One row per improvement, never one per game.
//
// Only games where a higher score is better: the boards rank that way round,
// so Car Race's and Minesweeper's times stay on the phone.

/// This phone's best at one game.
struct PhoneBest: Equatable {
    let game: String
    let title: String
    let score: Int
    /// "Classic", "4×4", "level 6".
    let detail: String?
}

enum FamilyBests {
    /// The games with a family board, in the order they are shown.
    static let games = ["sky-hop", "snake", "merge-2048", "pinball", "lander"]

    /// Every best this phone holds, read from the games' own records.
    static func onPhone(defaults: UserDefaults = .standard) -> [PhoneBest] {
        var out: [PhoneBest] = []
        let hops = SkyHopRecordStore(defaults: defaults).load()
        // Whichever climb went highest: an endless one, or a day's.
        if let top = ([hops.endless] + hops.days.values).max(by: { $0.score < $1.score }), top.score > 0 {
            out.append(PhoneBest(game: "sky-hop", title: "Sky Hop", score: top.score, detail: "\(top.metres) m"))
        }
        let snake = SnakeRecordStore(defaults: defaults).load()
        if let top = snake.bests.max(by: { ($0.value.score, $1.key) < ($1.value.score, $0.key) }), top.value.score > 0 {
            out.append(PhoneBest(game: "snake", title: "Snake", score: top.value.score, detail: snakeMode(top.key)))
        }
        let merge = Merge2048Store(defaults: defaults).loadBook()
        if let top = merge.records.max(by: { ($0.value.bestScore, $1.key) < ($1.value.bestScore, $0.key) }), top.value.bestScore > 0 {
            out.append(PhoneBest(game: "merge-2048", title: "2048", score: top.value.bestScore, detail: "\(top.key)×\(top.key)"))
        }
        let pinball = PinballScoreStore(defaults: defaults).load().best
        if pinball > 0 { out.append(PhoneBest(game: "pinball", title: "Pinball", score: pinball, detail: nil)) }
        let physics = PhysicsScoreStore(defaults: defaults).load()
        if physics.landerBest > 0 {
            out.append(PhoneBest(game: "lander", title: "Lander", score: physics.landerBest, detail: "level \(physics.landerBestLevel)"))
        }
        return out
    }

    private static func snakeMode(_ key: String) -> String {
        key.hasPrefix("maze") ? "Maze" : key.capitalized
    }

    /// The bests the site has not been told about yet.
    static func unsent(_ bests: [PhoneBest], sent: [String: Int]) -> [PhoneBest] {
        bests.filter { $0.score > (sent[$0.game] ?? 0) }
    }

    /// One person's row on a game's board, as the site sends it.
    struct Row: Equatable {
        let playerId: String
        let name: String
        let best: Int
    }

    /// What a card says for a board.
    struct Card: Equatable, Identifiable {
        let game: String
        /// "Sam 240" — the one to beat.
        let leader: String
        /// "You’re top", "You 180", "You haven’t played".
        let me: String
        let leading: Bool
        var id: String { game }
    }

    /// A card for each game somebody has a score at, in `games` order.
    static func cards(boards: [String: [Row]], meId: String, onPhone: [PhoneBest]) -> [Card] {
        let mine = Dictionary(onPhone.map { ($0.game, $0.score) }, uniquingKeysWith: max)
        return games.compactMap { game in
            let rows = boards[game] ?? []
            let others = rows.filter { $0.playerId != meId }
            // The phone's own figure too: a best not sent yet still counts here.
            let own = max(mine[game] ?? 0, rows.first { $0.playerId == meId }?.best ?? 0)
            let top = others.max { ($0.best, $1.name) < ($1.best, $0.name) }
            guard own > 0 || (top?.best ?? 0) > 0 else { return nil }
            guard let top, top.best > 0 else {
                return Card(game: game, leader: "You \(figure(own))", me: "Nobody else has tried", leading: true)
            }
            if own > top.best {
                return Card(game: game, leader: "You \(figure(own))", me: "\(top.name) has \(figure(top.best))", leading: true)
            }
            return Card(game: game, leader: "\(top.name) \(figure(top.best))",
                        me: own == 0 ? "You haven’t played" : own == top.best ? "You’re level" : "You have \(figure(own))",
                        leading: false)
        }
    }

    /// "12,480" — grouped the same everywhere, so a test is a test.
    static func figure(_ n: Int) -> String {
        var digits = String(abs(n))
        var out = ""
        while digits.count > 3 {
            out = "," + digits.suffix(3) + out
            digits = String(digits.dropLast(3))
        }
        return (n < 0 ? "-" : "") + digits + out
    }
}

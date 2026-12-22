import Foundation

// The top of the Games tab as one line (John, 2026-12-22, of Home: "i want the
// same design system approach to flow through").
//
// The sentence says whether anybody is waiting on you. Under it a stop is an
// invitation or a game you are in, and the line ends at the shelves, which
// keep their pictures (John, 2026-11-02: "beautiful images and logos").
//
// Foundation only and pure, so every rule is a unit test the Linux harness
// runs (`scripts/home-check.sh`). `GamesLineViews.swift` turns the lobby the
// site sends into these.
enum GamesLine {
    struct Invite: Equatable {
        /// The game's name.
        let game: String
        let host: String
        /// Everybody in the room already, the host among them.
        var players: [String] = []
        var difficulty: String? = nil
    }

    struct Room: Equatable {
        enum Stage: Equatable { case lobby, playing, finished, closed, unknown }

        let game: String
        let host: String
        var stage: Stage = .playing
        /// It is waiting on me.
        var mine = false
        /// The site says whose move it is. Only a game played over days does:
        /// chess, or a lobby with somebody in it, may be waiting on me unsaid.
        var tells = true
        /// A Hometowns county has no turns, only things waiting in it.
        var county = false
        /// "21 h left". Nil until the site's clock is known: no promise of time.
        var left: String? = nil
        var waitingFor: [String] = []
        /// The game's own line: "Sunnyvale · Town · 2,340 people".
        var summary: String? = nil

        var open: Bool { stage != .finished && stage != .closed }
    }

    // MARK: - The sentence

    /// "Sam has asked you to play Quiz Night, and it’s your move in Homestead."
    /// PURE. `known` is false until the lobby has answered.
    static func sentence(known: Bool, invites: [Invite], rooms: [Room]) -> LineSentence {
        guard known else { return LineSentence(runs: [.init("Pick a game to play.")]) }
        let asking = asked(invites), waiting = moves(rooms)
        if !asking.isEmpty {
            return LineSentence(runs: asking + (waiting.isEmpty ? [] : [.init(", and ")] + waiting) + [.init(".")])
        }
        if let first = waiting.first {
            let start = first.text.prefix(1).uppercased() + first.text.dropFirst()
            return LineSentence(runs: [.init(start, first.weight)] + waiting.dropFirst() + [.init(".")])
        }
        let open = rooms.filter(\.open)
        let nobody = open.allSatisfy(\.tells) ? ", and nobody is waiting on you." : "."
        switch open.count {
        case 0: return LineSentence(runs: [.init("No games on the go. Pick one and ask somebody in.")])
        case 1: return LineSentence(runs: [.init(open[0].game, .strong), .init(" is on the go\(nobody)")])
        default: return LineSentence(runs: [.init("\(open.count) games", .strong), .init(" are on the go\(nobody)")])
        }
    }

    private static func asked(_ invites: [Invite]) -> [LineSentence.Run] {
        let hosts = unique(invites.map(\.host)), games = unique(invites.map(\.game))
        switch (invites.count, hosts.count) {
        case (0, _): return []
        case (...2, 1): return [.init("\(hosts[0]) has asked you to play "), .init(FamilyLine.listed(games), .strong)]
        case (2, _): return [.init(FamilyLine.listed(hosts), .strong), .init(" have asked you to play")]
        default: return [.init("You have "), .init("\(invites.count) invitations", .strong)]
        }
    }

    private static func moves(_ rooms: [Room]) -> [LineSentence.Run] {
        let mine = rooms.filter { $0.mine && $0.open }
        let turns = mine.filter { !$0.county }
        if turns.isEmpty {
            return mine.isEmpty ? [] : [.init("something is waiting", .strong), .init(" in \(mine[0].game)")]
        }
        let games = unique(turns.map(\.game))
        return [.init("it’s your move", .strong), .init(turns.count <= 2 ? " in \(FamilyLine.listed(games))" : " in \(turns.count) games")]
    }

    private static func unique(_ names: [String]) -> [String] {
        var seen: Set<String> = []
        return names.filter { seen.insert($0).inserted }
    }

    // MARK: - A stop

    /// "Sam asked you, and Robin is in. Medium." PURE.
    static func detail(_ invite: Invite) -> String {
        let others = invite.players.filter { $0 != invite.host }
        let company = others.isEmpty ? "" : ", and \(FamilyLine.listed(others)) \(others.count == 1 ? "is" : "are") in"
        return "\(invite.host) asked you\(company)." + (invite.difficulty.map { " \($0)." } ?? "")
    }

    struct Words: Equatable {
        let detail: String
        var figure: String? = nil
        var mine = false
    }

    /// What a game you are in says for itself: whose move, how long is left,
    /// who it waits for, or whose it is. PURE.
    static func words(_ room: Room) -> Words {
        if room.county {
            // A county never runs out of time, so it has no deadline to say.
            return Words(detail: room.summary ?? "Your county, hosted by \(room.host)", figure: room.mine ? "Waiting" : nil, mine: room.mine)
        }
        if room.mine {
            return Words(detail: room.left.map { "\($0), hosted by \(room.host)" } ?? "Hosted by \(room.host)", figure: "Your move", mine: true)
        }
        let detail = room.waitingFor.isEmpty ? "Hosted by \(room.host)" : "Waiting for \(FamilyLine.listed(room.waitingFor))"
        switch room.stage {
        case .lobby: return Words(detail: detail, figure: "Lobby")
        case .playing: return Words(detail: detail, figure: "Playing")
        case .finished: return Words(detail: detail, figure: "Finished")
        case .closed: return Words(detail: detail, figure: "Closed")
        case .unknown: return Words(detail: detail, figure: "Open")
        }
    }
}

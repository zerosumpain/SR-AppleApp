import Foundation

/// Stick Together: two to five blobs, one screen, twelve little levels nobody
/// can finish alone.
///
/// The HOST runs the one true world (`StickTogetherWorld`), a fixed sixty
/// steps a second counted from `epoch`, brought up to `now` whenever the room
/// ticks (about ten times a second) or a button changes. Phones send only
/// what their buttons are doing, when that changes, with a number that goes
/// up; the room sends everyone the world after every tick and every button.
/// Between those, each phone runs the same world forward itself
/// (`StickTogetherPredictor`), so a jump leaves the ground when the thumb
/// lands and not when the host has heard about it. That is why ten views a
/// second is plenty: a view is a correction, not a frame.
///
/// A phone that has gone quiet (`quiet` seconds without a word; a playing
/// phone says "still here" every `stillHere`) is taken out of the level, and
/// everything that needs "everybody" needs one fewer, until it speaks again.
enum StickTogetherRules: OfflineGameRules {
    /// Seconds between a phone's "still here"s.
    static let stillHere: Double = 1.2
    /// Seconds of silence before a player is taken out of the level.
    static let quiet: Double = 5
    /// Extra patience at the start, while phones are still opening the game.
    static let settling: Double = 4
    static let clearedPause: Double = 2.4
    static let finishedPause: Double = 3
    /// Seconds on one level before it can be skipped.
    static let skipAfter: Double = 75
    /// A gap longer than this (the host's app was away) is not played through.
    static let longestCatchUp = 60

    static let info = OfflineGameInfo(
        id: "stick-together",
        title: "Stick Together",
        blurb: "Climb on each other's heads, hold the gates and get everybody to the door.",
        category: .skill,
        minPlayers: 2,
        maxPlayers: 5,
        symbol: "person.2.fill",
        howToPlay: [
            "Everyone is a blob in the same level. Move with the arrows and jump with the big button.",
            "Get the key, then get everybody to the door at the same time.",
            "You're solid to each other: stand on a friend's head to reach higher, or give them a lift.",
            "Plates open gates, heavy blocks need several of you pushing, and on some levels you're tied together.",
            "Fall in the goo and you're back in a moment. There are no lives to lose.",
            "Stuck? Vote to start the level again, or to skip it once you've had a good go."
        ]
    )

    // MARK: - State

    enum Phase: String, Codable, Equatable {
        case playing, cleared, finished, over
    }

    enum Ballot: String, Codable, Equatable {
        case restart, skip
    }

    /// The last button change taken from a player, and the step it took effect.
    struct Heard: Codable, Equatable {
        var number = 0
        var step = 0
        /// Host clock: when their phone last said anything.
        var at: Double
    }

    struct State: Codable, Equatable {
        var players: [OfflinePlayer]
        var world: StickTogetherWorld
        var phase: Phase = .playing
        /// Host clock in whole milliseconds: step nought of this level.
        var epoch: Int
        var heard: [Heard]
        var votes: [Ballot?]
        var cleared = 0
        var skipped = 0
        /// Steps played before this go at this level.
        var before = 0
        /// `before`, when this level was first opened.
        var opened = 0
        /// Host clock: when the pause after a level ends.
        var until: Double = 0

        var played: Int { before + world.steps }
        var canSkip: Bool {
            played - opened >= Int(StickTogetherRules.skipAfter) * StickTogetherWorld.stepsPerSecond
        }
    }

    enum Action: Codable, Equatable {
        /// These buttons are down (`StickTogetherWorld.left` and so on). The
        /// number goes up with every change; the same one again is "still here".
        case hold(buttons: Int, number: Int)
        /// Start this level again, skip it, or (nil) neither after all.
        case vote(Ballot?, level: Int)
        /// From the first level, straight to the one we got to last time.
        case carryOn(level: Int)
    }

    /// Everything a phone needs to run the level on by itself. There are no
    /// secrets in this game, so only `seat` and the last two differ by player.
    struct PlayerView: Codable, Equatable {
        let world: StickTogetherWorld
        let phase: Phase
        let epoch: Int
        let votes: [Ballot?]
        let cleared: Int
        let skipped: Int
        let before: Int
        let canSkip: Bool
        /// Which blob is mine; nil for a spectator.
        let seat: Int?
        /// The last change of my buttons in this world, and the step it took effect.
        let number: Int
        let step: Int

        enum CodingKeys: String, CodingKey {
            case world = "w", phase = "p", epoch = "e", votes = "v", cleared = "c", skipped = "k"
            case before = "b", canSkip = "q", seat = "s", number = "n", step = "t"
        }
    }

    // MARK: - Rules

    static func start(players: [OfflinePlayer], now: Double, rng: inout OfflineRNG) -> State {
        State(players: players, world: StickTogetherWorld(level: 0, players: players.count), epoch: milliseconds(now),
              heard: players.map { _ in Heard(at: now + settling) }, votes: players.map { _ in nil })
    }

    static func apply(_ action: Action, by playerId: String, to state: inout State, now: Double, rng: inout OfflineRNG) throws {
        guard let seat = state.players.firstIndex(where: { $0.id == playerId }) else {
            throw OfflineRefusal("You are not in this game.")
        }
        advance(&state, now: now)
        state.heard[seat].at = max(state.heard[seat].at, now)
        switch action {
        case let .hold(buttons, number):
            let woke = state.world.blobs[seat].away
            if woke { state.world.setAway(seat, false) }
            // An old change arriving late is simply not the latest.
            guard number > state.heard[seat].number || woke else { return }
            state.world.hold(seat, buttons)
            state.heard[seat].number = max(number, state.heard[seat].number)
            state.heard[seat].step = state.world.steps
        case let .vote(ballot, level):
            guard state.phase == .playing, level == state.world.level else { return }
            if ballot == .skip, !state.canSkip {
                throw OfflineRefusal("Give it a bit longer first. You can skip once you've had a good go.")
            }
            state.votes[seat] = ballot
            count(&state, now: now)
        case let .carryOn(level):
            // Only before anything has been cleared: two phones pressing it
            // together jump once, and nobody can skip out of a level this way.
            guard state.phase == .playing, state.world.level == 0, state.cleared == 0, state.skipped == 0,
                  StickTogetherLevel.all.indices.contains(level), level > 0 else { return }
            open(level, &state, now: now)
            state.opened = state.before
        }
    }

    static func tick(_ state: inout State, now: Double, rng: inout OfflineRNG) {
        advance(&state, now: now)
    }

    static func view(of state: State, for playerId: String?) -> PlayerView {
        let seat = playerId.flatMap { id in state.players.firstIndex { $0.id == id } }
        return PlayerView(world: state.world, phase: state.phase, epoch: state.epoch, votes: state.votes,
                          cleared: state.cleared, skipped: state.skipped, before: state.before, canSkip: state.canSkip,
                          seat: seat, number: seat.map { state.heard[$0].number } ?? 0,
                          step: seat.map { state.heard[$0].step } ?? 0)
    }

    static func isOver(_ state: State) -> Bool { state.phase == .over }

    /// One team, one result: everybody first, with the levels they cleared.
    static func standings(_ state: State) -> [OfflineStanding] {
        let total = StickTogetherLevel.all.count
        let detail = "\(state.cleared) of \(total) levels in \(clock(steps: state.played))"
        return OfflineStanding.ranked(state.players, score: { _ in state.cleared }, detail: { _ in detail })
    }

    static func playerLeft(_ playerId: String, state: inout State, now: Double, rng: inout OfflineRNG) {
        guard let seat = state.players.firstIndex(where: { $0.id == playerId }) else { return }
        advance(&state, now: now)
        state.world.setAway(seat, true)
        state.votes[seat] = nil
        count(&state, now: now)
    }

    // MARK: - Time

    static func milliseconds(_ now: Double) -> Int { Int((now * 1000).rounded(.up)) }

    /// The step a level that began at `epoch` has reached by `now`.
    static func step(at now: Double, epoch: Int) -> Double {
        (now * 1000 - Double(epoch)) * Double(StickTogetherWorld.stepsPerSecond) / 1000
    }

    /// "8:41".
    static func clock(steps: Int) -> String {
        let seconds = max(0, steps) / StickTogetherWorld.stepsPerSecond
        return "\(seconds / 60):" + (seconds % 60 < 10 ? "0" : "") + "\(seconds % 60)"
    }

    /// Bring everything up to `now`. Twice at one instant does nothing the
    /// second time: the step to be at depends only on `now` and `epoch`.
    private static func advance(_ state: inout State, now: Double) {
        switch state.phase {
        case .playing: play(&state, now: now)
        case .cleared: if now >= state.until { next(&state, now: now) }
        case .finished: if now >= state.until { state.phase = .over }
        case .over: break
        }
    }

    private static func play(_ state: inout State, now: Double) {
        let behind = Int(step(at: now, epoch: state.epoch).rounded(.down)) - state.world.steps
        if behind > longestCatchUp {
            // The host's app was away. Nobody could play, so that time never
            // happened: not for the level, and not for who has been quiet.
            let lost = (behind - longestCatchUp / 2) * 1000 / StickTogetherWorld.stepsPerSecond
            state.epoch += lost
            for seat in state.heard.indices { state.heard[seat].at += Double(lost) / 1000 }
        }
        for seat in state.players.indices where !state.world.blobs[seat].away && now - state.heard[seat].at >= quiet {
            state.world.setAway(seat, true)
            state.votes[seat] = nil
        }
        if state.world.team == 0 {
            // Nobody here: the level waits.
            state.epoch = milliseconds(now) - state.world.steps * 1000 / StickTogetherWorld.stepsPerSecond
            return
        }
        let target = Int(step(at: now, epoch: state.epoch).rounded(.down))
        while state.world.steps < target, !state.world.won { state.world.step() }
        if state.world.won {
            state.cleared += 1
            state.phase = .cleared
            state.until = now + clearedPause
        } else {
            count(&state, now: now)
        }
    }

    // MARK: - From level to level

    /// More than half the players here have to agree.
    static func votesNeeded(_ team: Int) -> Int { team / 2 + 1 }

    private static func count(_ state: inout State, now: Double) {
        guard state.phase == .playing, state.world.team > 0 else { return }
        let needed = votesNeeded(state.world.team)
        if state.votes.filter({ $0 == .skip }).count >= needed {
            state.skipped += 1
            next(&state, now: now)
        } else if state.votes.filter({ $0 == .restart }).count >= needed {
            open(state.world.level, &state, now: now)
        }
    }

    private static func next(_ state: inout State, now: Double) {
        let level = state.world.level + 1
        guard level < StickTogetherLevel.all.count else {
            state.phase = .finished
            state.until = now + finishedPause
            return
        }
        open(level, &state, now: now)
        state.opened = state.before
    }

    private static func open(_ level: Int, _ state: inout State, now: Double) {
        state.before += state.world.steps
        state.world = StickTogetherWorld(level: level, players: state.players.count,
                                         buttons: state.world.blobs.map(\.buttons), away: state.world.blobs.map(\.away))
        state.phase = .playing
        state.epoch = milliseconds(now)
        state.votes = state.players.map { _ in nil }
        for seat in state.heard.indices { state.heard[seat].step = 0 }
    }
}

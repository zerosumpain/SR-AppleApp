import Foundation

// The wire shapes of `/api/native/games*`, exactly as the site sends them —
// see docs/superpowers/specs/2026-09-26-family-games-tap-duel.md in SR-Main.
//
// Every server time is EPOCH MILLISECONDS (a JSON number). They are decoded as
// `Double` so an integer and a fractional value both read, and are only ever
// turned into the phone's own time through `GameClock`, never through `Date`.
//
// Decoding is lenient where a missing field has an obvious meaning (no score
// yet is 0, no decoys is none) and strict where it does not: a room without an
// id or a phase is not a room.

/// Navigation value for one room, pushed on the Games tab's stack. `game` is
/// known from every list the room was picked from; a bare id (an old
/// notification) is resolved by `GameRoomScreen` reading the snapshot.
struct GameRoomRef: Hashable {
    let id: String
    var game: String? = nil
}

/// The games this version of the app can play. The wire carries a plain string
/// (`room.game`, `invite.game`), so a newer site's third game is a string this
/// enum does not know, never a decode failure.
enum GameKind: String, CaseIterable, Identifiable {
    case tapDuel = "tap-duel"
    case wordleRace = "wordle-race"
    case quizNight = "quiz-night"
    case anagramBlitz = "anagram-blitz"
    case mathsSprint = "maths-sprint"
    case sequenceMemory = "sequence-memory"
    case boggle
    case categories
    case liarsDice = "liars-dice"
    case drawGuess = "draw-guess"
    case marbleRace = "marble-race"
    case chess
    case mission
    case oneClue = "one-clue"
    case fakeArtist = "fake-artist"
    case passThePlate = "pass-the-plate"
    case fireworks
    case manhunt
    case homestead
    case azul
    case codenames
    case hometowns
    // Played on this phone, offline: never a room on the site (Games/Physics/).
    case lander
    case carRace = "car-race"
    case carRacerPlus = "car-racer-plus"
    case miniGolf = "mini-golf"
    case pinball
    case tiltMaze = "tilt-maze"
    case orbit
    // Played on this phone too, but not physics: cards, puzzles and an arcade classic.
    case solitaire
    case merge2048 = "merge-2048"
    case minesweeper
    case snake
    case skyHop = "sky-hop"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .tapDuel: return "Tap Duel"
        case .wordleRace: return "Word Race"
        case .quizNight: return "Quiz Night"
        case .anagramBlitz: return "Anagram Blitz"
        case .mathsSprint: return "Quick Maths Sprint"
        case .sequenceMemory: return "Sequence Memory"
        // The family's own name for it (2026-11-02). The raw value stays `boggle`:
        // rooms, scores and the site all key on it.
        case .boggle: return "Kelloggle"
        case .categories: return "Categories"
        case .liarsDice: return "Liar's Dice"
        case .drawGuess: return "Draw & Guess"
        case .marbleRace: return "Marble Race"
        case .chess: return "Chess"
        case .mission: return "Secret Mission"
        case .oneClue: return "One Clue"
        case .fakeArtist: return "Odd Artist Out"
        case .passThePlate: return "Pass the Plate"
        case .fireworks: return "Fireworks"
        case .manhunt: return "Manhunt"
        case .homestead: return "Homestead"
        case .azul: return "Tile Table"
        case .codenames: return "Spy Words"
        case .hometowns: return "Hometowns"
        case .lander: return "Lander"
        case .carRace: return "Car Race"
        case .carRacerPlus: return "Car Racer+"
        case .miniGolf: return "Mini Golf"
        case .pinball: return "Pinball"
        case .tiltMaze: return "Tilt Maze"
        case .orbit: return "Orbit"
        case .solitaire: return "Solitaire"
        case .merge2048: return "2048"
        case .minesweeper: return "Minesweeper"
        case .snake: return "Snake"
        case .skyHop: return "Sky Hop"
        }
    }

    /// One line under the game's name at the top of the new-game sheet.
    var line: String {
        switch self {
        case .tapDuel: return "Reaction race: wait for green, tap first."
        case .wordleRace: return "Same five-letter word, six guesses, race to solve."
        case .quizNight: return "jkai writes a quiz on any topic."
        case .anagramBlitz: return "Seven letters. Find as many words as you can."
        case .mathsSprint: return "Sixty seconds of mental arithmetic."
        case .sequenceMemory: return "Watch the tiles flash, then play them back."
        case .boggle: return "A grid of dice. Trace words through touching letters."
        case .categories: return "One letter, a card of categories. Fill every line."
        case .liarsDice: return "Hidden dice, bold bids. Call the liar."
        case .drawGuess: return "Take turns drawing a word while everyone guesses."
        case .marbleRace: return "Back a marble. Everyone watches the same race."
        case .chess: return "The classic. Two players, a clock each."
        case .mission: return "Crew against hidden spies. Five to ten, in one room."
        case .oneClue: return "One word each. Matching clues cancel out."
        case .fakeArtist: return "One line each. One of you doesn't know the word."
        case .passThePlate: return "Take a card, pass the plate. Three rounds of picnic."
        case .fireworks: return "Build the show together. You cannot see your own cards."
        case .manhunt: return "Hide and seek outdoors, on the map."
        case .homestead: return "Settle an island. Trade, build, race to the points."
        case .azul: return "Draft the tiles, fill your wall, mind the floor."
        case .codenames: return "One-word clues, two teams, a grid of 25 on the TV."
        case .hometowns: return "Build a town each around Kingsport. A year a day."
        case .lander: return "Tilt to steer, hold to burn. Land softly on the pad."
        case .carRace: return "Tilt to steer round the track. Race your ghost or the family."
        case .carRacerPlus: return "Real driving: grip, gears and weight. Race a season and upgrade your car."
        case .miniGolf: return "Drag back to aim, let go to putt. Eighteen holes."
        case .pinball: return "Flip, nudge and light up the table."
        case .tiltMaze: return "Tilt the phone to roll the ball home. Mind the holes."
        case .orbit: return "Launch a probe and let gravity swing it home."
        case .solitaire: return "The classic patience game. Build every suit up from the ace."
        case .merge2048: return "Slide the tiles. Matching numbers merge. Reach 2048."
        case .minesweeper: return "Clear the field. The numbers tell you where the mines are."
        case .snake: return "Eat, grow, and don't bite your own tail."
        case .skyHop: return "Hop from platform to platform. How high can you get?"
        }
    }

    /// The shelf card's sentence.
    var blurb: String {
        switch self {
        case .tapDuel:
            return "Five rounds. Wait for green, then tap faster than everyone else. Tap early and the round is gone."
        case .wordleRace:
            return "Everyone gets the same five-letter word and six guesses. You see the others' colours, not their letters. Solve it first."
        case .quizNight:
            return "jkai writes ten questions on any topic you like. Four answers each; right scores, right and fast scores more."
        case .anagramBlitz:
            return "Everyone gets the same seven letters. Longer words score more, and a word only you found scores double."
        case .mathsSprint:
            return "Sixty seconds, the same problems for everyone. Right moves you on; every fifth in a row is a bonus."
        case .sequenceMemory:
            return "The tiles flash a sequence; tap it back. One more step each round. Miss and you are out."
        case .boggle:
            return "The same roll of letter dice for everyone. Drag through touching letters to make words before the sand runs out."
        case .categories:
            return "Everyone gets the same letter and card. Answer each category with that letter; an answer somebody else also wrote scores nothing, and the family can veto a cheeky one."
        case .liarsDice:
            return "Everyone rolls in secret. Bid on what the whole table holds, or call the last bid a lie. Lose a call, lose a die; last one with dice wins."
        case .drawGuess:
            return "Everyone draws in turn. Pick one of three words, draw it, and the others race to guess. The quicker the guess, the more it scores — for them and for you."
        case .marbleRace:
            return "Everyone backs a different marble, then the same race plays on every phone at once. Burn in the fire and it's back to the top; the best-placed marble wins it for its backer."
        case .chess:
            return "Two of you, one board, a clock each. Tap a piece, tap where it goes; the board shows you every legal move. Checkmate wins, and so does the other side's clock running out. Offer a draw or resign whenever you like."
        case .mission:
            return "Five to ten of you, in one room. A few are secretly spies. Leaders pick teams, everyone votes, and the team secretly succeeds — or a spy sabotages. Three missions wins it for either side."
        case .oneClue:
            return "A team game for three to seven. Take turns to guess a secret word; everyone else writes one clue, and any two clues that match cancel out. Ten cards — how many can you get together?"
        case .fakeArtist:
            return "Everyone sees the category; everyone but the fake sees the word. Take turns adding one line each to the same picture, then vote for the fake. Caught, the fake can still win by naming the word."
        case .passThePlate:
            return "Everyone gets a plate of food cards. Take one in secret, show it together, pass the plate on. Collect pancake pairs, whole pizzas, piles of popcorn and the most strawberries, and save room for ice cream."
        case .fireworks:
            return "A team game for two to five. Everyone holds their cards facing away, so you see the others' cards but not your own. Give hints, play cards in order from 1 to 5 in each colour, and light the biggest show you can before the misfires run out."
        case .manhunt:
            return "One runner, everyone else hunts, outdoors inside a circle a parent sets. The hunters see each other on the map, but the runner only every few minutes. Get close and tap Catch; the runner wins if the clock runs out."
        case .homestead:
            return "Three to five of you settle an island. Roll for timber, clay, wool, grain and stone, trade with each other, build roads, cottages and towns, and watch out for the fox. First to the points wins. Play in one sitting or a turn a day."
        case .azul:
            return "Two to four of you tile a palace wall. On your turn take every tile of one colour from a factory or the centre and lay them on one of your lines; what doesn't fit falls to the floor and costs you. Full lines go up on the wall at the end of the round and score for every tile they touch. Every phone shows the whole table, and the TV can too. Play in one sitting or a turn a day."
        case .codenames:
            return "Two to eight of you, best with the grid on the TV. Each team has a spymaster who can see which words are their agents, and gives one-word clues with a number, like \"ocean 2\". The team taps the cards they think it means. Find all your agents first, and stay away from the assassin. Two or three play together against the clock."
        case .hometowns:
            return "Everyone builds a town of their own around Kingsport, and the county keeps going for months. Lay roads, paint homes and shops, and watch people move in. A game year passes every real day, towns grow while you're away, and the family settles up each evening. On your own is a real game too."
        case .lander:
            return "Bring a little craft down onto the landing pad. Tilt the phone to lean, hold a finger down to fire the engine, and touch down slowly and upright before the fuel runs out. Each landing opens a harder level. Plays offline."
        case .carRacerPlus:
            return "A deeper race game. Tyres that grip and slide, gears to change, weight that shifts under braking, and grass and gravel that punish a mistake. Race a season of real-feeling circuits against rivals, earn prize money and spend it on engine, tyres, brakes, suspension and aero. Plays offline."
        case .miniGolf:
            return "Eighteen holes of crazy golf: slopes, bumpers, windmills and water. Drag back from the ball to aim, let go to putt, and get round in as few strokes as you can. Pass the phone round for up to four. Plays offline."
        case .pinball:
            return "A full pinball table. Tap the left or right of the screen to flip, shake the phone to nudge, and light the lanes, bumpers and ramps for the multiplier. Three balls. Plays offline."
        case .tiltMaze:
            return "A wooden labyrinth in your hand. Tilt the phone to roll the marble to the goal without dropping it down a hole. Every maze is a little harder, and the clock is on. Plays offline."
        case .orbit:
            return "Drag to aim and set the power, then launch a probe through a field of planets. Gravity bends its path: slingshot round a moon and into the target, collecting stars on the way. Plays offline."
        case .solitaire:
            return "Klondike patience, the one everyone knows. Tap or drag cards to move them, build down in alternate colours, and send every suit up from ace to king. Draw one or three. Plays offline."
        case .merge2048:
            return "Swipe to slide every tile. Two tiles with the same number merge into one worth double. Plan ahead, keep your biggest tile in a corner, and reach 2048 before the board fills up. Plays offline."
        case .minesweeper:
            return "A field with mines hidden in it. Tap a square to clear it; the number says how many mines touch it. Hold to plant a flag. Clear every safe square to win. Plays offline."
        case .snake:
            return "The old phone classic. Swipe to turn, eat the apples to grow, and don't run into the walls or your own tail. It speeds up as you grow. Plays offline."
        case .skyHop:
            return "Your hopper never stops bouncing. Tilt the phone, or press the buttons, to land on the next platform up. Some slide, some crumble and some are springs. Grab boots, balloons and shields, and keep clear of the storm clouds. Everyone gets the same sky each day, or play endless. Plays offline."
        case .carRace:
            return "A top-down race round eight circuits. Tilt to steer, brake into the bends, drift out of them and hold Boost on the straights. Race your own best ghost, pass the phone round for up to four, or race phone to phone nearby. Plays offline."
        }
    }

    var icon: String {
        switch self {
        case .tapDuel: return "hand.tap.fill"
        case .wordleRace: return "character.textbox"
        case .quizNight: return "questionmark.bubble.fill"
        case .anagramBlitz: return "textformat.abc"
        case .mathsSprint: return "plus.forwardslash.minus"
        case .sequenceMemory: return "square.grid.3x3.fill"
        case .boggle: return "square.grid.4x3.fill"
        case .categories: return "list.bullet.rectangle.fill"
        case .liarsDice: return "dice.fill"
        case .drawGuess: return "scribble.variable"
        case .marbleRace: return "flag.checkered"
        case .chess: return "checkerboard.rectangle"
        case .mission: return "eye.slash.fill"
        case .oneClue: return "text.bubble.fill"
        case .fakeArtist: return "theatermasks.fill"
        case .passThePlate: return "fork.knife"
        case .fireworks: return "sparkles"
        case .manhunt: return "figure.run"
        case .homestead: return "house.lodge.fill"
        case .azul: return "square.grid.3x3.topleft.filled"
        case .codenames: return "rectangle.grid.3x2.fill"
        case .hometowns: return "building.2.fill"
        case .lander: return "moon.fill"
        case .carRace: return "car.fill"
        case .carRacerPlus: return "steeringwheel"
        case .miniGolf: return "figure.golf"
        case .pinball: return "circle.circle.fill"
        case .tiltMaze: return "square.grid.3x3.square"
        case .orbit: return "globe.europe.africa.fill"
        case .solitaire: return "suit.spade.fill"
        case .merge2048: return "square.grid.2x2.fill"
        case .minesweeper: return "flag.fill"
        case .snake: return "arrow.turn.down.right"
        case .skyHop: return "arrow.up.to.line"
        }
    }
}

/// How hard a game is. Picked by the host, for the whole game.
enum GameDifficulty: String, CaseIterable, Identifiable, Codable {
    case easy, medium, hard

    var id: String { rawValue }

    var label: String {
        switch self {
        case .easy: return "Easy"
        case .medium: return "Medium"
        case .hard: return "Hard"
        }
    }

    /// One line, from the spec's table — Tap Duel's.
    var line: String { line(for: .tapDuel) }

    /// One line per game, from the spec's tables.
    func line(for game: GameKind) -> String {
        switch (game, self) {
        case (.tapDuel, .easy): return "Green after 2–4 s. No decoys. 2 s to tap."
        case (.tapDuel, .medium): return "Green after 1.5–5 s. Maybe one decoy. 1.2 s to tap."
        case (.tapDuel, .hard): return "Green after 1–6 s. One or two decoys. 0.8 s to tap."
        case (.wordleRace, .easy): return "The 500 commonest words. 5 minutes."
        case (.wordleRace, .medium): return "The 1,000 commonest words. 4 minutes."
        case (.wordleRace, .hard): return "Any of 1,405 words. 3 minutes. Hard mode: greens stay put, found letters stay in."
        case (.quizNight, .easy): return "20 seconds a question."
        case (.quizNight, .medium): return "15 seconds a question."
        case (.quizNight, .hard): return "10 seconds a question."
        case (.anagramBlitz, .easy): return "Common seed words. 2½ minutes. Words of 3 letters or more."
        case (.anagramBlitz, .medium): return "Less common seed words. 2 minutes. 3 letters or more."
        case (.anagramBlitz, .hard): return "Any seed word. 90 seconds. 4 letters or more."
        case (.mathsSprint, .easy): return "Adding and taking away up to 20. 60 seconds."
        case (.mathsSprint, .medium): return "+ and − up to 100, times tables to 10. 60 seconds."
        case (.mathsSprint, .hard): return "Up to 1,000, times to 12, exact division, two-step sums. 60 seconds."
        case (.sequenceMemory, .easy): return "4 tiles. Slow flashes."
        case (.sequenceMemory, .medium): return "6 tiles. Quicker flashes."
        case (.sequenceMemory, .hard): return "9 tiles. Fast flashes."
        case (.boggle, .easy): return "A generous roll, rich in common words. 3 letters or more."
        case (.boggle, .medium): return "The dice as they fall. 3 letters or more."
        case (.boggle, .hard): return "The dice as they fall. 4 letters or more."
        case (.categories, .easy): return "16 friendly letters. No Q, X or Z."
        case (.categories, .medium): return "22 letters, some awkward vowels."
        case (.categories, .hard): return "Any letter but X and Z."
        case (.liarsDice, .easy): return "Ones are just ones. 45 seconds a turn."
        case (.liarsDice, .medium): return "Ones are wild. 45 seconds a turn."
        case (.liarsDice, .hard): return "Ones are wild. 30 seconds a turn."
        case (.drawGuess, .easy): return "Simple things: animals, food, toys."
        case (.drawGuess, .medium): return "Trickier things to draw, and a few actions."
        case (.drawGuess, .hard): return "Actions, places and ideas that need a whole scene."
        // The course sets the race; the level changes nothing (the sheet hides it).
        case (.marbleRace, _): return "The course decides how hard it is."
        case (.chess, .easy): return "15 minutes each, and 10 seconds back every move."
        case (.chess, .medium): return "10 minutes each, 5 seconds back a move."
        case (.chess, .hard): return "5 minutes each, 3 seconds back a move. Blitz."
        case (.mission, .easy): return "Crew and spies only. Unhurried clocks."
        case (.mission, .medium): return "Adds a Lookout who knows the spies, and a Tracker who hunts them."
        case (.mission, .hard): return "Lookout and Tracker, on short clocks: 60 s to pick, 30 s to vote."
        case (.oneClue, .easy): return "Everyday things: animals, food, toys. 90 seconds for clues."
        case (.oneClue, .medium): return "Places, jobs, weather and sport. 75 seconds for clues."
        case (.oneClue, .hard): return "Ideas like echo and gravity: clues clash more. 60 seconds."
        case (.fakeArtist, .easy): return "Everyday words. 30 seconds a line."
        case (.fakeArtist, .medium): return "Well-known words. 20 seconds a line."
        case (.fakeArtist, .hard): return "Less common words. 15 seconds a line."
        case (.passThePlate, .easy): return "A simpler deck, and every card shows what it adds. 40 s a turn."
        case (.passThePlate, .medium): return "The full deck, gravy and spoons too, with your running total. 30 s a turn."
        case (.passThePlate, .hard): return "The full deck and no hints. 20 s a turn."
        case (.fireworks, .easy): return "The fourth misfire ends the show. Each card shows what it could still be."
        case (.fireworks, .medium): return "Five colours. The third misfire ends the show. 75 seconds a turn."
        case (.fireworks, .hard): return "A sixth prism colour that every colour hint lights. The third misfire ends it. 60 seconds a turn."
        case (.manhunt, .easy): return "The runner shows up on the map every 5 minutes."
        case (.manhunt, .medium): return "The runner shows up every 3 minutes."
        case (.manhunt, .hard): return "The runner shows up every 2 minutes. Hard for the runner."
        case (.homestead, .easy): return "8 points wins. A friendly fox, prices on show and trade tips."
        case (.homestead, .medium): return "10 points wins. Prices on show, and what you can afford."
        case (.homestead, .hard): return "10 points wins. No hints and the shortest turns."
        // Over days the host's hours set the clock instead.
        case (.azul, .easy): return "Three minutes a turn."
        case (.azul, .medium): return "90 seconds a turn."
        case (.azul, .hard): return "45 seconds a turn."
        case (.codenames, .easy): return "Five minutes for a clue, five to guess."
        case (.codenames, .medium): return "Two and a half minutes for a clue, the same to guess."
        case (.codenames, .hard): return "90 seconds for a clue, 90 to guess."
        // A county has no level: the host picks its rivalry instead (the sheet hides this).
        case (.hometowns, _): return "Every county plays the same rules; rivalry is set for the county."
        // Played on this phone: a lander's levels climb, a race picks its track.
        case (.lander, _): return "Each landing opens a harder level."
        case (.carRace, _): return "Pick a track and how many laps."
        // The rest are played on this phone and set their own levels in the game.
        case (.carRacerPlus, _), (.miniGolf, _), (.pinball, _), (.tiltMaze, _), (.orbit, _),
             (.solitaire, _), (.merge2048, _), (.minesweeper, _), (.snake, _), (.skyHop, _):
            return "Played on this phone. Pick a level in the game."
        }
    }

    /// A label for a difficulty string the app may not know yet.
    static func label(for raw: String) -> String {
        GameDifficulty(rawValue: raw)?.label ?? raw.capitalized
    }
}

/// Where a room is in its life.
enum GamePhase: String, Decodable {
    /// `armed` and `result` are Tap Duel's (`result` Sequence Memory's too);
    /// `playing` is Wordle Race's, Anagram Blitz's, Quick Maths Sprint's and Boggle's;
    /// `question` and `reveal` are Quiz Night's; `show` and `input` are
    /// Sequence Memory's; `review` is Categories' (answers shown, vetoes open).
    /// Marble Race's `picking` and `racing` arrive as `unknown` here and are
    /// read by `MarbleRaceState.phase`, as Liar's Dice reads its own.
    case lobby, countdown, armed, result, playing, question, reveal, show, input, review, finished, closed
    /// A phase this version of the app has not heard of. Shown as "waiting",
    /// never a thrown decode — a newer site must not blank an open game.
    case unknown

    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = GamePhase(rawValue: raw) ?? .unknown
    }
}

/// Somebody the phone can invite, or the person holding it.
struct GamePerson: Decodable, Equatable, Identifiable, Hashable {
    let id: String
    let name: String
}

/// A pending invitation to somebody else's room.
struct GameInvite: Decodable, Equatable, Identifiable {
    let roomId: String
    let game: String
    let difficulty: String
    let hostName: String
    let players: [String]
    let expiresAt: Double?
    /// One line on what the game is, when it has something to say — Quiz
    /// Night's "The Solar System · for kids". Null (or absent, from an older
    /// site) for games with nothing to add.
    let about: String?
    /// True when the site's push already rang this phone for it (absent from
    /// an older site: then the poll rings, as it always did).
    var pushed: Bool? = nil

    var id: String { roomId }

    private enum CodingKeys: String, CodingKey { case roomId, game, difficulty, hostName, players, expiresAt, about, pushed }

    init(roomId: String, game: String, difficulty: String, hostName: String, players: [String], expiresAt: Double?,
         about: String? = nil, pushed: Bool? = nil) {
        self.roomId = roomId; self.game = game; self.difficulty = difficulty
        self.hostName = hostName; self.players = players; self.expiresAt = expiresAt
        self.about = about; self.pushed = pushed
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        roomId = try c.decode(String.self, forKey: .roomId)
        game = (try? c.decodeIfPresent(String.self, forKey: .game)) ?? "tap-duel"
        difficulty = (try? c.decodeIfPresent(String.self, forKey: .difficulty)) ?? "easy"
        hostName = (try? c.decodeIfPresent(String.self, forKey: .hostName)) ?? "Someone"
        players = (try? c.decodeIfPresent([String].self, forKey: .players)) ?? []
        expiresAt = (try? c.decodeIfPresent(Double.self, forKey: .expiresAt)) ?? nil
        let line = ((try? c.decodeIfPresent(String.self, forKey: .about)) ?? nil)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        about = (line?.isEmpty ?? true) ? nil : line
        pushed = (try? c.decodeIfPresent(Bool.self, forKey: .pushed)) ?? nil
    }

    /// The notification's title and body. Pure, so the copy is a test.
    /// "Sam invited you to Quiz Night — The Solar System · for kids" when the
    /// invite says what the game is about.
    var notificationTitle: String {
        let base = "\(hostName) invited you to \(GameNames.title(game))"
        guard let about else { return base }
        return "\(base) — \(about)"
    }

    var notificationBody: String {
        let level = GameDifficulty.label(for: difficulty)
        let others = players.filter { $0 != hostName }
        let who = others.isEmpty ? "with \(hostName)" : "with \(GameNames.list([hostName] + others))"
        return "\(level), \(who). Tap to join."
    }
}

/// A room I have joined and that has not closed.
struct GameRoomSummary: Decodable, Equatable, Identifiable {
    let id: String
    let game: String
    let phase: GamePhase
    let hostName: String
    // Durable rooms (`GameDurable.swift`). An older site sends none of these:
    // the room is then live, not durable, and never my move.
    var durable: Bool = false
    var pace: GamePace = .live
    /// The room is waiting on me (`waitingOn` on the site includes me).
    var myTurn: Bool = false
    /// The names it is waiting on, when it is not me.
    var waitingFor: [String] = []
    /// The running decision's deadline, server epoch ms.
    var dueAt: Double? = nil
    /// The room's last write, server epoch ms. Nil for an in-memory room.
    var updatedAt: Double? = nil
    /// The game's own line for the row (§10.12 F3), when it has one: a
    /// county's "Sunnyvale · Town · 2,340 people · gift waiting". Absent from
    /// an older site and from games without one.
    var summary: String? = nil

    private enum CodingKeys: String, CodingKey {
        case id, game, phase, hostName
        case durable, pace, myTurn, waitingFor, dueAt, updatedAt
        case summary
    }

    init(id: String, game: String, phase: GamePhase, hostName: String, durable: Bool = false,
         pace: GamePace = .live, myTurn: Bool = false, waitingFor: [String] = [],
         dueAt: Double? = nil, updatedAt: Double? = nil) {
        self.id = id; self.game = game; self.phase = phase; self.hostName = hostName
        self.durable = durable; self.pace = pace; self.myTurn = myTurn; self.waitingFor = waitingFor
        self.dueAt = dueAt; self.updatedAt = updatedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        game = try c.decode(String.self, forKey: .game)
        phase = try c.decode(GamePhase.self, forKey: .phase)
        hostName = try c.decode(String.self, forKey: .hostName)
        durable = (try? c.decodeIfPresent(Bool.self, forKey: .durable)) ?? false
        pace = GamePace.from((try? c.decodeIfPresent(String.self, forKey: .pace)) ?? nil)
        myTurn = (try? c.decodeIfPresent(Bool.self, forKey: .myTurn)) ?? false
        waitingFor = (try? c.decodeIfPresent([String].self, forKey: .waitingFor)) ?? []
        dueAt = (try? c.decodeIfPresent(Double.self, forKey: .dueAt)) ?? nil
        updatedAt = (try? c.decodeIfPresent(Double.self, forKey: .updatedAt)) ?? nil
        let line = ((try? c.decodeIfPresent(String.self, forKey: .summary)) ?? nil)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        summary = (line?.isEmpty ?? true) ? nil : line
    }
}

/// `GET /api/native/games` — the lobby poll.
struct GamesLobby: Decodable, Equatable {
    let me: GamePerson
    let players: [GamePerson]
    let invites: [GameInvite]
    let rooms: [GameRoomSummary]
    let serverNow: Double
    /// The paces each game offers, for games that can be played over days
    /// (`{"homestead": ["live", "async"]}`). Empty from an older site.
    var paces: [String: [String]] = [:]
    /// The site counts this person a parent (owner or Family Admin): they may
    /// close any lobby not yet started. False from an older site.
    var parent: Bool = false
    /// Every lobby not yet started, anybody's — sent to a parent only.
    var openLobbies: [GameOpenLobby] = []
    /// The games with a TV board at /games/<id> (`["azul", "quiz-night",
    /// "codenames"]`): their rooms offer "Show on TV". Empty from an older site.
    var screens: [String] = []

    private enum CodingKeys: String, CodingKey { case me, players, invites, rooms, serverNow, paces, parent, openLobbies, screens }

    init(me: GamePerson, players: [GamePerson], invites: [GameInvite], rooms: [GameRoomSummary], serverNow: Double,
         paces: [String: [String]] = [:], parent: Bool = false, openLobbies: [GameOpenLobby] = []) {
        self.me = me; self.players = players; self.invites = invites; self.rooms = rooms; self.serverNow = serverNow
        self.paces = paces
        self.parent = parent
        self.openLobbies = openLobbies
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        me = try c.decode(GamePerson.self, forKey: .me)
        players = (try? c.decodeIfPresent([GamePerson].self, forKey: .players)) ?? []
        invites = (try? c.decodeIfPresent([GameInvite].self, forKey: .invites)) ?? []
        rooms = (try? c.decodeIfPresent([GameRoomSummary].self, forKey: .rooms)) ?? []
        serverNow = (try? c.decodeIfPresent(Double.self, forKey: .serverNow)) ?? 0
        paces = (try? c.decodeIfPresent([String: [String]].self, forKey: .paces)) ?? [:]
        parent = (try? c.decodeIfPresent(Bool.self, forKey: .parent)) ?? false
        openLobbies = (try? c.decodeIfPresent([GameOpenLobby].self, forKey: .openLobbies)) ?? []
        screens = (try? c.decodeIfPresent([String].self, forKey: .screens)) ?? []
    }
}

// MARK: - The room

struct GamePlayer: Decodable, Equatable, Identifiable {
    let id: String
    let name: String
    /// invited | joined | declined | left
    let status: String
    /// Tap Duel: rounds won.
    let score: Int
    let isHost: Bool

    // Wordle Race. Absent (and so empty/zero) in a Tap Duel room.
    let guessCount: Int
    let solved: Bool
    /// Solved, out of guesses, or out of time: this player has nothing left to play.
    let done: Bool
    let solveMs: Int?
    /// Letters for me always, for the others only once the game is finished.
    let rows: [WordleRow]

    // Anagram Blitz. `score` is points.
    let wordCount: Int
    /// Mine always, everyone's once finished; nil for another player mid-game.
    let words: [AnagramWord]?

    // Boggle: the same `words` key, with each word's path and whether it was
    // shared. `wordCount` and `score` as Anagram Blitz's.
    let boggleWords: [BoggleWord]?

    // Categories: slots answered (the others' only figure mid-game), and the
    // answers themselves (`answers` on the wire) — mine while playing,
    // everyone's judged from the review on. `done` is the review's "seen enough".
    let filled: Int
    let categoryAnswers: [CategoriesAnswer]?

    // Quick Maths Sprint. `score` is points; `answered` is problems solved.
    let answered: Int

    // Sequence Memory.
    /// Seated when round 1 was dealt (`playing` on the wire — `GameRoom`
    /// already has a `playing`, the joined players).
    let seated: Bool
    let alive: Bool
    /// Longest sequence repeated correctly.
    let best: Int
    let roundsSurvived: Int
    let outRound: Int?

    /// An invitee whose phone has fetched the invite. There is no push, so an
    /// invite waits until their app is open; false from a site older than it.
    let sawInvite: Bool

    private enum CodingKeys: String, CodingKey {
        case id, name, status, score, isHost, guessCount, solved, done, solveMs, rows
        case wordCount, words, answered
        case playing, alive, best, roundsSurvived, outRound
        case sawInvite
        case filled, answers
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = (try? c.decodeIfPresent(String.self, forKey: .name)) ?? "Player"
        status = (try? c.decodeIfPresent(String.self, forKey: .status)) ?? "joined"
        score = (try? c.decodeIfPresent(Int.self, forKey: .score)) ?? 0
        isHost = (try? c.decodeIfPresent(Bool.self, forKey: .isHost)) ?? false
        rows = (try? c.decodeIfPresent([WordleRow].self, forKey: .rows)) ?? []
        guessCount = (try? c.decodeIfPresent(Int.self, forKey: .guessCount)) ?? rows.count
        solved = (try? c.decodeIfPresent(Bool.self, forKey: .solved)) ?? false
        done = (try? c.decodeIfPresent(Bool.self, forKey: .done)) ?? false
        solveMs = ((try? c.decodeIfPresent(Double.self, forKey: .solveMs)) ?? nil).map { Int($0.rounded()) }
        words = (try? c.decodeIfPresent([AnagramWord].self, forKey: .words)) ?? nil
        boggleWords = (try? c.decodeIfPresent([BoggleWord].self, forKey: .words)) ?? nil
        wordCount = (try? c.decodeIfPresent(Int.self, forKey: .wordCount)) ?? words?.count ?? 0
        answered = (try? c.decodeIfPresent(Int.self, forKey: .answered)) ?? 0
        seated = (try? c.decodeIfPresent(Bool.self, forKey: .playing)) ?? false
        alive = (try? c.decodeIfPresent(Bool.self, forKey: .alive)) ?? false
        best = (try? c.decodeIfPresent(Int.self, forKey: .best)) ?? 0
        roundsSurvived = (try? c.decodeIfPresent(Int.self, forKey: .roundsSurvived)) ?? 0
        outRound = (try? c.decodeIfPresent(Int.self, forKey: .outRound)) ?? nil
        sawInvite = (try? c.decodeIfPresent(Bool.self, forKey: .sawInvite)) ?? false
        categoryAnswers = (try? c.decodeIfPresent([CategoriesAnswer].self, forKey: .answers)) ?? nil
        filled = (try? c.decodeIfPresent(Int.self, forKey: .filled))
            ?? categoryAnswers?.filter { !$0.text.isEmpty }.count ?? 0
    }

    var joined: Bool { status == "joined" }
}

struct GameDecoy: Decodable, Equatable {
    /// When the flash starts, server epoch ms.
    let at: Double
    /// How long it lasts.
    let ms: Double
}

struct GameResponse: Decodable, Equatable {
    let playerId: String
    /// Null while the round is armed; filled in at the result.
    let reactionMs: Int?
    let early: Bool

    private enum CodingKeys: String, CodingKey { case playerId, reactionMs, early }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        playerId = try c.decode(String.self, forKey: .playerId)
        if let whole = try? c.decodeIfPresent(Int.self, forKey: .reactionMs) {
            reactionMs = whole
        } else if let fraction = try? c.decodeIfPresent(Double.self, forKey: .reactionMs) {
            reactionMs = Int(fraction.rounded())
        } else {
            reactionMs = nil
        }
        early = (try? c.decodeIfPresent(Bool.self, forKey: .early)) ?? false
    }
}

struct GameRound: Decodable, Equatable {
    let number: Int
    /// The instant every phone turns green, server epoch ms.
    let goAt: Double
    let windowMs: Double
    let closesAt: Double?
    let decoys: [GameDecoy]
    let responses: [GameResponse]
    let winnerId: String?

    private enum CodingKeys: String, CodingKey { case number, goAt, windowMs, closesAt, decoys, responses, winnerId }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        number = try c.decode(Int.self, forKey: .number)
        goAt = try c.decode(Double.self, forKey: .goAt)
        windowMs = (try? c.decodeIfPresent(Double.self, forKey: .windowMs)) ?? 2000
        closesAt = (try? c.decodeIfPresent(Double.self, forKey: .closesAt)) ?? nil
        decoys = (try? c.decodeIfPresent([GameDecoy].self, forKey: .decoys)) ?? []
        responses = (try? c.decodeIfPresent([GameResponse].self, forKey: .responses)) ?? []
        winnerId = (try? c.decodeIfPresent(String.self, forKey: .winnerId)) ?? nil
    }

    func response(for playerId: String) -> GameResponse? {
        responses.first { $0.playerId == playerId }
    }
}

struct GameStanding: Decodable, Equatable, Identifiable {
    let id: String
    let name: String
    // Tap Duel.
    let score: Int
    let bestMs: Int?
    let avgMs: Int?
    let falseStarts: Int
    // Wordle Race.
    let solved: Bool
    let guesses: Int?
    let solveMs: Int?
    // Quiz Night: questions answered right (`score` is points, `avgMs` the
    // average time of the right ones). Quick Maths Sprint: problems solved.
    let correct: Int
    // Anagram Blitz: how many words, and the longest.
    let words: Int
    let longest: String?
    // Quick Maths Sprint.
    let misses: Int
    let bestStreak: Int
    // Sequence Memory.
    let best: Int
    let roundsSurvived: Int
    let outRound: Int?

    private enum CodingKeys: String, CodingKey {
        case id, name, score, bestMs, avgMs, falseStarts, solved, guesses, solveMs, correct
        case words, longest, misses, bestStreak, best, roundsSurvived, outRound
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = (try? c.decodeIfPresent(String.self, forKey: .name)) ?? "Player"
        score = (try? c.decodeIfPresent(Int.self, forKey: .score)) ?? 0
        func ms(_ key: CodingKeys) -> Int? {
            ((try? c.decodeIfPresent(Double.self, forKey: key)) ?? nil).map { Int($0.rounded()) }
        }
        bestMs = ms(.bestMs)
        avgMs = ms(.avgMs)
        falseStarts = (try? c.decodeIfPresent(Int.self, forKey: .falseStarts)) ?? 0
        solved = (try? c.decodeIfPresent(Bool.self, forKey: .solved)) ?? false
        guesses = (try? c.decodeIfPresent(Int.self, forKey: .guesses)) ?? nil
        solveMs = ms(.solveMs)
        correct = (try? c.decodeIfPresent(Int.self, forKey: .correct)) ?? 0
        words = (try? c.decodeIfPresent(Int.self, forKey: .words)) ?? 0
        longest = (try? c.decodeIfPresent(String.self, forKey: .longest)) ?? nil
        misses = (try? c.decodeIfPresent(Int.self, forKey: .misses)) ?? 0
        bestStreak = (try? c.decodeIfPresent(Int.self, forKey: .bestStreak)) ?? 0
        best = (try? c.decodeIfPresent(Int.self, forKey: .best)) ?? 0
        roundsSurvived = (try? c.decodeIfPresent(Int.self, forKey: .roundsSurvived)) ?? 0
        outRound = (try? c.decodeIfPresent(Int.self, forKey: .outRound)) ?? nil
    }
}

/// One room: the body of `{ room }` and of every stream frame.
struct GameRoom: Decodable, Equatable, Identifiable {
    let id: String
    let game: String
    let difficulty: String
    let phase: GamePhase
    let hostId: String
    let meId: String
    let rounds: Int
    let players: [GamePlayer]
    /// Countdown end, result end, lobby expiry. Nil when open-ended.
    let phaseEndsAt: Double?
    let round: GameRound?
    let standings: [GameStanding]?
    let winnerIds: [String]
    let serverNow: Double
    /// Finished: who set a new family high score in this round, and in which
    /// window (`day` | `week` | `all`) — sent once the site has recorded it.
    let records: [String: String]

    // Wordle Race. Defaults in a Tap Duel room.
    let wordLength: Int
    let maxGuesses: Int
    let timeLimitMs: Double?
    let hardMode: Bool
    /// When play began, server epoch ms. Nil before play.
    let startedAt: Double?
    /// My best mark per letter, lower-case keys.
    let keyboard: [String: WordleMark]
    /// The word, once finished.
    let secret: String?

    // Quiz Night. Nil (and `prep` ready) in the other games' rooms.
    /// kids | family | adults.
    let audience: String?
    /// What the host asked for; nil when jkai picks.
    let topic: String?
    /// What jkai wrote about — the topic, or the one it picked. Nil while writing.
    let title: String?
    let prep: QuizPrep
    /// Why the questions could not be written — a sentence for the players.
    let prepError: String?
    let questionCount: Int
    /// Seconds a question, in ms.
    let timeMs: Double?
    /// The open (or revealed) question.
    let question: QuizQuestion?
    /// GCSE revision: subject, board and grade band. Nil in a general quiz.
    let quizGcse: QuizGcse?
    /// Every question again with its answer, once the quiz is finished.
    let quizReview: [QuizReviewItem]?

    // Anagram Blitz. `timeLimitMs`, `startedAt` as Wordle Race's.
    let letterCount: Int
    /// Shortest word accepted: 3, or 4 on hard.
    let minLength: Int
    /// Points by word length ("3" → 1 … "7" → 10).
    let points: [String: Int]
    /// The shuffled letters, lower-case. Nil before play.
    let letters: [String]?
    /// The word the letters came from, once finished.
    let seed: String?
    /// Every word anyone found, once finished.
    let found: [AnagramFound]?
    /// The longest words nobody found, once finished.
    let missed: [String]?

    // Quick Maths Sprint.
    let problemCount: Int
    let streakBonus: Int
    /// My own side (`me` on the wire — `GameRoom.me` is already my player
    /// row): my current problem, score, misses and streak.
    let sprint: SprintMe?
    /// Each player's last few problems with answers, once finished.
    let recaps: [SprintRecap]?

    // Sequence Memory.
    let tiles: Int
    let startLength: Int
    let maxLength: Int
    /// The round (`round` on the wire — Tap Duel's round is a different shape).
    let memory: SequenceRound?

    // Boggle. `timeLimitMs`, `startedAt`, `minLength`, `points` as Anagram
    // Blitz's (Boggle's "8" row means eight letters or more).
    /// Tiles a side: 4, 5 or 6.
    let size: Int
    /// classic | every.
    let scoring: String?
    /// size × size faces, row-major, lower-case ("qu", "th"). Nil before play.
    let grid: [String]?
    /// Every word anyone found, with its path, once finished (`found` on the wire).
    let boggleFound: [BoggleFound]?
    /// The best words nobody found, once finished (`missed` on the wire —
    /// Anagram Blitz's `missed` is plain strings).
    let boggleMissed: [BoggleMissed]?
    /// Every valid word the board held, once finished.
    let possible: BogglePossible?

    // Categories. `timeLimitMs`, `startedAt` as Boggle's; `phaseEndsAt` is the
    // review's end while reviewing.
    /// Categories on the card: 6, 8 or 10.
    let categoryCount: Int
    /// How long the review runs, unless everyone is done first.
    let reviewMs: Double?
    /// Longest answer the server keeps.
    let maxAnswer: Int
    /// The round's letter, lower-case. Nil before play.
    let letter: String?
    /// The card. Nil before play.
    let categories: [String]?
    /// Liar's Dice: its whole side of the room (dice, bids, the reveal),
    /// decoded from the same JSON by `LiarsDiceState`. Nil in other games.
    let liarsDice: LiarsDiceState?

    /// Draw & Guess: its turn, drawing and feed, read from the same JSON
    /// (`DrawGuessLogic.swift`). Nil in every other game's room.
    let drawGuess: DrawGuessState?

    /// Marble Race: the course, the dealt race and who backs what, read from
    /// the same JSON (`MarbleRaceLogic.swift`). Nil in every other game's room.
    let marbleRace: MarbleRaceState?

    /// Chess: the board, clocks, legal moves and result, read from the same
    /// JSON (`ChessLogic.swift`). Nil in every other game's room.
    let chess: ChessState?

    /// Secret Mission: my secret, the votes, the missions and the result, read
    /// from the same JSON (`MissionLogic.swift`). Nil in every other game's room.
    let mission: MissionState?
    /// One Clue: the card, the clues this phone may see, and every card so
    /// far, read from the same JSON (`OneClueLogic.swift`). Nil in every other game's room.
    let oneClue: OneClueState?
    /// Odd Artist Out: the round as this phone may see it, the picture and the
    /// history, read from the same JSON (`FakeArtistLogic.swift`). Nil in every
    /// other game's room.
    let fakeArtist: FakeArtistState?
    /// Pass the Plate: my plate, everybody's table and the round scores, read
    /// from the same JSON (`PassThePlateLogic.swift`). Nil in every other game's room.
    let passThePlate: PassThePlateState?
    /// Fireworks: the fireworks, tokens, hands (mine as knowledge only) and log,
    /// read from the same JSON (`FireworksLogic.swift`). Nil in every other game's room.
    let fireworks: FireworksState?
    /// Manhunt: the play area, roles, the positions this phone may see, pings
    /// and the catch, read from the same JSON (`ManhuntLogic.swift`). Nil in
    /// every other game's room.
    let manhunt: ManhuntState?
    /// Homestead: the island, hands, legal spots, offers and log, read from the
    /// same JSON (`HomesteadLogic.swift`). Nil in every other game's room.
    let homestead: HomesteadState?
    /// Azul: the factories, the centre, every board, the lines my turn may
    /// use and the round's scores, read from the same JSON (`AzulLogic.swift`).
    /// Nil in every other game's room.
    let azul: AzulState?
    /// Codenames: the grid, the key (to a spymaster only), the clue and its
    /// history, the teams and the result, read from the same JSON
    /// (`CodenamesLogic.swift`). Nil in every other game's room.
    let codenames: CodenamesState?
    /// A durable room (written to the site's database after every move; see
    /// `GameDurable.swift`), its pace, and its write counter. False, live and
    /// nil from a room that is not durable, or from an older site.
    let durable: Bool
    let pace: GamePace
    let version: Int?
    /// A lobby a parent closed: who, so the phones in it can say why it went.
    let closedBy: String?

    private enum CodingKeys: String, CodingKey {
        case id, game, difficulty, phase, hostId, meId, rounds, players, phaseEndsAt, round, standings, winnerIds, serverNow
        case records
        case wordLength, maxGuesses, timeLimitMs, hardMode, startedAt, keyboard, secret
        case audience, topic, title, prep, prepError, questionCount, timeMs, question, gcse, review
        case letterCount, minLength, points, letters, seed, found, missed
        case problemCount, streakBonus, me, recaps
        case tiles, startLength, maxLength
        case size, scoring, grid, possible
        case categoryCount, reviewMs, maxAnswer, letter, categories
        case durable, pace, version
        case closedBy
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        phase = try c.decode(GamePhase.self, forKey: .phase)
        game = (try? c.decodeIfPresent(String.self, forKey: .game)) ?? "tap-duel"
        difficulty = (try? c.decodeIfPresent(String.self, forKey: .difficulty)) ?? "easy"
        hostId = (try? c.decodeIfPresent(String.self, forKey: .hostId)) ?? ""
        meId = (try? c.decodeIfPresent(String.self, forKey: .meId)) ?? ""
        rounds = (try? c.decodeIfPresent(Int.self, forKey: .rounds)) ?? 5
        players = (try? c.decodeIfPresent([GamePlayer].self, forKey: .players)) ?? []
        phaseEndsAt = (try? c.decodeIfPresent(Double.self, forKey: .phaseEndsAt)) ?? nil
        round = (try? c.decodeIfPresent(GameRound.self, forKey: .round)) ?? nil
        standings = (try? c.decodeIfPresent([GameStanding].self, forKey: .standings)) ?? nil
        winnerIds = (try? c.decodeIfPresent([String].self, forKey: .winnerIds)) ?? []
        serverNow = try c.decode(Double.self, forKey: .serverNow)
        records = (try? c.decodeIfPresent([String: String].self, forKey: .records)) ?? [:]
        wordLength = max(1, (try? c.decodeIfPresent(Int.self, forKey: .wordLength)) ?? 5)
        maxGuesses = max(1, (try? c.decodeIfPresent(Int.self, forKey: .maxGuesses)) ?? 6)
        timeLimitMs = (try? c.decodeIfPresent(Double.self, forKey: .timeLimitMs)) ?? nil
        hardMode = (try? c.decodeIfPresent(Bool.self, forKey: .hardMode)) ?? false
        startedAt = (try? c.decodeIfPresent(Double.self, forKey: .startedAt)) ?? nil
        keyboard = (try? c.decodeIfPresent([String: WordleMark].self, forKey: .keyboard)) ?? [:]
        secret = (try? c.decodeIfPresent(String.self, forKey: .secret)) ?? nil
        audience = (try? c.decodeIfPresent(String.self, forKey: .audience)) ?? nil
        topic = (try? c.decodeIfPresent(String.self, forKey: .topic)) ?? nil
        title = (try? c.decodeIfPresent(String.self, forKey: .title)) ?? nil
        // No `prep` is a room with nothing to prepare; the server decides Start.
        prep = (try? c.decodeIfPresent(QuizPrep.self, forKey: .prep)) ?? .ready
        prepError = (try? c.decodeIfPresent(String.self, forKey: .prepError)) ?? nil
        questionCount = (try? c.decodeIfPresent(Int.self, forKey: .questionCount)) ?? 10
        timeMs = (try? c.decodeIfPresent(Double.self, forKey: .timeMs)) ?? nil
        question = (try? c.decodeIfPresent(QuizQuestion.self, forKey: .question)) ?? nil
        // Read only off a quiz: Categories has a `review` PHASE, and a key of the
        // same name in another game's room must never decode into this.
        let isQuiz = game == GameKind.quizNight.rawValue
        quizGcse = isQuiz ? ((try? c.decodeIfPresent(QuizGcse.self, forKey: .gcse)) ?? nil) : nil
        quizReview = isQuiz ? ((try? c.decodeIfPresent([QuizReviewItem].self, forKey: .review)) ?? nil) : nil
        letterCount = (try? c.decodeIfPresent(Int.self, forKey: .letterCount)) ?? 7
        minLength = (try? c.decodeIfPresent(Int.self, forKey: .minLength)) ?? 3
        points = (try? c.decodeIfPresent([String: Int].self, forKey: .points)) ?? [:]
        letters = ((try? c.decodeIfPresent([String].self, forKey: .letters)) ?? nil)?.map { $0.lowercased() }
        seed = ((try? c.decodeIfPresent(String.self, forKey: .seed)) ?? nil)?.lowercased()
        found = (try? c.decodeIfPresent([AnagramFound].self, forKey: .found)) ?? nil
        missed = (try? c.decodeIfPresent([String].self, forKey: .missed)) ?? nil
        problemCount = (try? c.decodeIfPresent(Int.self, forKey: .problemCount)) ?? 200
        streakBonus = max(1, (try? c.decodeIfPresent(Int.self, forKey: .streakBonus)) ?? 5)
        sprint = (try? c.decodeIfPresent(SprintMe.self, forKey: .me)) ?? nil
        recaps = (try? c.decodeIfPresent([SprintRecap].self, forKey: .recaps)) ?? nil
        tiles = max(1, (try? c.decodeIfPresent(Int.self, forKey: .tiles)) ?? 4)
        startLength = (try? c.decodeIfPresent(Int.self, forKey: .startLength)) ?? 3
        maxLength = (try? c.decodeIfPresent(Int.self, forKey: .maxLength)) ?? 20
        memory = (try? c.decodeIfPresent(SequenceRound.self, forKey: .round)) ?? nil
        size = min(8, max(1, (try? c.decodeIfPresent(Int.self, forKey: .size)) ?? 4))
        scoring = (try? c.decodeIfPresent(String.self, forKey: .scoring)) ?? nil
        grid = ((try? c.decodeIfPresent([String].self, forKey: .grid)) ?? nil)?.map { $0.lowercased() }
        boggleFound = (try? c.decodeIfPresent([BoggleFound].self, forKey: .found)) ?? nil
        boggleMissed = (try? c.decodeIfPresent([BoggleMissed].self, forKey: .missed)) ?? nil
        possible = (try? c.decodeIfPresent(BogglePossible.self, forKey: .possible)) ?? nil
        categoryCount = max(1, (try? c.decodeIfPresent(Int.self, forKey: .categoryCount)) ?? 8)
        reviewMs = (try? c.decodeIfPresent(Double.self, forKey: .reviewMs)) ?? nil
        maxAnswer = max(1, (try? c.decodeIfPresent(Int.self, forKey: .maxAnswer)) ?? 40)
        letter = ((try? c.decodeIfPresent(String.self, forKey: .letter)) ?? nil)?.lowercased()
        categories = (try? c.decodeIfPresent([String].self, forKey: .categories)) ?? nil
        let isLiarsDice = (try? c.decodeIfPresent(String.self, forKey: .game)) == GameKind.liarsDice.rawValue
        liarsDice = isLiarsDice ? (try? LiarsDiceState(from: decoder)) : nil
        if game == GameKind.drawGuess.rawValue {
            drawGuess = try? DrawGuessState(from: decoder)
        } else {
            drawGuess = nil
        }
        marbleRace = game == GameKind.marbleRace.rawValue ? (try? MarbleRaceState(from: decoder)) : nil
        chess = game == GameKind.chess.rawValue ? (try? ChessState(from: decoder)) : nil
        mission = game == GameKind.mission.rawValue ? (try? MissionState(from: decoder)) : nil
        oneClue = game == GameKind.oneClue.rawValue ? (try? OneClueState(from: decoder)) : nil
        fakeArtist = game == GameKind.fakeArtist.rawValue ? (try? FakeArtistState(from: decoder)) : nil
        passThePlate = game == GameKind.passThePlate.rawValue ? (try? PassThePlateState(from: decoder)) : nil
        fireworks = game == GameKind.fireworks.rawValue ? (try? FireworksState(from: decoder)) : nil
        manhunt = game == GameKind.manhunt.rawValue ? (try? ManhuntState(from: decoder)) : nil
        homestead = game == GameKind.homestead.rawValue ? (try? HomesteadState(from: decoder)) : nil
        azul = game == GameKind.azul.rawValue ? (try? AzulState(from: decoder)) : nil
        codenames = game == GameKind.codenames.rawValue ? (try? CodenamesState(from: decoder)) : nil
        durable = (try? c.decodeIfPresent(Bool.self, forKey: .durable)) ?? false
        pace = GamePace.from((try? c.decodeIfPresent(String.self, forKey: .pace)) ?? nil)
        version = (try? c.decodeIfPresent(Int.self, forKey: .version)) ?? nil
        closedBy = (try? c.decodeIfPresent(String.self, forKey: .closedBy)) ?? nil
    }

    var isHost: Bool { !meId.isEmpty && meId == hostId }
    var me: GamePlayer? { players.first { $0.id == meId } }
    var host: GamePlayer? { players.first { $0.id == hostId } }
    /// Everyone still in: joined players, host included.
    var playing: [GamePlayer] { players.filter(\.joined) }
    var solo: Bool { players.count <= 1 }
    /// Everyone else still in — Wordle's strip of other players.
    var others: [GamePlayer] { playing.filter { $0.id != meId } }
    var kind: GameKind? { GameKind(rawValue: game) }

    func name(of id: String) -> String {
        players.first { $0.id == id }?.name ?? standings?.first { $0.id == id }?.name ?? "Someone"
    }
}

/// `{ room }` — the answer to a create, an action or a snapshot.
struct GameRoomEnvelope: Decodable {
    let room: GameRoom
}

/// A stream frame. Only `room` frames are acted on.
struct GameStreamFrame: Decodable {
    let type: String
    let room: GameRoom?
}

// MARK: - Request bodies

/// `POST /api/native/games`. Nil fields are left out of the JSON.
struct CreateGameBody: Encodable, Equatable {
    var game: String = "tap-duel"
    let difficulty: String
    let invite: [String]
    /// Quiz Night: what about (nil = jkai picks), and who for.
    var topic: String? = nil
    var audience: String? = nil
    /// Quiz Night GCSE revision: `mode: "gcse"`, a subject id and an exam board.
    var mode: String? = nil
    var subject: String? = nil
    var board: String? = nil
    /// Boggle: tiles a side (4–6), seconds on the clock, classic | every.
    var size: Int? = nil
    var seconds: Int? = nil
    var scoring: String? = nil
    /// Categories: 6, 8 or 10 on the card (`seconds` as Boggle's).
    var categoryCount: Int? = nil
    /// Liar's Dice: dice each (3 | 5).
    var dice: Int? = nil
    /// Draw & Guess: times round the table (1 | 2); `seconds` is a drawing's clock.
    var turnsEach: Int? = nil
    /// Marble Race: the course from Marbler's pack.
    var course: MarbleRaceState.Course? = nil
    /// Odd Artist Out: rounds in the game (3 | 5).
    var rounds: Int? = nil
    /// Manhunt: the circle's radius in metres (250–2000) and the game's length
    /// in minutes (15–60). The centre is sent from the lobby (`area`).
    var radius: Int? = nil
    var minutes: Int? = nil
    /// Homestead: the island size (`auto` | `standard` | `large`).
    var island: String? = nil
    /// Azul: `phones` | `tv` — whether the host means to put the table on a TV board.
    var table: String? = nil
    /// Hometowns: the county — its name, rivalry, Regional Day hour and mishaps (§10.12 F7).
    var county: HometownsCountySetup? = nil
    /// A durable game's pace (`live` | `async`) and, over days, hours a turn
    /// (12 | 24 | 48). Sent only for a game the lobby lists in `paces`.
    var pace: String? = nil
    var deadlineHours: Int? = nil
}

/// `POST /api/native/games/<id>`. Nil fields are left out of the JSON.
struct GameActionBody: Encodable {
    let action: String
    var round: Int? = nil
    var reactionMs: Int? = nil
    var early: Bool? = nil
    /// Wordle Race: `{action:"guess", word}`.
    var word: String? = nil
    /// Quiz Night: `{action:"answer", question:<index>, choice:0-3}`.
    var question: Int? = nil
    var choice: Int? = nil
    /// Quick Maths Sprint: `{action:"answer", index:<my current>, value:<int>}`.
    var index: Int? = nil
    var value: Int? = nil
    /// Sequence Memory: `{action:"attempt", round, taps:[tile,…]}`.
    var taps: [Int]? = nil
    /// Boggle: `{action:"word", word, path:[tile,…]}` — the tiles traced.
    var path: [Int]? = nil
    /// Categories: `{action:"answer", index, text}` and
    /// `{action:"veto"|"unveto", playerId, index}`.
    var text: String? = nil
    var playerId: String? = nil
    /// Liar's Dice: `{action:"bid", quantity, face}` (`liar` takes nothing).
    var quantity: Int? = nil
    var face: Int? = nil
    /// Draw & Guess: `pick {index}`; `stroke {id, color, width, points:[[x,y],…]}`;
    /// `undo`; `clear`; `guess {text}` (`text` as Categories'). `since` is the
    /// drawing revision this phone holds, so the answer carries only the changes after it.
    var id: Int? = nil
    var color: String? = nil
    var width: Int? = nil
    var points: [[Int]]? = nil
    var since: Int? = nil
    /// The host asking more people into the lobby: `{action:"invite", invite:[playerId]}`.
    var invite: [String]? = nil
    /// Marble Race: `back {marble}`; `finish {order:[marble,…]}`, first home first.
    var marble: Int? = nil
    var order: [Int]? = nil
    /// Chess: `move {from:"e2", to:"e4", promotion?:"q"|"r"|"b"|"n"}`; `resign` and
    /// `draw` (offer, or accept the other side's) take nothing.
    var from: String? = nil
    var to: String? = nil
    var promotion: String? = nil
    /// Secret Mission: `propose {team:[playerId]}`, `vote {approve}`, `play {card:"succeed"|"sabotage"}`;
    /// `guess {playerId}` (as Categories' `playerId`) and `ready` take the rest.
    var team: [String]? = nil
    var approve: Bool? = nil
    /// Secret Mission's `"succeed"`/`"sabotage"` or a Fireworks card id: see `ActionCard`.
    var card: ActionCard? = nil
    /// One Clue: `{action:"clue", text, lock:true}` locks my clue in; without it, a draft.
    var lock: Bool? = nil
    /// Odd Artist Out: `stroke {points, end?}` (`points` as Draw & Guess's; `end` lifts the
    /// finger and ends the turn); `vote {playerId}`; `guess {text}`.
    var end: Bool? = nil
    /// Pass the Plate: `pick {cards:[uid]}`, or two uids with a serving spoon.
    var cards: [Int]? = nil
    /// Fireworks: `hint {to, colour}` or `hint {to, rank}` (`to` as Chess's field, a
    /// player id here); `play {card}` and `discard {card}`, a card id from my hand.
    var colour: String? = nil
    var rank: Int? = nil
    /// Manhunt: `position {lat, lng, accuracy, at}` (at: server epoch ms);
    /// `area {lat, lng, radius?, minutes?}` from the host's lobby; `runner
    /// {playerId?}` (`playerId` as Categories'); `catch` and `confirm` take nothing.
    var lat: Double? = nil
    var lng: Double? = nil
    var accuracy: Double? = nil
    var at: Double? = nil
    var radius: Int? = nil
    var minutes: Int? = nil
    /// Azul: `take {source:"centre"|<factory>, colour, line:<0-4>|"floor"}`
    /// (`colour` as Fireworks'). Either kind of value: see `ActionCard`.
    var source: ActionCard? = nil
    var line: ActionCard? = nil
    /// A game with a TV board: `screen {code}`, the four letters the TV shows.
    var code: String? = nil
}

/// The `card` an action posts: a name in Secret Mission (`"succeed"` or
/// `"sabotage"`), a card id from my hand in Fireworks. Both games post the
/// same key, so one field carries either; a literal of either kind works.
/// Azul's `source` (`"centre"` or a factory) and `line` (an index or
/// `"floor"`) are the same either-or, and use it too.
enum ActionCard: Encodable, Equatable, ExpressibleByStringLiteral, ExpressibleByIntegerLiteral {
    case named(String)
    case id(Int)

    init(stringLiteral value: String) { self = .named(value) }
    init(integerLiteral value: Int) { self = .id(value) }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .named(let name): try c.encode(name)
        case .id(let id): try c.encode(id)
        }
    }
}

enum GameNames {
    /// The app's name for a game; for one this build does not know, the
    /// site's (learned from a TV party's list), else the id capitalised —
    /// "snap-happy" is "Snap Happy".
    static func title(_ game: String) -> String {
        GameKind(rawValue: game)?.title ?? TVPartyTitles.title(game) ?? capitalised(game)
    }

    static func capitalised(_ game: String) -> String {
        game.replacingOccurrences(of: "-", with: " ").capitalized
    }

    /// "Sam", "Sam and Robin", "John, Sam and Robin".
    static func list(_ names: [String]) -> String {
        switch names.count {
        case 0: return ""
        case 1: return names[0]
        default: return names.dropLast().joined(separator: ", ") + " and " + names[names.count - 1]
        }
    }
}

import Foundation

// MARK: - Demo games
//
// `-SRDemo` answers for `/api/native/games*`. Synthetic throughout — the
// repository is public. Two family members to invite (Sam, Robin), one
// invitation from Sam, one lobby of Alex's own that Sam has joined and
// Robin has not answered, and one Wordle Race of Sam's half played — Alex
// three rows in, Sam two (colours only), Robin solved. Quiz Night: an invite
// from Robin (with its `about` line), one quiz of Alex's on a question and one
// of Sam's on a reveal, so both screens can be shot. Anagram Blitz, Quick
// Maths Sprint and Sequence Memory: one room each, mid-play — Alex's word list
// and the tiles, Alex's problem and keypad on a bonus streak, and a Sequence
// Memory round waiting on Alex's taps with Robin already out. Boggle: a 4×4
// mid-play with a word half traced, and one finished with a shared word
// crossed out and a missed word lit. Categories: a card of eight mid-play
// with a half-typed answer on the wrong letter, and a review with a shared
// answer, a wrong letter and an answer Alex has vetoed out. Liar's Dice:
// Alex's turn to bid over a timed-out raise of Sam's, a call with every cup
// up, and a finished game. Draw & Guess: one of Sam's mid-drawing with Alex
// guessing (a close guess of Alex's own in the feed), and one where Alex is
// drawing. Odd Artist Out: Alex's line to draw as an artist, a vote with Alex
// the fake, and a reveal. Durable rooms: two Homestead games over days in
// "Your games", one Alex's move and one waiting for Sam, and `paces` offering
// Homestead over days. Azul: Alex's turn mid-round and a finished game
// (`AzulDemoFixtures.swift`). Codenames: a lobby, Alex as a spymaster with
// the clue to give, Alex guessing as an operative, and a finished game
// (`CodenamesDemoFixtures.swift`). `screens` offers the TV board for Azul,
// Quiz Night and Codenames. The room stream has no fixture and 404s, which is
// the fallback the room screen must survive: it re-reads the snapshot.

extension SRDemoFixtures {

    static let demoLobbyRoom = "g_demo_lobby"
    static let demoInviteRoom = "g_demo_invite"
    /// A lobby of Sam's that Alex is not in: what a parent's "Close" is for.
    static let demoSamLobbyRoom = "g_demo_lobby_sam"
    static let demoWordleRoom = "g_demo_wordle"
    static let demoQuizRoom = "g_demo_quiz"
    static let demoQuizRevealRoom = "g_demo_quiz_reveal"
    static let demoQuizInviteRoom = "g_demo_quiz_invite"
    static let demoAnagramRoom = "g_demo_anagram"
    static let demoSprintRoom = "g_demo_sprint"
    static let demoMemoryRoom = "g_demo_memory"
    static let demoBoggleRoom = "g_demo_boggle"
    static let demoBoggleDoneRoom = "g_demo_boggle_done"
    static let demoCategoriesRoom = "g_demo_categories"
    static let demoCategoriesReviewRoom = "g_demo_categories_review"
    static let demoLiarsRoom = "g_demo_liars"
    static let demoLiarsRevealRoom = "g_demo_liars_reveal"
    static let demoLiarsDoneRoom = "g_demo_liars_done"
    static let demoDrawGuessRoom = "g_demo_drawguess"
    static let demoDrawGuessMineRoom = "g_demo_drawguess_mine"
    static let demoChessRoom = "g_demo_chess"
    static let demoChessDoneRoom = "g_demo_chess_done"
    static let demoMissionVotingRoom = "g_demo_mission_vote"
    static let demoMissionRoom = "g_demo_mission"
    static let demoMissionDoneRoom = "g_demo_mission_done"
    static let demoFakeArtistRoom = "g_demo_fakeartist"
    static let demoFakeArtistVoteRoom = "g_demo_fakeartist_vote"
    static let demoFakeArtistRevealRoom = "g_demo_fakeartist_reveal"
    static let demoPlateRoom = "g_demo_plate"
    static let demoPlateDoneRoom = "g_demo_plate_done"
    static let demoFireworksRoom = "g_demo_fireworks"
    static let demoFireworksDoneRoom = "g_demo_fireworks_done"
    static let demoManhuntRoom = "g_demo_manhunt"
    static let demoManhuntDoneRoom = "g_demo_manhunt_done"
    /// Durable rooms played over days: one waiting on Alex, one on Sam.
    static let demoDurableMineRoom = "g_demo_homestead_mine"
    static let demoDurableWaitingRoom = "g_demo_homestead_waiting"

    static func gamesRoute(method: String, parts: [String], body: Data?, clock: DemoClock) -> String? {
        // parts: ["api", "native", "games", ...]
        let rest = Array(parts.dropFirst(3))
        // The family's game ideas, before `/games/<id>` takes "suggestions" for a room.
        if rest.first == "suggestions" { return gameSuggestions(method: method, body: body, clock: clock) }
        if rest.first == "daily" { return dailyGame(method: method, body: body, clock: clock) }
        switch (method, rest.count) {
        case ("GET", 0):
            return gamesLobby(clock)
        case ("POST", 0):
            let fields = body.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            let invited = (fields?["invite"] as? [String]) ?? []
            let game = (fields?["game"] as? String) ?? "tap-duel"
            if game == "quiz-night" {
                return "{\"room\": \(quizLobby(id: "g_demo_new", fields: fields ?? [:], invited: invited, clock: clock))}"
            }
            return "{\"room\": \(gameRoom(id: "g_demo_new", hostIsMe: true, meJoined: true, invited: invited, game: game, clock: clock))}"
        case ("GET", 1):
            return "{\"room\": \(demoRoom(id: rest[0], meJoined: true, clock: clock))}"
        case ("POST", 1):
            // Every action answers with the room as if it took: joined.
            return "{\"room\": \(demoRoom(id: rest[0], meJoined: true, clock: clock))}"
        default:
            // `/stream` included: a 404, on purpose.
            return nil
        }
    }

    static func ms(_ date: Date) -> String { String(Int64(date.timeIntervalSince1970 * 1000)) }

    /// The Wordle Race room, left out of the lobby for the App Store
    /// screenshots (`-SRStoreShots`): "Wordle" is another company's mark.
    static var storeShotsSkipsWordle: Bool { SRDemo.isStoreShots }
    static let wordleLobbyRow = #"{"id": "g_demo_wordle", "game": "wordle-race", "phase": "playing", "hostName": "Sam"},"#
    /// Boggle's two rooms, left out of the store shots for the same reason
    /// ("Boggle" is Hasbro's). First in the list, so the showcase reaches them.
    static let boggleLobbyRows = #"""
    {"id": "g_demo_boggle", "game": "boggle", "phase": "playing", "hostName": "Alex"},
                       {"id": "g_demo_boggle_done", "game": "boggle", "phase": "finished", "hostName": "Sam"},
    """#

    /// Categories' two rooms, left out of the store shots so those stay as
    /// they were approved. First in the list, so the showcase reaches them.
    static let categoriesLobbyRows = #"""
    {"id": "g_demo_categories", "game": "categories", "phase": "playing", "hostName": "Alex"},
                       {"id": "g_demo_categories_review", "game": "categories", "phase": "review", "hostName": "Sam"},
    """#

    /// Liar's Dice's three rooms: bidding (Alex's turn), a reveal, finished.
    /// Left out of the store shots too, as Categories' are.
    static let liarsLobbyRows = #"""
    {"id": "g_demo_liars", "game": "liars-dice", "phase": "bidding", "hostName": "Alex"},
                       {"id": "g_demo_liars_reveal", "game": "liars-dice", "phase": "reveal", "hostName": "Sam"},
                       {"id": "g_demo_liars_done", "game": "liars-dice", "phase": "finished", "hostName": "Alex"},
    """#

    /// Chess's two rooms: Alex to move in a Ruy Lopez, and a finished Fool's
    /// mate. Left out of the store shots, as Categories' are.
    static let chessLobbyRows = #"""
    {"id": "g_demo_chess", "game": "chess", "phase": "playing", "hostName": "Alex"},
                       {"id": "g_demo_chess_done", "game": "chess", "phase": "finished", "hostName": "Sam"},
    """#

    /// Secret Mission's three rooms: a vote, Alex's card on a mission (as a
    /// spy), and a finished game the Tracker stole. Left out of the store shots.
    static let missionLobbyRows = #"""
    {"id": "g_demo_mission_vote", "game": "mission", "phase": "voting", "hostName": "Sam"},
                       {"id": "g_demo_mission", "game": "mission", "phase": "mission", "hostName": "Alex"},
                       {"id": "g_demo_mission_done", "game": "mission", "phase": "finished", "hostName": "Alex"},
    """#

    /// Odd Artist Out's three rooms: Alex's line to draw, a vote with Alex the
    /// fake, and a reveal. Left out of the store shots, as Chess's are.
    static let fakeArtistLobbyRows = #"""
    {"id": "g_demo_fakeartist", "game": "fake-artist", "phase": "drawing", "hostName": "Alex"},
                       {"id": "g_demo_fakeartist_vote", "game": "fake-artist", "phase": "voting", "hostName": "Sam"},
                       {"id": "g_demo_fakeartist_reveal", "game": "fake-artist", "phase": "reveal", "hostName": "Robin"},
    """#

    /// Pass the Plate's two rooms: Alex choosing in round 2, and a finished
    /// game. Left out of the store shots, as Categories' are.
    static let plateLobbyRows = #"""
    {"id": "g_demo_plate", "game": "pass-the-plate", "phase": "picking", "hostName": "Alex"},
                       {"id": "g_demo_plate_done", "game": "pass-the-plate", "phase": "finished", "hostName": "Sam"},
    """#

    /// Fireworks' two rooms: Alex's turn mid-show (easy, so Alex's cards say
    /// what they could be), and a finished hard show. Left out of the store
    /// shots, as Categories' are.
    static let fireworksLobbyRows = #"""
    {"id": "g_demo_fireworks", "game": "fireworks", "phase": "playing", "hostName": "Alex"},
                       {"id": "g_demo_fireworks_done", "game": "fireworks", "phase": "finished", "hostName": "Sam"},
    """#

    /// Manhunt's two rooms: Alex hunting with a ping on the map, and a
    /// finished hunt Robin caught. Left out of the store shots, as Chess's are.
    static let manhuntLobbyRows = #"""
    {"id": "g_demo_manhunt", "game": "manhunt", "phase": "hunt", "hostName": "Alex"},
                       {"id": "g_demo_manhunt_done", "game": "manhunt", "phase": "finished", "hostName": "Alex"},
    """#

    /// Two Homestead games over days (`pace: async`), for "Your games": Alex
    /// to move with 21 hours left, and one waiting for Sam. Left out of the
    /// store shots, as Categories' are. Their boards come from
    /// `HomesteadDemoFixtures.homesteadRoom`.
    static func durableLobbyRows(_ now: Date) -> String {
        """
        {"id": \(s(demoDurableMineRoom)), "game": "homestead", "phase": "playing", "hostName": "Sam",
                        "durable": true, "pace": "async", "myTurn": true, "waitingFor": ["Alex"],
                        "dueAt": \(ms(now.addingTimeInterval(21 * 3600 + 600))), "updatedAt": \(ms(now.addingTimeInterval(-3 * 3600)))},
                       {"id": \(s(demoDurableWaitingRoom)), "game": "homestead", "phase": "playing", "hostName": "Alex",
                        "durable": true, "pace": "async", "myTurn": false, "waitingFor": ["Sam"],
                        "dueAt": \(ms(now.addingTimeInterval(30 * 3600))), "updatedAt": \(ms(now.addingTimeInterval(-1 * 3600)))},
        """
    }

    static func gamesLobby(_ clock: DemoClock) -> String {
        let now = clock.now
        return """
        {"me": {"id": "p_alex", "name": "Alex"},
         "players": [{"id": "p_sam", "name": "Sam"}, {"id": "p_robin", "name": "Robin"}],
         "invites": [{"roomId": \(s(demoInviteRoom)), "game": "tap-duel", "difficulty": "medium", "hostName": "Sam",
                      "players": ["Sam", "Robin", "Alex"], "expiresAt": \(ms(now.addingTimeInterval(150))), "about": null},
                     {"roomId": \(s(demoQuizInviteRoom)), "game": "quiz-night", "difficulty": "easy", "hostName": "Robin",
                      "players": ["Robin", "Alex"], "expiresAt": \(ms(now.addingTimeInterval(170))),
                      "about": "The Solar System · for kids"}],
         "rooms": [\(hometownsLobbyRows(now))
                   \(storeShotsSkipsWordle ? "" : durableLobbyRows(now))
                   \(storeShotsSkipsWordle ? "" : missionLobbyRows)
                   \(storeShotsSkipsWordle ? "" : chessLobbyRows)
                   \(storeShotsSkipsWordle ? "" : oneClueLobbyRows)
                   \(storeShotsSkipsWordle ? "" : fakeArtistLobbyRows)
                   \(storeShotsSkipsWordle ? "" : plateLobbyRows)
                   \(storeShotsSkipsWordle ? "" : azulLobbyRows)
                   \(storeShotsSkipsWordle ? "" : codenamesLobbyRows)
                   \(storeShotsSkipsWordle ? "" : fireworksLobbyRows)
                   \(storeShotsSkipsWordle ? "" : manhuntLobbyRows)
                   \(storeShotsSkipsWordle ? "" : categoriesLobbyRows)
                   \(storeShotsSkipsWordle ? "" : boggleLobbyRows)
                   \(storeShotsSkipsWordle ? "" : liarsLobbyRows)
                   {"id": \(s(demoDrawGuessRoom)), "game": "draw-guess", "phase": "drawing", "hostName": "Sam"},
                   {"id": \(s(demoDrawGuessMineRoom)), "game": "draw-guess", "phase": "drawing", "hostName": "Alex"},
                   {"id": \(s(demoLobbyRoom)), "game": "tap-duel", "phase": "lobby", "hostName": "Alex"},
                   \(storeShotsSkipsWordle ? "" : wordleLobbyRow)
                   {"id": \(s(demoQuizRoom)), "game": "quiz-night", "phase": "question", "hostName": "Alex"},
                   {"id": \(s(demoQuizRevealRoom)), "game": "quiz-night", "phase": "reveal", "hostName": "Sam"},
                   {"id": \(s(demoAnagramRoom)), "game": "anagram-blitz", "phase": "playing", "hostName": "Alex"},
                   {"id": \(s(demoSprintRoom)), "game": "maths-sprint", "phase": "playing", "hostName": "Robin"},
                   \(storeShotsSkipsWordle ? "" : homesteadLobbyRows)
                   {"id": \(s(demoMemoryRoom)), "game": "sequence-memory", "phase": "input", "hostName": "Sam"}],
         "paces": {"homestead": ["live", "async"], "hometowns": ["async"], "azul": ["live", "async"]},
         "screens": ["azul", "quiz-night", "codenames"],
         \(parentLobbies(now))
         "serverNow": \(ms(now))}
        """
    }

    /// Alex is a parent in the showcase: every open lobby, to close one —
    /// Alex's own Tap Duel and a Chess lobby of Sam's that Alex is not in. Not
    /// in the store shots (approved without it) or as the demo family member.
    static func parentLobbies(_ now: Date) -> String {
        guard !storeShotsSkipsWordle, !SRDemo.isMember else { return #""parent": false,"# }
        return """
        "parent": true,
         "openLobbies": [{"id": \(s(demoLobbyRoom)), "game": "tap-duel", "hostName": "Alex", "players": ["Alex", "Sam"],
                          "invited": ["Robin"], "expiresAt": \(ms(now.addingTimeInterval(140))), "mine": true},
                         {"id": \(s(demoSamLobbyRoom)), "game": "chess", "hostName": "Sam", "players": ["Sam"],
                          "invited": ["Robin"], "expiresAt": \(ms(now.addingTimeInterval(95))), "mine": false}],
        """
    }

    /// The family's game ideas: three on the list, one of them Alex's. A
    /// suggestion or a +1 answers with the list as if it took.
    static func gameSuggestions(method: String, body: Data?, clock: DemoClock) -> String {
        let fields = body.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
        let at = ms(clock.date(minutesAgo: 60 * 26))
        var rows = [
            #"{"id": "s_demo_lander", "name": "Moon lander", "note": "Tilt the phone to land gently.", "by": "Sam", "at": \#(at), "votes": 3, "voted": true, "mine": false}"#,
            #"{"id": "s_demo_kart", "name": "Kart race", "note": "Everyone on their own phone, same track.", "by": "Robin", "at": \#(at), "votes": 2, "voted": false, "mine": false}"#,
            #"{"id": "s_demo_snakes", "name": "Snakes and ladders", "note": "", "by": "Alex", "at": \#(at), "votes": 1, "voted": true, "mine": true}"#,
        ]
        if method == "POST", let name = fields["name"] as? String, !name.isEmpty {
            let safe = name.replacingOccurrences(of: "\\", with: "").replacingOccurrences(of: "\"", with: "")
            rows.append(#"{"id": "s_demo_new", "name": "\#(safe)", "note": "", "by": "Alex", "at": \#(ms(clock.now)), "votes": 1, "voted": true, "mine": true}"#)
        }
        return #"{"suggestions": [\#(rows.joined(separator: ", "))], "parent": \#(SRDemo.isMember ? "false" : "true")}"#
    }

    static func demoRoom(id: String, meJoined: Bool, clock: DemoClock) -> String {
        if let homestead = homesteadRoom(id: id, clock: clock) { return homestead }
        if let county = hometownsRoom(id: id, clock: clock) { return county }
        if let azul = azulRoom(id: id, clock: clock) { return azul }
        if let codenames = codenamesRoom(id: id, clock: clock) { return codenames }
        if id == demoWordleRoom { return wordleRoom(clock) }
        if id == demoQuizRoom { return quizRoom(reveal: false, clock: clock) }
        if id == demoQuizRevealRoom { return quizRoom(reveal: true, clock: clock) }
        if id == demoAnagramRoom { return anagramRoom(clock) }
        if id == demoSprintRoom { return sprintRoom(clock) }
        if id == demoMemoryRoom { return memoryRoom(clock) }
        if id == demoBoggleRoom { return boggleRoom(finished: false, clock: clock) }
        if id == demoBoggleDoneRoom { return boggleRoom(finished: true, clock: clock) }
        if id == demoCategoriesRoom { return categoriesRoom(review: false, clock: clock) }
        if id == demoCategoriesReviewRoom { return categoriesRoom(review: true, clock: clock) }
        if id == demoLiarsRoom { return liarsRoom(.bidding, clock: clock) }
        if id == demoLiarsRevealRoom { return liarsRoom(.reveal, clock: clock) }
        if id == demoLiarsDoneRoom { return liarsRoom(.finished, clock: clock) }
        if id == demoChessRoom { return chessRoom(finished: false, clock: clock) }
        if id == demoChessDoneRoom { return chessRoom(finished: true, clock: clock) }
        if id == demoMissionVotingRoom { return missionRoom("voting", clock: clock) }
        if id == demoMissionRoom { return missionRoom("mission", clock: clock) }
        if id == demoMissionDoneRoom { return missionRoom("finished", clock: clock) }
        if let room = oneClueDemoRoom(id: id, clock: clock) { return room }
        if id == demoFakeArtistRoom { return fakeArtistRoom(.drawing, clock: clock) }
        if id == demoFakeArtistVoteRoom { return fakeArtistRoom(.voting, clock: clock) }
        if id == demoFakeArtistRevealRoom { return fakeArtistRoom(.reveal, clock: clock) }
        if id == demoPlateRoom { return plateRoom(finished: false, clock: clock) }
        if id == demoPlateDoneRoom { return plateRoom(finished: true, clock: clock) }
        if id == demoFireworksRoom { return fireworksRoom(finished: false, clock: clock) }
        if id == demoFireworksDoneRoom { return fireworksRoom(finished: true, clock: clock) }
        if id == demoManhuntRoom { return manhuntRoom(finished: false, clock: clock) }
        if id == demoManhuntDoneRoom { return manhuntRoom(finished: true, clock: clock) }
        if id == demoDrawGuessRoom { return drawGuessRoom(mine: false, clock: clock) }
        if id == demoDrawGuessMineRoom { return drawGuessRoom(mine: true, clock: clock) }
        if id == demoQuizInviteRoom {
            return quizLobby(id: id, fields: ["topic": "space", "audience": "kids", "difficulty": "easy"],
                             invited: [], hostIsMe: false, meJoined: meJoined, prep: "writing", clock: clock)
        }
        if id == demoInviteRoom {
            return gameRoom(id: id, hostIsMe: false, meJoined: meJoined, invited: [], clock: clock)
        }
        return gameRoom(id: id, hostIsMe: true, meJoined: true, invited: ["p_robin"], clock: clock)
    }

    /// A lobby. Hosted by Alex (Sam in, `invited` waiting), or by Sam with Alex
    /// invited or joined.
    static func gameRoom(id: String, hostIsMe: Bool, meJoined: Bool, invited: [String],
                         game: String = "tap-duel", clock: DemoClock) -> String {
        let now = clock.now
        let players: [String]
        if hostIsMe {
            var rows = [#"{"id": "p_alex", "name": "Alex", "status": "joined", "score": 0, "isHost": true}"#]
            if id == demoLobbyRoom {
                rows.append(#"{"id": "p_sam", "name": "Sam", "status": "joined", "score": 0, "isHost": false}"#)
            }
            for person in invited {
                let name = person == "p_sam" ? "Sam" : person == "p_robin" ? "Robin" : "Kit"
                rows.append("{\"id\": \(s(person)), \"name\": \(s(name)), \"status\": \"invited\", \"score\": 0, \"isHost\": false}")
            }
            players = rows
        } else {
            players = [
                #"{"id": "p_sam", "name": "Sam", "status": "joined", "score": 0, "isHost": true}"#,
                #"{"id": "p_robin", "name": "Robin", "status": "invited", "score": 0, "isHost": false}"#,
                "{\"id\": \"p_alex\", \"name\": \"Alex\", \"status\": \(s(meJoined ? "joined" : "invited")), \"score\": 0, \"isHost\": false}",
            ]
        }
        return """
        {"id": \(s(id)), "game": \(s(game)), "difficulty": \(s(hostIsMe ? "easy" : "medium")), "phase": "lobby",
         "hostId": \(s(hostIsMe ? "p_alex" : "p_sam")), "meId": "p_alex", "rounds": 5,
         "players": \(list(players)),
         "phaseEndsAt": \(ms(now.addingTimeInterval(160))), "round": null, "standings": null, "winnerIds": [],
         "serverNow": \(ms(now))}
        """
    }

    /// Wordle Race, medium, 88 seconds in. The word is GRAPE, which the room
    /// does not say (`secret` is null until finished). Alex: PEARL, CREPE,
    /// DRAPE. Sam: two rows, colours only. Robin: solved in four.
    static func wordleRoom(_ clock: DemoClock) -> String {
        let now = clock.now
        func row(_ word: String?, _ marks: String) -> String {
            let names = marks.map { mark -> String in
                switch mark {
                case "g": return "\"correct\""
                case "y": return "\"present\""
                default: return "\"absent\""
                }
            }
            return "{\"word\": \(s(word)), \"marks\": \(list(names))}"
        }
        let john = [row("pearl", "yygyx"), row("crepe", "xgxgg"), row("drape", "xgggg")]
        let sam = [row(nil, "xyxxg"), row(nil, "ggxxg")]
        let robin = [row(nil, "xxyxg"), row(nil, "xgyxg"), row(nil, "xggxg"), row(nil, "ggggg")]
        return """
        {"id": \(s(demoWordleRoom)), "game": "wordle-race", "difficulty": "medium", "phase": "playing",
         "hostId": "p_sam", "meId": "p_alex",
         "wordLength": 5, "maxGuesses": 6, "timeLimitMs": 240000, "hardMode": false,
         "startedAt": \(ms(now.addingTimeInterval(-88))),
         "phaseEndsAt": \(ms(now.addingTimeInterval(152))),
         "players": [
           {"id": "p_sam", "name": "Sam", "status": "joined", "isHost": true,
            "guessCount": 2, "solved": false, "done": false, "solveMs": null, "rows": \(list(sam))},
           {"id": "p_alex", "name": "Alex", "status": "joined", "isHost": false,
            "guessCount": 3, "solved": false, "done": false, "solveMs": null, "rows": \(list(john))},
           {"id": "p_robin", "name": "Robin", "status": "joined", "isHost": false,
            "guessCount": 4, "solved": true, "done": true, "solveMs": 83000, "rows": \(list(robin))}
         ],
         "keyboard": {"p": "correct", "e": "correct", "a": "correct", "r": "correct",
                      "l": "absent", "c": "absent", "d": "absent"},
         "secret": null, "standings": null, "winnerIds": [],
         "serverNow": \(ms(now))}
        """
    }

    // MARK: Quiz Night

    static func quizPlayer(_ id: String, _ name: String, status: String = "joined", score: Int, host: Bool) -> String {
        "{\"id\": \(s(id)), \"name\": \(s(name)), \"status\": \(s(status)), \"score\": \(score), \"isHost\": \(host)}"
    }

    /// A quiz lobby — a new one of Alex's (questions ready), or Robin's
    /// invitation with jkai still writing.
    static func quizLobby(id: String, fields: [String: Any], invited: [String], hostIsMe: Bool = true,
                          meJoined: Bool = true, prep: String = "ready", clock: DemoClock) -> String {
        let now = clock.now
        let topic = (fields["topic"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        let audience = (fields["audience"] as? String) ?? "family"
        let difficulty = (fields["difficulty"] as? String) ?? "easy"
        let seconds = difficulty == "hard" ? 10 : difficulty == "medium" ? 15 : 20
        let title: String? = prep == "ready" ? (topic.map { $0.prefix(1).uppercased() + $0.dropFirst() } ?? "Famous Bridges") : nil
        var players: [String]
        if hostIsMe {
            players = [quizPlayer("p_alex", "Alex", score: 0, host: true)]
            for person in invited {
                let name = person == "p_sam" ? "Sam" : person == "p_robin" ? "Robin" : "Kit"
                players.append(quizPlayer(person, name, status: "invited", score: 0, host: false))
            }
        } else {
            players = [quizPlayer("p_robin", "Robin", score: 0, host: true),
                       quizPlayer("p_alex", "Alex", status: meJoined ? "joined" : "invited", score: 0, host: false)]
        }
        return """
        {"id": \(s(id)), "game": "quiz-night", "difficulty": \(s(difficulty)), "audience": \(s(audience)),
         "topic": \(s(topic)), "title": \(s(title)), "phase": "lobby", "prep": \(s(prep)), "prepError": null,
         "hostId": \(s(hostIsMe ? "p_alex" : "p_robin")), "meId": "p_alex", "questionCount": 10, "timeMs": \(seconds * 1000),
         "players": \(list(players)),
         "phaseEndsAt": \(ms(now.addingTimeInterval(170))), "question": null, "standings": null, "winnerIds": [],
         "serverNow": \(ms(now))}
        """
    }

    /// The Solar System, for kids, easy. On a question (Alex's quiz, question
    /// 3, Sam has answered, Alex has not) or on a reveal (Sam's quiz,
    /// question 4, everybody's picks and the explanation).
    static func quizRoom(reveal: Bool, clock: DemoClock) -> String {
        let now = clock.now
        let question: String
        let players: [String]
        if reveal {
            players = [quizPlayer("p_sam", "Sam", score: 1480, host: true),
                       quizPlayer("p_alex", "Alex", score: 2930, host: false),
                       quizPlayer("p_robin", "Robin", score: 2210, host: false)]
            question = """
            {"index": 3, "prompt": "Which planet is known as the Red Planet?",
             "options": ["Venus", "Mars", "Jupiter", "Mercury"], "startsAt": \(ms(now.addingTimeInterval(-9))),
             "answeredIds": ["p_sam", "p_alex", "p_robin"], "myChoice": 1, "answerIndex": 1,
             "explain": "Iron oxide — rust — in its dust and rocks gives Mars its colour.",
             "picks": [{"playerId": "p_sam", "choice": 0, "points": 0, "ms": 6100},
                       {"playerId": "p_alex", "choice": 1, "points": 812, "ms": 3760},
                       {"playerId": "p_robin", "choice": 1, "points": 655, "ms": 6900}]}
            """
        } else {
            players = [quizPlayer("p_alex", "Alex", score: 1420, host: true),
                       quizPlayer("p_sam", "Sam", score: 910, host: false),
                       quizPlayer("p_robin", "Robin", score: 1265, host: false)]
            question = """
            {"index": 2, "prompt": "How many planets are there in our solar system?",
             "options": ["Seven", "Eight", "Nine", "Ten"], "startsAt": \(ms(now.addingTimeInterval(-8))),
             "answeredIds": ["p_sam"], "myChoice": null, "answerIndex": null, "explain": null, "picks": []}
            """
        }
        return """
        {"id": \(s(reveal ? demoQuizRevealRoom : demoQuizRoom)), "game": "quiz-night", "difficulty": "easy",
         "audience": "kids", "topic": "space", "title": "The Solar System",
         "phase": \(s(reveal ? "reveal" : "question")), "prep": "ready", "prepError": null,
         "hostId": \(s(reveal ? "p_sam" : "p_alex")), "meId": "p_alex", "questionCount": 10, "timeMs": 20000,
         "players": \(list(players)),
         "phaseEndsAt": \(ms(now.addingTimeInterval(reveal ? 3 : 12))),
         "question": \(question),
         "standings": null, "winnerIds": [],
         "serverNow": \(ms(now))}
        """
    }

    // MARK: Anagram Blitz, Quick Maths Sprint, Sequence Memory

    /// Anagram Blitz, medium, 46 seconds in. The letters are PAINTER's,
    /// shuffled; the room does not say so (`seed` is null until finished).
    /// Alex has five words; Sam and Robin are a count and a score.
    static func anagramRoom(_ clock: DemoClock) -> String {
        let now = clock.now
        func word(_ w: String, _ points: Int) -> String { "{\"word\": \(s(w)), \"points\": \(points), \"unique\": null}" }
        let john = [word("paint", 4), word("rate", 2), word("pier", 2), word("train", 4), word("nip", 1)]
        return """
        {"id": \(s(demoAnagramRoom)), "game": "anagram-blitz", "difficulty": "medium", "phase": "playing",
         "hostId": "p_alex", "meId": "p_alex",
         "letterCount": 7, "minLength": 3, "points": {"3": 1, "4": 2, "5": 4, "6": 6, "7": 10},
         "timeLimitMs": 120000, "startedAt": \(ms(now.addingTimeInterval(-46))),
         "phaseEndsAt": \(ms(now.addingTimeInterval(74))),
         "letters": ["t", "r", "e", "n", "i", "a", "p"],
         "players": [
           {"id": "p_alex", "name": "Alex", "status": "joined", "isHost": true, "wordCount": 5, "score": 13,
            "words": \(list(john))},
           {"id": "p_sam", "name": "Sam", "status": "joined", "isHost": false, "wordCount": 3, "score": 7, "words": null},
           {"id": "p_robin", "name": "Robin", "status": "joined", "isHost": false, "wordCount": 6, "score": 12, "words": null}
         ],
         "seed": null, "found": null, "missed": null, "standings": null, "winnerIds": [],
         "serverNow": \(ms(now))}
        """
    }

    /// Quick Maths Sprint, medium, 23 seconds in. Alex is on problem 9 with
    /// five right in a row — the bonus cue — one miss behind him.
    static func sprintRoom(_ clock: DemoClock) -> String {
        let now = clock.now
        return """
        {"id": \(s(demoSprintRoom)), "game": "maths-sprint", "difficulty": "medium", "phase": "playing",
         "hostId": "p_robin", "meId": "p_alex",
         "timeLimitMs": 60000, "problemCount": 200, "streakBonus": 5,
         "startedAt": \(ms(now.addingTimeInterval(-23))), "phaseEndsAt": \(ms(now.addingTimeInterval(37))),
         "players": [
           {"id": "p_robin", "name": "Robin", "status": "joined", "isHost": true, "score": 6, "answered": 6},
           {"id": "p_alex", "name": "Alex", "status": "joined", "isHost": false, "score": 9, "answered": 8},
           {"id": "p_sam", "name": "Sam", "status": "joined", "isHost": false, "score": 11, "answered": 10}
         ],
         "me": {"problem": {"index": 8, "text": "7 × 8"}, "score": 9, "correct": 8, "misses": 1,
                "streak": 5, "bestStreak": 5},
         "standings": null, "winnerIds": [], "recaps": null,
         "serverNow": \(ms(now))}
        """
    }

    /// Sequence Memory, medium (six tiles), round 3 of five steps, the input
    /// window a second old. Sam has sent; Robin went out in round 2.
    static func memoryRoom(_ clock: DemoClock) -> String {
        let now = clock.now
        let inputAt = now.addingTimeInterval(-1)
        let showAt = inputAt.addingTimeInterval(-3.35)
        let inputEndsAt = inputAt.addingTimeInterval(6)
        return """
        {"id": \(s(demoMemoryRoom)), "game": "sequence-memory", "difficulty": "medium", "phase": "input",
         "hostId": "p_sam", "meId": "p_alex",
         "tiles": 6, "startLength": 3, "maxLength": 20, "phaseEndsAt": \(ms(inputEndsAt)),
         "players": [
           {"id": "p_sam", "name": "Sam", "status": "joined", "isHost": true, "playing": true, "alive": true,
            "best": 4, "roundsSurvived": 2, "outRound": null},
           {"id": "p_alex", "name": "Alex", "status": "joined", "isHost": false, "playing": true, "alive": true,
            "best": 4, "roundsSurvived": 2, "outRound": null},
           {"id": "p_robin", "name": "Robin", "status": "joined", "isHost": false, "playing": true, "alive": false,
            "best": 3, "roundsSurvived": 1, "outRound": 2}
         ],
         "round": {"number": 3, "length": 5, "showAt": \(ms(showAt)), "stepMs": 550, "gapMs": 150,
                   "steps": null, "inputAt": \(ms(inputAt)), "windowMs": 6000,
                   "inputEndsAt": \(ms(inputEndsAt)), "closesAt": \(ms(inputEndsAt.addingTimeInterval(1))),
                   "answeredIds": ["p_sam"], "attempts": null, "survivorIds": null},
         "standings": null, "winnerIds": [],
         "serverNow": \(ms(now))}
        """
    }

    // MARK: Boggle

    /// Boggle, 4×4, medium, classic scoring. Playing: 52 seconds in, Alex has
    /// five words and is halfway through tracing another. Finished (Sam's
    /// game): TRAP was found by both and crossed out; ALIEN is lit, one of the
    /// words nobody found.
    static func boggleRoom(finished: Bool, clock: DemoClock) -> String {
        let now = clock.now
        let grid = #"["t","r","a","p","s","e","n","d","l","i","o","qu","a","m","e","s"]"#
        func word(_ w: String, _ points: Int, _ path: [Int], shared: String = "null") -> String {
            "{\"word\": \(s(w)), \"points\": \(points), \"shared\": \(shared), \"path\": \(path)}"
        }
        let points = #"{"3": 1, "4": 1, "5": 2, "6": 3, "7": 5, "8": 11}"#
        if !finished {
            let alex = [word("send", 1, [4, 5, 6, 7]), word("trap", 1, [0, 1, 2, 3]), word("tern", 1, [0, 1, 5, 6]),
                        word("lime", 1, [8, 9, 13, 14]), word("noise", 2, [6, 10, 9, 4, 5])]
            return """
            {"id": \(s(demoBoggleRoom)), "game": "boggle", "difficulty": "medium", "phase": "playing",
             "hostId": "p_alex", "meId": "p_alex", "size": 4, "scoring": "classic", "minLength": 3,
             "points": \(points), "timeLimitMs": 120000,
             "startedAt": \(ms(now.addingTimeInterval(-52))), "phaseEndsAt": \(ms(now.addingTimeInterval(68))),
             "grid": \(grid),
             "players": [
               {"id": "p_alex", "name": "Alex", "status": "joined", "isHost": true, "wordCount": 5, "score": 6,
                "words": \(list(alex))},
               {"id": "p_sam", "name": "Sam", "status": "joined", "isHost": false, "wordCount": 4, "score": 5, "words": null},
               {"id": "p_robin", "name": "Robin", "status": "joined", "isHost": false, "wordCount": 7, "score": 8, "words": null}
             ],
             "found": null, "missed": null, "possible": null, "standings": null, "winnerIds": [],
             "serverNow": \(ms(now))}
            """
        }
        let alex = [word("trap", 0, [0, 1, 2, 3], shared: "true"), word("noise", 2, [6, 10, 9, 4, 5], shared: "false"),
                    word("lime", 1, [8, 9, 13, 14], shared: "false")]
        let sam = [word("trap", 0, [0, 1, 2, 3], shared: "true"), word("send", 1, [4, 5, 6, 7], shared: "false")]
        return """
        {"id": \(s(demoBoggleDoneRoom)), "game": "boggle", "difficulty": "medium", "phase": "finished",
         "hostId": "p_sam", "meId": "p_alex", "size": 4, "scoring": "classic", "minLength": 3,
         "points": \(points), "timeLimitMs": 120000,
         "startedAt": \(ms(now.addingTimeInterval(-160))), "phaseEndsAt": \(ms(now.addingTimeInterval(560))),
         "grid": \(grid),
         "players": [
           {"id": "p_sam", "name": "Sam", "status": "joined", "isHost": true, "wordCount": 2, "score": 1,
            "words": \(list(sam))},
           {"id": "p_alex", "name": "Alex", "status": "joined", "isHost": false, "wordCount": 3, "score": 3,
            "words": \(list(alex))}
         ],
         "found": [
           {"word": "noise", "points": 2, "finderIds": ["p_alex"], "shared": false, "path": [6, 10, 9, 4, 5]},
           {"word": "lime", "points": 1, "finderIds": ["p_alex"], "shared": false, "path": [8, 9, 13, 14]},
           {"word": "send", "points": 1, "finderIds": ["p_sam"], "shared": false, "path": [4, 5, 6, 7]},
           {"word": "trap", "points": 0, "finderIds": ["p_alex", "p_sam"], "shared": true, "path": [0, 1, 2, 3]}
         ],
         "missed": [
           {"word": "alien", "points": 2, "path": [12, 8, 9, 5, 6]},
           {"word": "mien", "points": 1, "path": [13, 9, 5, 6]},
           {"word": "rend", "points": 1, "path": [1, 5, 6, 7]}
         ],
         "possible": {"words": 38, "points": 49},
         "standings": [{"id": "p_alex", "name": "Alex", "score": 3, "words": 3, "longest": "noise"},
                       {"id": "p_sam", "name": "Sam", "score": 1, "words": 2, "longest": "trap"}],
         "winnerIds": ["p_alex"],
         "records": {"p_alex": "week"},
         "serverNow": \(ms(now))}
        """
    }

    // MARK: Categories

    /// Categories, letter B, eight categories, easy. Playing: 40 seconds in,
    /// Alex has four answers (the screen adds a half-typed "Pumpkin" on the
    /// last line, so its warning shows). Review (Sam's game): BEAR is shared by
    /// Alex and Sam, Robin's "Dog" is the wrong letter, and Robin's "Bogey"
    /// has Alex's veto — one of two others, so it is struck.
    static func categoriesRoom(review: Bool, clock: DemoClock) -> String {
        let now = clock.now
        let card = ["An animal", "A food", "A country", "A girl's name", "Something in a kitchen",
                    "A sport", "Something cold", "A TV show"]
        func answer(_ index: Int, _ text: String, _ status: String = "null", points: Int = 0,
                    vetoes: Int = 0, strikeAt: Int = 0, vetoed: Bool = false) -> String {
            "{\"index\": \(index), \"text\": \(s(text)), \"status\": \(status), \"points\": \(points), "
                + "\"vetoes\": \(vetoes), \"strikeAt\": \(strikeAt), \"vetoed\": \(vetoed)}"
        }
        func q(_ status: String) -> String { "\"\(status)\"" }
        let categories = list(card.map { s($0) })
        if !review {
            let alex = [answer(0, "Badger"), answer(1, "Bagel"), answer(2, "Brazil"), answer(3, "Bella"),
                        answer(4, ""), answer(5, ""), answer(6, ""), answer(7, "")]
            return """
            {"id": \(s(demoCategoriesRoom)), "game": "categories", "difficulty": "easy", "phase": "playing",
             "hostId": "p_alex", "meId": "p_alex", "categoryCount": 8, "timeLimitMs": 120000, "reviewMs": 60000,
             "maxAnswer": 40, "startedAt": \(ms(now.addingTimeInterval(-40))), "phaseEndsAt": \(ms(now.addingTimeInterval(80))),
             "letter": "b", "categories": \(categories),
             "players": [
               {"id": "p_alex", "name": "Alex", "status": "joined", "isHost": true, "filled": 4, "done": false,
                "score": 0, "answers": \(list(alex))},
               {"id": "p_sam", "name": "Sam", "status": "joined", "isHost": false, "filled": 5, "done": false,
                "score": 0, "answers": null},
               {"id": "p_robin", "name": "Robin", "status": "joined", "isHost": false, "filled": 3, "done": false,
                "score": 0, "answers": null}
             ],
             "standings": null, "winnerIds": [], "serverNow": \(ms(now))}
            """
        }
        let empty = (0..<8).map { $0 }
        func row(_ given: [Int: String]) -> [String] {
            empty.map { given[$0] ?? answer($0, "", q("empty"), strikeAt: 1) }
        }
        let alex = row([0: answer(0, "Bear", q("shared"), strikeAt: 1),
                        1: answer(1, "Banana bread", q("ok"), points: 1, strikeAt: 1),
                        2: answer(2, "Belgium", q("ok"), points: 1, strikeAt: 1),
                        3: answer(3, "Bella", q("ok"), points: 1, strikeAt: 1),
                        5: answer(5, "Badminton", q("ok"), points: 1, strikeAt: 1)])
        let sam = row([0: answer(0, "the bear", q("shared"), strikeAt: 1),
                       1: answer(1, "Burrito", q("ok"), points: 1, strikeAt: 1),
                       4: answer(4, "Blender", q("ok"), points: 1, strikeAt: 1),
                       6: answer(6, "Blizzard", q("ok"), points: 1, strikeAt: 1)])
        let robin = row([0: answer(0, "Dog", q("wrong-letter"), strikeAt: 1),
                         2: answer(2, "Bhutan", q("ok"), points: 1, strikeAt: 1),
                         7: answer(7, "Bogey", q("struck"), vetoes: 1, strikeAt: 1, vetoed: true)])
        return """
        {"id": \(s(demoCategoriesReviewRoom)), "game": "categories", "difficulty": "easy", "phase": "review",
         "hostId": "p_sam", "meId": "p_alex", "categoryCount": 8, "timeLimitMs": 120000, "reviewMs": 60000,
         "maxAnswer": 40, "startedAt": \(ms(now.addingTimeInterval(-150))), "phaseEndsAt": \(ms(now.addingTimeInterval(30))),
         "letter": "b", "categories": \(categories),
         "players": [
           {"id": "p_sam", "name": "Sam", "status": "joined", "isHost": true, "filled": 4, "done": true,
            "score": 3, "answers": \(list(sam))},
           {"id": "p_alex", "name": "Alex", "status": "joined", "isHost": false, "filled": 5, "done": false,
            "score": 4, "answers": \(list(alex))},
           {"id": "p_robin", "name": "Robin", "status": "joined", "isHost": false, "filled": 3, "done": false,
            "score": 1, "answers": \(list(robin))}
         ],
         "standings": null, "winnerIds": [], "serverNow": \(ms(now))}
        """
    }

    // MARK: Liar's Dice

    /// Liar's Dice, medium (ones wild), five dice each, Alex, Sam and Robin.
    /// Bidding: round 3, Robin is out, Alex opened two 3s and Sam's clock ran
    /// out on three 5s — Alex's turn, with 32 seconds left. Reveal (Sam's
    /// game): Sam called Alex's four 3s; the table held four with the ones,
    /// so Sam loses a die. Finished: Alex called Sam's two 4s on Sam's last
    /// die, and wins.
    static func liarsRoom(_ phase: LiarsDicePhase, clock: DemoClock) -> String {
        let now = clock.now
        let common = """
        "game": "liars-dice", "difficulty": "medium", "meId": "p_alex",
         "dicePerPlayer": 5, "wildOnes": true, "minFace": 2, "turnMs": 45000,
         "rule": "Ones are wild: they count as any face, and nobody bids on ones.",
         "startedAt": \(ms(now.addingTimeInterval(-240))), "serverNow": \(ms(now))
        """
        func seat(_ id: String, _ name: String, host: Bool, count: Int, out: Bool = false, dice: String = "null") -> String {
            "{\"id\": \(s(id)), \"name\": \(s(name)), \"status\": \"joined\", \"isHost\": \(host), \"seated\": true, "
                + "\"diceCount\": \(count), \"out\": \(out), \"dice\": \(dice)}"
        }
        switch phase {
        case .reveal:
            return """
            {"id": \(s(demoLiarsRevealRoom)), \(common), "phase": "reveal", "hostId": "p_sam",
             "round": 3, "starterId": "p_alex", "turnId": null, "totalDice": 6,
             "phaseEndsAt": \(ms(now.addingTimeInterval(5))),
             "bid": {"playerId": "p_alex", "quantity": 4, "face": 3, "auto": false},
             "bids": [{"playerId": "p_alex", "quantity": 2, "face": 3, "auto": false},
                      {"playerId": "p_sam", "quantity": 3, "face": 5, "auto": true},
                      {"playerId": "p_alex", "quantity": 4, "face": 3, "auto": false}],
             "players": [\(seat("p_sam", "Sam", host: true, count: 2)),
                         \(seat("p_alex", "Alex", host: false, count: 4, dice: "[3, 1, 5, 3]")),
                         \(seat("p_robin", "Robin", host: false, count: 0, out: true))],
             "reveal": {"bid": {"playerId": "p_alex", "quantity": 4, "face": 3, "auto": false},
                        "challengerId": "p_sam", "auto": false, "count": 4, "loserId": "p_sam", "eliminated": false,
                        "dice": [{"playerId": "p_sam", "dice": [2, 3, 6]}, {"playerId": "p_alex", "dice": [3, 1, 5, 3]}]},
             "standings": null, "winnerIds": []}
            """
        case .finished:
            return """
            {"id": \(s(demoLiarsDoneRoom)), \(common), "phase": "finished", "hostId": "p_alex",
             "round": 9, "starterId": "p_sam", "turnId": null, "totalDice": 2,
             "phaseEndsAt": \(ms(now.addingTimeInterval(560))),
             "bid": {"playerId": "p_sam", "quantity": 2, "face": 4, "auto": false},
             "bids": [{"playerId": "p_sam", "quantity": 2, "face": 4, "auto": false}],
             "players": [\(seat("p_alex", "Alex", host: true, count: 2, dice: "[4, 6]")),
                         \(seat("p_sam", "Sam", host: false, count: 0, out: true, dice: "[]")),
                         \(seat("p_robin", "Robin", host: false, count: 0, out: true, dice: "[]"))],
             "reveal": {"bid": {"playerId": "p_sam", "quantity": 2, "face": 4, "auto": false},
                        "challengerId": "p_alex", "auto": false, "count": 1, "loserId": "p_sam", "eliminated": true,
                        "dice": [{"playerId": "p_alex", "dice": [4, 6]}, {"playerId": "p_sam", "dice": [5]}]},
             "standings": [{"id": "p_alex", "name": "Alex", "place": 1, "dice": 2, "outRound": null, "left": false},
                           {"id": "p_sam", "name": "Sam", "place": 2, "dice": 0, "outRound": 9, "left": false},
                           {"id": "p_robin", "name": "Robin", "place": 3, "dice": 0, "outRound": 2, "left": false}],
             "winnerIds": ["p_alex"]}
            """
        default:
            return """
            {"id": \(s(demoLiarsRoom)), \(common), "phase": "bidding", "hostId": "p_alex",
             "round": 3, "starterId": "p_alex", "turnId": "p_alex", "totalDice": 7,
             "phaseEndsAt": \(ms(now.addingTimeInterval(32))),
             "bid": {"playerId": "p_sam", "quantity": 3, "face": 5, "auto": true},
             "bids": [{"playerId": "p_alex", "quantity": 2, "face": 3, "auto": false},
                      {"playerId": "p_sam", "quantity": 3, "face": 5, "auto": true}],
             "players": [\(seat("p_alex", "Alex", host: true, count: 4, dice: "[3, 1, 5, 3]")),
                         \(seat("p_sam", "Sam", host: false, count: 3)),
                         \(seat("p_robin", "Robin", host: false, count: 0, out: true))],
             "reveal": null, "standings": null, "winnerIds": []}
            """
        }
    }

    // MARK: Chess

    /// Chess, medium. Playing: Alex (white, me) to move after 1. e4 e5 2. Nf3
    /// Nc6 3. Bb5 a6 — the Ruy Lopez — with every legal reply lit, six seconds
    /// into the move. Finished (Sam's game): Sam mated Alex with the Fool's
    /// mate, 1. f3 e5 2. g4 Qh4#.
    static func chessRoom(finished: Bool, clock: DemoClock) -> String {
        let now = clock.now
        func seat(_ id: String, _ name: String, host: Bool, colour: String, clockMs: Int) -> String {
            "{\"id\": \(s(id)), \"name\": \(s(name)), \"status\": \"joined\", \"isHost\": \(host), \"seated\": true, "
                + "\"colour\": \(s(colour)), \"clockMs\": \(clockMs)}"
        }
        if finished {
            return """
            {"id": \(s(demoChessDoneRoom)), "game": "chess", "difficulty": "medium", "phase": "finished",
             "hostId": "p_sam", "meId": "p_alex", "mainMs": 600000, "incrementMs": 5000, "rule": "10 min each · +5 s a move",
             "startedAt": \(ms(now.addingTimeInterval(-70))), "phaseEndsAt": \(ms(now.addingTimeInterval(560))),
             "fen": "rnb1kbnr/pppp1ppp/8/4p3/6Pq/5P2/PPPPP2P/RNBQKBNR w KQkq - 1 3",
             "turn": "w", "turnId": null, "turnStartedAt": null, "check": true,
             "whiteId": "p_alex", "blackId": "p_sam", "clocks": {"w": 571000, "b": 594000},
             "moves": ["f3", "e5", "g4", "Qh4#"], "lastMove": {"from": "d8", "to": "h4"},
             "captured": {"w": [], "b": []}, "legal": [], "drawOfferBy": null,
             "result": {"outcome": "checkmate", "winnerId": "p_sam"},
             "players": [\(seat("p_sam", "Sam", host: true, colour: "b", clockMs: 594000)),
                         \(seat("p_alex", "Alex", host: false, colour: "w", clockMs: 571000))],
             "standings": [{"id": "p_sam", "name": "Sam", "place": 1, "colour": "b", "result": "won", "clockMs": 594000},
                           {"id": "p_alex", "name": "Alex", "place": 2, "colour": "w", "result": "lost", "clockMs": 571000}],
             "winnerIds": ["p_sam"], "serverNow": \(ms(now))}
            """
        }
        let legal = [
            ("a2", "a3"), ("a2", "a4"), ("b2", "b3"), ("b2", "b4"), ("c2", "c3"), ("c2", "c4"), ("d2", "d3"), ("d2", "d4"),
            ("g2", "g3"), ("g2", "g4"), ("h2", "h3"), ("h2", "h4"),
            ("b1", "a3"), ("b1", "c3"), ("f3", "g1"), ("f3", "h4"), ("f3", "d4"), ("f3", "g5"), ("f3", "e5"),
            ("b5", "a4"), ("b5", "c4"), ("b5", "d3"), ("b5", "e2"), ("b5", "f1"), ("b5", "c6"), ("b5", "a6"),
            ("d1", "e2"), ("e1", "e2"), ("e1", "f1"), ("e1", "g1"), ("h1", "g1"), ("h1", "f1"),
        ].map { "{\"from\": \"\($0.0)\", \"to\": \"\($0.1)\", \"promotes\": false}" }.joined(separator: ", ")
        return """
        {"id": \(s(demoChessRoom)), "game": "chess", "difficulty": "medium", "phase": "playing",
         "hostId": "p_alex", "meId": "p_alex", "mainMs": 600000, "incrementMs": 5000, "rule": "10 min each · +5 s a move",
         "startedAt": \(ms(now.addingTimeInterval(-50))), "phaseEndsAt": \(ms(now.addingTimeInterval(575))),
         "fen": "r1bqkbnr/1ppp1ppp/p1n5/1B2p3/4P3/5N2/PPPP1PPP/RNBQK2R w KQkq - 0 4",
         "turn": "w", "turnId": "p_alex", "turnStartedAt": \(ms(now.addingTimeInterval(-6))), "check": false,
         "whiteId": "p_alex", "blackId": "p_sam", "clocks": {"w": 581000, "b": 592000},
         "moves": ["e4", "e5", "Nf3", "Nc6", "Bb5", "a6"], "lastMove": {"from": "a7", "to": "a6"},
         "captured": {"w": [], "b": []}, "legal": [\(legal)], "drawOfferBy": null, "result": null,
         "players": [\(seat("p_alex", "Alex", host: true, colour: "w", clockMs: 581000)),
                     \(seat("p_sam", "Sam", host: false, colour: "b", clockMs: 592000))],
         "standings": null, "winnerIds": [], "serverNow": \(ms(now))}
        """
    }

    // MARK: Secret Mission

    /// Secret Mission, five at the table (Alex, Sam, Robin, Kit, Jo). Voting
    /// (easy): Sam leads mission 2 with Sam, Robin and Alex; Robin and Kit
    /// have voted, one team already turned down. Mission (medium): Alex is a
    /// spy who knows Kit, on mission 3 with Sam, card still to play. Finished
    /// (medium): the crew won three missions but the Tracker (Kit) named the
    /// Lookout — Alex — and the spies took it.
    static func missionRoom(_ phase: String, clock: DemoClock) -> String {
        let now = clock.now
        let names = [("p_alex", "Alex"), ("p_sam", "Sam"), ("p_robin", "Robin"), ("p_kit", "Kit"), ("p_jo", "Jo")]
        let finished = phase == "finished"
        let roles = ["p_alex": "lookout", "p_sam": "crew", "p_robin": "crew", "p_kit": "tracker", "p_jo": "spy"]
        let team: [String] = phase == "voting" ? ["p_alex", "p_sam", "p_robin"] : phase == "mission" ? ["p_alex", "p_sam"] : []
        let voted: Set<String> = phase == "voting" ? ["p_robin", "p_kit"] : []
        let played: Set<String> = phase == "mission" ? ["p_sam"] : []
        let host = phase == "voting" ? "p_sam" : "p_alex"
        let players = names.map { pair -> String in
            let (id, name) = pair
            let role = finished ? s(roles[id]) : "null"
            let side = finished ? s(roles[id] == "tracker" || roles[id] == "spy" ? "spies" : "crew") : "null"
            return "{\"id\": \(s(id)), \"name\": \(s(name)), \"status\": \"joined\", \"isHost\": \(id == host), "
                + "\"seated\": true, \"ready\": true, \"voted\": \(voted.contains(id)), \"onTeam\": \(team.contains(id)), "
                + "\"played\": \(played.contains(id)), \"role\": \(role), \"side\": \(side)}"
        }.joined(separator: ",\n                     ")
        let difficulty = phase == "voting" ? "easy" : "medium"
        let rule = phase == "voting"
            ? "Crew and spies only: nobody but the spies knows anything."
            : "The Lookout knows the spies. If the crew win, the Tracker gets one guess at the Lookout to steal it."
        let secret: String
        switch phase {
        case "voting": secret = #"{"role": "crew", "side": "crew", "spies": [], "vote": null, "card": null}"#
        case "mission": secret = #"{"role": "spy", "side": "spies", "spies": ["p_kit"], "vote": null, "card": null}"#
        default: secret = #"{"role": "lookout", "side": "crew", "spies": ["p_kit", "p_jo"], "vote": null, "card": null}"#
        }
        let missions: String
        let tallies: String
        switch phase {
        case "voting":
            missions = #"[{"mission": 1, "leaderId": "p_robin", "team": ["p_robin", "p_kit"], "needed": 1, "sabotages": 0, "succeeded": true}]"#
            tallies = #"[{"mission": 1, "attempt": 1, "leaderId": "p_robin", "team": ["p_robin", "p_kit"], "approve": ["p_alex", "p_sam", "p_robin", "p_kit", "p_jo"], "reject": [], "auto": [], "approved": true, "autoTeam": false}, {"mission": 2, "attempt": 1, "leaderId": "p_kit", "team": ["p_kit", "p_jo", "p_alex"], "approve": ["p_kit", "p_jo"], "reject": ["p_alex", "p_sam", "p_robin"], "auto": [], "approved": false, "autoTeam": false}]"#
        case "mission":
            missions = #"[{"mission": 1, "leaderId": "p_robin", "team": ["p_robin", "p_kit"], "needed": 1, "sabotages": 1, "succeeded": false}, {"mission": 2, "leaderId": "p_kit", "team": ["p_kit", "p_sam", "p_robin"], "needed": 1, "sabotages": 0, "succeeded": true}]"#
            tallies = #"[{"mission": 3, "attempt": 1, "leaderId": "p_jo", "team": ["p_alex", "p_sam"], "approve": ["p_alex", "p_sam", "p_kit", "p_jo"], "reject": ["p_robin"], "auto": [], "approved": true, "autoTeam": false}]"#
        default:
            missions = #"[{"mission": 1, "leaderId": "p_robin", "team": ["p_robin", "p_alex"], "needed": 1, "sabotages": 0, "succeeded": true}, {"mission": 2, "leaderId": "p_kit", "team": ["p_kit", "p_sam", "p_jo"], "needed": 1, "sabotages": 1, "succeeded": false}, {"mission": 3, "leaderId": "p_jo", "team": ["p_alex", "p_sam"], "needed": 1, "sabotages": 0, "succeeded": true}, {"mission": 4, "leaderId": "p_alex", "team": ["p_alex", "p_sam", "p_robin"], "needed": 1, "sabotages": 0, "succeeded": true}]"#
            tallies = "[]"
        }
        let mission = phase == "voting" ? 2 : phase == "mission" ? 3 : 4
        let score = phase == "voting" ? (1, 0) : phase == "mission" ? (1, 1) : (3, 1)
        let leader = phase == "voting" ? "p_sam" : phase == "mission" ? "p_jo" : "p_alex"
        let endsIn: TimeInterval = phase == "voting" ? 41 : phase == "mission" ? 22 : 560
        let standings = finished
            ? #"[{"id": "p_kit", "name": "Kit", "place": 1, "role": "tracker", "side": "spies", "won": true, "left": false}, {"id": "p_jo", "name": "Jo", "place": 1, "role": "spy", "side": "spies", "won": true, "left": false}, {"id": "p_alex", "name": "Alex", "place": 2, "role": "lookout", "side": "crew", "won": false, "left": false}, {"id": "p_sam", "name": "Sam", "place": 2, "role": "crew", "side": "crew", "won": false, "left": false}, {"id": "p_robin", "name": "Robin", "place": 2, "role": "crew", "side": "crew", "won": false, "left": false}]"#
            : "null"
        let id = phase == "voting" ? demoMissionVotingRoom : phase == "mission" ? demoMissionRoom : demoMissionDoneRoom
        return """
        {"id": \(s(id)), "game": "mission", "difficulty": \(s(difficulty)), "phase": \(s(phase)),
         "hostId": \(s(host)), "meId": "p_alex", "rule": \(s(rule)), "specials": \(difficulty != "easy"),
         "minPlayers": 5, "maxPlayers": 10, "seats": 5, "spyCount": 2,
         "teamSizes": [2, 3, 2, 3, 3], "sabotagesNeeded": [1, 1, 1, 1, 1],
         "proposeMs": 90000, "voteMs": \(difficulty == "easy" ? 60000 : 45000), "missionMs": 30000, "huntMs": 90000,
         "mission": \(mission), "attempt": \(phase == "voting" ? 2 : 1), "rejections": \(phase == "voting" ? 1 : 0), "maxRejections": 5,
         "leaderId": \(s(leader)), "team": \(team.isEmpty ? "null" : list(team.map { s($0) })), "autoTeam": false,
         "score": {"crew": \(score.0), "spies": \(score.1)}, "secret": \(secret),
         "trackerId": \(finished ? s("p_kit") : "null"),
         "startedAt": \(ms(now.addingTimeInterval(-600))), "phaseEndsAt": \(ms(now.addingTimeInterval(endsIn))),
         "players": [\(players)],
         "tallies": \(tallies), "missions": \(missions),
         "result": \(finished ? #"{"winner": "spies", "reason": "hunt", "guessId": "p_alex"}"# : "null"),
         "standings": \(standings), "winnerIds": \(finished ? #"["p_kit", "p_jo"]"# : "[]"), "serverNow": \(ms(now))}
        """
    }

    // MARK: Odd Artist Out

    /// Odd Artist Out, medium, five players (Alex, Sam, Robin, Kit, Jo), round 2
    /// of 3, category Places. Drawing: Alex is an artist, the word is
    /// lighthouse, and it is Alex's line, three lines in. Voting: Alex is the
    /// fake (no word on this phone), the picture done, Sam and Robin have
    /// voted. Reveal: Jo was the fake, caught, and named the word.
    static func fakeArtistRoom(_ phase: FakeArtistPhase, clock: DemoClock) -> String {
        let now = clock.now
        func line(_ id: Int, _ color: String, _ points: [[Int]]) -> String {
            "{\"id\": \(id), \"color\": \(s(color)), \"width\": 14, \"points\": \(points)}"
        }
        let seats = [("p_alex", "Alex", "red"), ("p_sam", "Sam", "blue"), ("p_robin", "Robin", "green"),
                     ("p_kit", "Kit", "orange"), ("p_jo", "Jo", "purple")]
        let host: String
        let roomId: String
        switch phase {
        case .voting: host = "p_sam"; roomId = demoFakeArtistVoteRoom
        case .reveal: host = "p_robin"; roomId = demoFakeArtistRevealRoom
        default: host = "p_alex"; roomId = demoFakeArtistRoom
        }
        let turns = ["p_sam", "p_robin", "p_kit", "p_jo", "p_alex", "p_sam", "p_robin", "p_kit", "p_jo", "p_alex"]
        let tower = [
            line(1, "blue", [[420, 860], [450, 380], [550, 380], [580, 860]]),
            line(2, "green", [[400, 380], [500, 300], [600, 380]]),
            line(3, "orange", [[440, 520], [560, 520]]),
            line(4, "purple", [[600, 330], [900, 220], [900, 440], [600, 330]]),
            line(5, "red", [[80, 900], [250, 870], [420, 900], [580, 870], [750, 900], [920, 870]]),
            line(6, "blue", [[470, 640], [530, 640]]),
            line(7, "green", [[100, 220], [330, 330], [100, 440]]),
            line(8, "orange", [[470, 420], [530, 420], [530, 470], [470, 470], [470, 420]]),
            line(9, "purple", [[430, 760], [570, 760]]),
            line(10, "red", [[700, 700], [760, 640], [820, 700], [880, 640]]),
        ]
        let drawn: [String]
        let current: String
        let phaseEndsAt: Date
        var scores = ["p_alex": 1, "p_sam": 2, "p_robin": 1, "p_kit": 1, "p_jo": 0]
        switch phase {
        case .voting:
            drawn = tower
            phaseEndsAt = now.addingTimeInterval(41)
            current = """
            {"number": 2, "category": "Places", "role": "fake", "word": null, "fakeId": "p_alex",
             "turns": \(list(turns.map { s($0) })), "turn": null, "artistId": null, "turnStartedAt": null, "skipped": [],
             "voted": ["p_sam", "p_robin"], "myVote": null, "votes": null, "counts": null,
             "accusedId": null, "guess": null, "outcome": null, "awarded": null}
            """
        case .reveal:
            drawn = tower
            phaseEndsAt = now.addingTimeInterval(7)
            scores["p_jo"] = 2
            current = """
            {"number": 2, "category": "Places", "role": "artist", "word": "lighthouse", "fakeId": "p_jo",
             "turns": \(list(turns.map { s($0) })), "turn": null, "artistId": null, "turnStartedAt": null, "skipped": [],
             "voted": ["p_alex", "p_sam", "p_robin", "p_kit", "p_jo"], "myVote": "p_jo",
             "votes": {"p_alex": "p_jo", "p_sam": "p_jo", "p_robin": "p_jo", "p_kit": "p_sam", "p_jo": "p_kit"},
             "counts": {"p_jo": 3, "p_sam": 1, "p_kit": 1},
             "accusedId": "p_jo", "guess": "lighthouse", "outcome": "guessed", "awarded": {"p_jo": 2}}
            """
        default:
            drawn = Array(tower.prefix(4))
            phaseEndsAt = now.addingTimeInterval(14)
            current = """
            {"number": 2, "category": "Places", "role": "artist", "word": "lighthouse", "fakeId": null,
             "turns": \(list(turns.map { s($0) })), "turn": 4, "artistId": "p_alex",
             "turnStartedAt": \(ms(now.addingTimeInterval(-6))), "skipped": [],
             "voted": [], "myVote": null, "votes": null, "counts": null,
             "accusedId": null, "guess": null, "outcome": null, "awarded": null}
            """
        }
        let players = seats.map { id, name, color in
            "{\"id\": \(s(id)), \"name\": \(s(name)), \"status\": \"joined\", \"isHost\": \(id == host), "
                + "\"score\": \(scores[id] ?? 0), \"color\": \(s(color)), "
                + "\"isDrawing\": \(phase == .drawing && id == "p_alex")}"
        }
        return """
        {"id": \(s(roomId)), "game": "fake-artist", "difficulty": "medium", "phase": \(s(phase.rawValue)),
         "hostId": \(s(host)), "meId": "p_alex", "rounds": 3, "laps": 2,
         "turnMs": 20000, "readMs": 8000, "voteMs": 60000, "guessMs": 30000, "revealMs": 10000,
         "phaseEndsAt": \(ms(phaseEndsAt)),
         "current": \(current),
         "history": [{"number": 1, "category": "Animals", "word": "penguin", "fakeId": "p_sam", "outcome": "escaped"}],
         "drawing": {"revision": \(20 + drawn.count), "since": null, "strokes": \(list(drawn)), "ops": null},
         "palette": ["red","blue","green","orange","purple","brown","pink","teal","black","gold"],
         "players": \(list(players)),
         "standings": null, "winnerIds": [], "serverNow": \(ms(now))}
        """
    }

    // MARK: Pass the Plate

    /// Pass the Plate, medium, Alex, Sam and Robin. Picking: round 2, turn 4,
    /// plates going right; Alex (me) holds six cards and has a serving spoon on
    /// the table, Sam has chosen and Robin has not. Finished (Sam's game): Alex
    /// wins 77 to 68 to 45 after the ice cream.
    static func plateRoom(finished: Bool, clock: DemoClock) -> String {
        let now = clock.now
        let kinds = PlateDeck.kinds.map { kind -> String in
            let k = PlateDeck.fallback(kind)
            return "{\"kind\": \(s(kind)), \"name\": \(s(k.name)), \"emoji\": \(s(k.emoji)), \"family\": \(s(k.family)), "
                + "\"count\": 0, \"value\": \(k.value), \"rule\": \(s(k.rule))}"
        }.joined(separator: ", ")
        func card(_ uid: Int, _ kind: String, boosted: Bool = false, spent: Bool = false) -> String {
            "{\"uid\": \(uid), \"kind\": \(s(kind)), \"boosted\": \(boosted), \"spent\": \(spent)}"
        }
        func seat(_ id: String, _ name: String, host: Bool, hand: Int, picked: Bool, played: [String],
                  iceCream: Int, berries: Int, score: Int, soFar: Int?) -> String {
            "{\"id\": \(s(id)), \"name\": \(s(name)), \"status\": \"joined\", \"isHost\": \(host), \"seated\": true, "
                + "\"handCount\": \(hand), \"picked\": \(picked), \"played\": [\(played.joined(separator: ", "))], "
                + "\"iceCream\": \(iceCream), \"berries\": \(berries), \"score\": \(score), "
                + "\"roundSoFar\": \(soFar.map(String.init) ?? "null"), \"left\": false}"
        }
        let round1 = """
        {"round": 1, "rows": [
          {"playerId": "p_alex", "pancakes": 6, "pizza": 12, "popcorn": 3, "pies": 3, "berryCount": 5, "berries": 7, "scoops": 1, "total": 31},
          {"playerId": "p_sam", "pancakes": 0, "pizza": 12, "popcorn": 6, "pies": 8, "berryCount": 2, "berries": 3, "scoops": 2, "total": 29},
          {"playerId": "p_robin", "pancakes": 12, "pizza": 0, "popcorn": 1, "pies": 4, "berryCount": 0, "berries": 0, "scoops": 0, "total": 17}]}
        """
        if finished {
            let rounds = round1 + """
            , {"round": 2, "rows": [
              {"playerId": "p_alex", "pancakes": 0, "pizza": 12, "popcorn": 6, "pies": 6, "berryCount": 4, "berries": 3, "scoops": 1, "total": 27},
              {"playerId": "p_sam", "pancakes": 6, "pizza": 0, "popcorn": 10, "pies": 2, "berryCount": 6, "berries": 7, "scoops": 0, "total": 25},
              {"playerId": "p_robin", "pancakes": 6, "pizza": 12, "popcorn": 0, "pies": 3, "berryCount": 0, "berries": 0, "scoops": 1, "total": 21}]},
              {"round": 3, "rows": [
              {"playerId": "p_alex", "pancakes": 6, "pizza": 0, "popcorn": 3, "pies": 2, "berryCount": 3, "berries": 3, "scoops": 2, "total": 14},
              {"playerId": "p_sam", "pancakes": 0, "pizza": 0, "popcorn": 1, "pies": 6, "berryCount": 7, "berries": 7, "scoops": 1, "total": 14},
              {"playerId": "p_robin", "pancakes": 6, "pizza": 0, "popcorn": 6, "pies": 0, "berryCount": 1, "berries": 0, "scoops": 0, "total": 12}]}
            """
            return """
            {"id": \(s(demoPlateDoneRoom)), "game": "pass-the-plate", "difficulty": "medium", "phase": "finished",
             "hostId": "p_sam", "meId": "p_alex", "rounds": 3, "round": 3, "turn": 9, "handSize": 9,
             "direction": "left", "passTo": "p_sam", "passFrom": "p_robin", "turnMs": 30000, "scoringMs": 8000,
             "hints": "total", "kinds": [\(kinds)], "startedAt": \(ms(now.addingTimeInterval(-900))),
             "phaseEndsAt": \(ms(now.addingTimeInterval(540))), "hand": [], "myPick": [], "canTakeTwo": false,
             "players": [\(seat("p_sam", "Sam", host: true, hand: 0, picked: false, played: [], iceCream: 3, berries: 0, score: 68, soFar: 0)),
                         \(seat("p_alex", "Alex", host: false, hand: 0, picked: false, played: [], iceCream: 4, berries: 0, score: 77, soFar: 0)),
                         \(seat("p_robin", "Robin", host: false, hand: 0, picked: false, played: [], iceCream: 1, berries: 0, score: 45, soFar: 0))],
             "lastTurn": null, "results": [\(rounds)],
             "dessert": [{"playerId": "p_sam", "scoops": 3, "points": 0}, {"playerId": "p_alex", "scoops": 4, "points": 5},
                         {"playerId": "p_robin", "scoops": 1, "points": -5}],
             "standings": [{"id": "p_alex", "name": "Alex", "place": 1, "score": 77, "scoops": 4, "left": false},
                           {"id": "p_sam", "name": "Sam", "place": 2, "score": 68, "scoops": 3, "left": false},
                           {"id": "p_robin", "name": "Robin", "place": 3, "score": 45, "scoops": 1, "left": false}],
             "winnerIds": ["p_alex"], "serverNow": \(ms(now))}
            """
        }
        let hand = [(41, "pizza"), (42, "pie4"), (43, "berry2"), (44, "pancake"), (45, "icecream"), (46, "popcorn")]
            .map { "{\"uid\": \($0.0), \"kind\": \(s($0.1)), \"gain\": null}" }.joined(separator: ", ")
        let alex = [card(11, "pizza"), card(12, "pizza"), card(13, "spoon")]
        let sam = [card(21, "gravy", spent: true), card(22, "pie3", boosted: true), card(23, "berry3")]
        let robin = [card(31, "popcorn"), card(32, "popcorn"), card(33, "icecream")]
        return """
        {"id": \(s(demoPlateRoom)), "game": "pass-the-plate", "difficulty": "medium", "phase": "picking",
         "hostId": "p_alex", "meId": "p_alex", "rounds": 3, "round": 2, "turn": 4, "handSize": 9,
         "direction": "right", "passTo": "p_robin", "passFrom": "p_sam", "turnMs": 30000, "scoringMs": 8000,
         "hints": "total", "kinds": [\(kinds)], "startedAt": \(ms(now.addingTimeInterval(-300))),
         "phaseEndsAt": \(ms(now.addingTimeInterval(22))),
         "hand": [\(hand)], "myPick": [], "canTakeTwo": true,
         "players": [\(seat("p_alex", "Alex", host: true, hand: 6, picked: false, played: alex, iceCream: 1, berries: 0, score: 31, soFar: 0)),
                     \(seat("p_sam", "Sam", host: false, hand: 6, picked: true, played: sam, iceCream: 2, berries: 3, score: 29, soFar: 6)),
                     \(seat("p_robin", "Robin", host: false, hand: 6, picked: false, played: robin, iceCream: 1, berries: 0, score: 17, soFar: 3))],
         "lastTurn": [{"playerId": "p_alex", "cards": [{"uid": 13, "kind": "spoon"}], "auto": false},
                      {"playerId": "p_sam", "cards": [{"uid": 23, "kind": "berry3"}], "auto": false},
                      {"playerId": "p_robin", "cards": [{"uid": 33, "kind": "icecream"}], "auto": true}],
         "results": [\(round1)], "dessert": null, "standings": null, "winnerIds": [], "serverNow": \(ms(now))}
        """
    }

    // MARK: Fireworks

    /// Fireworks. Playing (easy, three players): Alex's turn, 20 s in, with
    /// red to 2, yellow 1, blue 3, white 1 and a green 4 misfired; Sam holds
    /// the red 3 the table needs and has been told it is a 3. Alex's own cards
    /// arrive as the server sends them — ids and what hints said, never the
    /// cards. Finished (hard, Sam's game): 22 of 30 when the deck ran out.
    static func fireworksRoom(finished: Bool, clock: DemoClock) -> String {
        let now = clock.now
        let all = #"["red","yellow","green","blue","white"]"#
        let anyRank = "[1,2,3,4,5]"
        func knows(_ colours: String = #"["red","yellow","green","blue","white"]"#, _ ranks: String = "[1,2,3,4,5]",
                   hinted: Bool = false) -> String {
            "{\"colours\": \(colours), \"ranks\": \(ranks), \"hinted\": \(hinted)}"
        }
        func card(_ id: Int, _ colour: String, _ rank: Int, _ k: String? = nil) -> String {
            let known = k ?? knows()
            return "{\"id\": \(id), \"colour\": \(s(colour)), \"rank\": \(rank), \"knows\": \(known), \"could\": null}"
        }
        func mine(_ id: Int, _ k: String, could: String) -> String {
            "{\"id\": \(id), \"colour\": null, \"rank\": null, \"knows\": \(k), \"could\": \(could)}"
        }
        func seat(_ id: String, _ name: String, host: Bool, hand: [String]) -> String {
            "{\"id\": \(s(id)), \"name\": \(s(name)), \"status\": \"joined\", \"isHost\": \(host), \"seated\": true, "
                + "\"hand\": [\(hand.joined(separator: ", "))]}"
        }
        func entry(_ kind: String, by: String, to: String? = nil, colour: String? = nil, rank: Int? = nil,
                   cards: [Int] = [], ok: Bool? = nil, auto: Bool = false, card: String? = nil) -> String {
            let rankText = rank.map(String.init) ?? "null"
            let okText = ok.map { $0 ? "true" : "false" } ?? "null"
            let cardText = card ?? "null"
            return "{\"kind\": \(s(kind)), \"by\": \(s(by)), \"to\": \(s(to)), \"colour\": \(s(colour)), "
                + "\"rank\": \(rankText), \"cards\": \(cards), "
                + "\"ok\": \(okText), \"auto\": \(auto), \"card\": \(cardText)}"
        }
        func face(_ id: Int, _ colour: String, _ rank: Int) -> String {
            "{\"id\": \(id), \"colour\": \(s(colour)), \"rank\": \(rank)}"
        }
        if finished {
            let six = #"["red","yellow","green","blue","white","prism"]"#
            return """
            {"id": \(s(demoFireworksDoneRoom)), "game": "fireworks", "difficulty": "hard", "phase": "finished",
             "hostId": "p_sam", "meId": "p_alex",
             "rule": "Six colours: the prism cards light up for every colour hint. 3 misfires and the show is over.",
             "colours": \(six), "hintColours": \(all), "turnMs": 60000,
             "startedAt": \(ms(now.addingTimeInterval(-1500))), "phaseEndsAt": \(ms(now.addingTimeInterval(560))),
             "turnId": null, "turn": 61, "hints": 3, "maxHints": 8, "misfires": 2, "maxMisfires": 3,
             "deck": 0, "finalTurns": 0,
             "stacks": {"red": 5, "yellow": 4, "green": 5, "blue": 3, "white": 3, "prism": 2},
             "score": 22, "maxScore": 30, "discards": [\(face(9, "green", 1)), \(face(14, "blue", 4)), \(face(31, "prism", 4))],
             "log": [\(entry("play", by: "p_alex", ok: true, card: face(55, "green", 5)))],
             "players": [\(seat("p_sam", "Sam", host: true, hand: [card(40, "blue", 4), card(48, "prism", 3)])),
                         \(seat("p_alex", "Alex", host: false, hand: [card(51, "white", 4), card(57, "red", 1)])),
                         \(seat("p_robin", "Robin", host: false, hand: [card(44, "yellow", 1), card(59, "prism", 5)]))],
             "ending": "deck",
             "standings": [{"id": "p_sam", "name": "Sam", "place": 1, "score": 22, "maxScore": 30, "left": false},
                           {"id": "p_alex", "name": "Alex", "place": 1, "score": 22, "maxScore": 30, "left": false},
                           {"id": "p_robin", "name": "Robin", "place": 1, "score": 22, "maxScore": 30, "left": false}],
             "winnerIds": [], "serverNow": \(ms(now))}
            """
        }
        let sam = [card(17, "red", 3, knows(all, "[3]", hinted: true)), card(18, "green", 1), card(21, "blue", 4),
                   card(22, "yellow", 1, knows(all, "[1,2,3,4]")), card(26, "white", 5, knows(all, "[1,2,4,5]"))]
        let robin = [card(19, "green", 2), card(20, "yellow", 2), card(23, "red", 1), card(24, "blue", 1),
                     card(27, "white", 3)]
        let alex = [
            mine(25, knows(#"["blue"]"#, anyRank, hinted: true),
                 could: #"{"colours": ["blue"], "ranks": [2,3,4,5], "hinted": true}"#),
            mine(28, knows(all, "[4]", hinted: true),
                 could: #"{"colours": ["red","yellow","green","blue","white"], "ranks": [4], "hinted": true}"#),
            mine(29, knows(#"["red","yellow","green","white"]"#, "[1,2,3,5]"),
                 could: #"{"colours": ["red","yellow","green","white"], "ranks": [1,2,3,5], "hinted": false}"#),
            mine(30, knows(#"["red","yellow","green","white"]"#, "[1,2,3,5]"),
                 could: #"{"colours": ["red","yellow","green","white"], "ranks": [1,2,3,5], "hinted": false}"#),
            mine(32, knows(), could: #"{"colours": ["red","yellow","green","blue","white"], "ranks": [1,2,3,4,5], "hinted": false}"#),
        ]
        let log = [
            entry("play", by: "p_robin", ok: false, card: face(12, "green", 4)),
            entry("discard", by: "p_alex", card: face(15, "white", 1)),
            entry("hint", by: "p_robin", to: "p_sam", rank: 3, cards: [17]),
            entry("hint", by: "p_sam", to: "p_alex", colour: "blue", cards: [25]),
            entry("hint", by: "p_robin", to: "p_alex", rank: 4, cards: [28]),
        ].joined(separator: ", ")
        return """
        {"id": \(s(demoFireworksRoom)), "game": "fireworks", "difficulty": "easy", "phase": "playing",
         "hostId": "p_alex", "meId": "p_alex",
         "rule": "4 misfires and the show is over. Your cards show what they could still be.",
         "colours": \(all), "hintColours": \(all), "turnMs": 90000,
         "startedAt": \(ms(now.addingTimeInterval(-600))), "phaseEndsAt": \(ms(now.addingTimeInterval(70))),
         "turnId": "p_alex", "turn": 14, "hints": 5, "maxHints": 8, "misfires": 1, "maxMisfires": 4,
         "deck": 26, "finalTurns": null,
         "stacks": {"red": 2, "yellow": 1, "green": 0, "blue": 3, "white": 1},
         "score": 7, "maxScore": 25, "discards": [\(face(12, "green", 4)), \(face(15, "white", 1))],
         "log": [\(log)],
         "players": [\(seat("p_alex", "Alex", host: true, hand: alex)),
                     \(seat("p_sam", "Sam", host: false, hand: sam)),
                     \(seat("p_robin", "Robin", host: false, hand: robin))],
         "ending": null, "standings": null, "winnerIds": [], "serverNow": \(ms(now))}
        """
    }

    // MARK: Manhunt

    /// Manhunt, medium, in a public park (synthetic positions round a made-up
    /// centre). Hunting: Alex (me) and Kit hunt, Sam runs; Robin hunts too.
    /// Alex sees Kit and Robin live and where Sam was at the last ping, four
    /// minutes into a 30-minute hunt. Finished: Robin caught Sam.
    static func manhuntRoom(finished: Bool, clock: DemoClock) -> String {
        let now = clock.now
        let area = #"{"lat": 51.5073, "lng": -0.1657, "radiusM": 500}"#
        func fix(_ lat: Double, _ lng: Double, ago: Double) -> String {
            "{\"lat\": \(lat), \"lng\": \(lng), \"accuracy\": 6, \"at\": \(ms(now.addingTimeInterval(-ago))), \"outside\": false}"
        }
        func seat(_ id: String, _ name: String, role: String, host: Bool, fix: String?) -> String {
            "{\"id\": \(s(id)), \"name\": \(s(name)), \"status\": \"joined\", \"isHost\": \(host), \"seated\": true, "
                + "\"role\": \(s(role)), \"fix\": \(fix ?? "null")}"
        }
        let common = """
        "game": "manhunt", "difficulty": "medium", "hostId": "p_alex", "meId": "p_alex", "area": \(area),
         "radius": 500, "minutes": 30, "rule": "The runner shows up every 3 min, and live whenever they step outside the circle. Get within 25 m to catch.",
         "pingMs": 180000, "headStartMs": 120000, "catchM": 25, "catchSlackM": 25, "claimMs": 20000,
         "outsideLiveMs": 30000, "fixMinGapMs": 3000, "runnerPick": null, "runnerId": "p_sam"
        """
        if finished {
            return """
            {"id": \(s(demoManhuntDoneRoom)), "phase": "finished", \(common),
             "myRole": "hunter", "startedAt": \(ms(now.addingTimeInterval(-1_000))), "huntStartedAt": \(ms(now.addingTimeInterval(-880))),
             "endsAt": \(ms(now.addingTimeInterval(920))), "nextPingAt": null, "phaseEndsAt": \(ms(now.addingTimeInterval(590))),
             "runnerLiveUntil": null, "runnerQuiet": false, "claim": null, "catchCooldownUntil": null, "pings": [],
             "players": [\(seat("p_alex", "Alex", role: "hunter", host: true, fix: nil)),
                         \(seat("p_sam", "Sam", role: "runner", host: false, fix: nil)),
                         \(seat("p_robin", "Robin", role: "hunter", host: false, fix: nil))],
             "result": {"outcome": "caught", "catcherId": "p_robin", "confirmed": true},
             "standings": [{"id": "p_robin", "name": "Robin", "place": 1, "role": "hunter", "result": "won", "left": false},
                           {"id": "p_alex", "name": "Alex", "place": 2, "role": "hunter", "result": "team", "left": false},
                           {"id": "p_sam", "name": "Sam", "place": 3, "role": "runner", "result": "lost", "left": false}],
             "winnerIds": ["p_robin"], "serverNow": \(ms(now))}
            """
        }
        return """
        {"id": \(s(demoManhuntRoom)), "phase": "hunt", \(common),
         "myRole": "hunter", "startedAt": \(ms(now.addingTimeInterval(-360))), "huntStartedAt": \(ms(now.addingTimeInterval(-240))),
         "endsAt": \(ms(now.addingTimeInterval(1_560))), "nextPingAt": \(ms(now.addingTimeInterval(120))),
         "phaseEndsAt": \(ms(now.addingTimeInterval(1_560))),
         "runnerLiveUntil": null, "runnerQuiet": false, "claim": null, "catchCooldownUntil": null,
         "pings": [{"at": \(ms(now.addingTimeInterval(-60))), "runner": \(fix(51.5101, -0.1612, ago: 61)), "hunters": []}],
         "players": [\(seat("p_alex", "Alex", role: "hunter", host: true, fix: fix(51.5052, -0.1688, ago: 2))),
                     \(seat("p_sam", "Sam", role: "runner", host: false, fix: nil)),
                     \(seat("p_kit", "Kit", role: "hunter", host: false, fix: fix(51.5088, -0.1700, ago: 3))),
                     \(seat("p_robin", "Robin", role: "hunter", host: false, fix: fix(51.5079, -0.1625, ago: 1)))],
         "result": null, "standings": null, "winnerIds": [], "serverNow": \(ms(now))}
        """
    }

    // MARK: Draw & Guess

    /// Draw & Guess, easy, three players. Not mine: Sam is drawing a boat, 46
    /// seconds in — Robin has it, Alex guessed "ship" and then "bost" (close,
    /// which only Alex sees). Mine: Alex is drawing a kite, the first turn.
    static func drawGuessRoom(mine: Bool, clock: DemoClock) -> String {
        let now = clock.now
        func stroke(_ id: Int, _ color: String, _ width: Int, _ points: [[Int]]) -> String {
            "{\"id\": \(id), \"color\": \(s(color)), \"width\": \(width), \"points\": \(points)}"
        }
        let palette = #"["black","red","orange","yellow","green","blue","purple","brown","white"]"#
        if !mine {
            let boat = [
                stroke(1, "blue", 6, [[80, 830], [200, 800], [320, 830], [440, 800], [560, 830], [680, 800], [800, 830], [920, 800]]),
                stroke(2, "brown", 14, [[180, 640], [820, 640], [710, 770], [290, 770], [180, 640]]),
                stroke(3, "black", 14, [[500, 640], [500, 180]]),
                stroke(4, "red", 14, [[510, 200], [760, 590], [510, 590], [510, 200]]),
                stroke(5, "yellow", 32, [[150, 150], [170, 140], [190, 150], [170, 165], [150, 150]]),
            ]
            return """
            {"id": \(s(demoDrawGuessRoom)), "game": "draw-guess", "difficulty": "easy", "phase": "drawing",
             "hostId": "p_sam", "meId": "p_alex", "turnsEach": 1, "timeLimitMs": 80000, "pickMs": 10000, "revealMs": 5000,
             "phaseEndsAt": \(ms(now.addingTimeInterval(34))),
             "turn": {"index": 1, "of": 3, "drawerId": "p_sam", "startedAt": \(ms(now.addingTimeInterval(-46))),
                      "choices": null, "word": null, "hint": "b___",
                      "solvers": [{"id": "p_robin", "points": 5}], "drawerPoints": null, "ended": null,
                      "feed": [{"n": 1, "playerId": "p_alex", "name": "Alex", "kind": "guess", "text": "ship"},
                               {"n": 2, "playerId": "p_robin", "name": "Robin", "kind": "solved", "text": null},
                               {"n": 3, "playerId": "p_alex", "name": "Alex", "kind": "close", "text": "bost"}]},
             "drawing": {"revision": 14, "since": null, "strokes": \(list(boat)), "ops": null},
             "palette": \(palette), "widths": [6, 14, 32],
             "players": [
               {"id": "p_sam", "name": "Sam", "status": "joined", "isHost": true, "score": 4, "solved": false, "isDrawing": true},
               {"id": "p_alex", "name": "Alex", "status": "joined", "isHost": false, "score": 2, "solved": false, "isDrawing": false},
               {"id": "p_robin", "name": "Robin", "status": "joined", "isHost": false, "score": 5, "solved": true, "isDrawing": false}
             ],
             "standings": null, "winnerIds": [], "serverNow": \(ms(now))}
            """
        }
        let kite = [
            stroke(1, "purple", 14, [[500, 120], [720, 360], [500, 600], [280, 360], [500, 120]]),
            stroke(2, "purple", 6, [[500, 120], [500, 600]]),
            stroke(3, "purple", 6, [[280, 360], [720, 360]]),
            stroke(4, "black", 6, [[500, 600], [460, 680], [540, 760], [470, 850], [520, 930]]),
        ]
        return """
        {"id": \(s(demoDrawGuessMineRoom)), "game": "draw-guess", "difficulty": "easy", "phase": "drawing",
         "hostId": "p_alex", "meId": "p_alex", "turnsEach": 1, "timeLimitMs": 80000, "pickMs": 10000, "revealMs": 5000,
         "phaseEndsAt": \(ms(now.addingTimeInterval(55))),
         "turn": {"index": 0, "of": 3, "drawerId": "p_alex", "startedAt": \(ms(now.addingTimeInterval(-25))),
                  "choices": null, "word": "kite", "hint": "____",
                  "solvers": [], "drawerPoints": null, "ended": null,
                  "feed": [{"n": 1, "playerId": "p_sam", "name": "Sam", "kind": "guess", "text": "diamond"},
                           {"n": 2, "playerId": "p_robin", "name": "Robin", "kind": "guess", "text": "balloon"}]},
         "drawing": {"revision": 9, "since": null, "strokes": \(list(kite)), "ops": null},
         "palette": \(palette), "widths": [6, 14, 32],
         "players": [
           {"id": "p_alex", "name": "Alex", "status": "joined", "isHost": true, "score": 0, "solved": false, "isDrawing": true},
           {"id": "p_sam", "name": "Sam", "status": "joined", "isHost": false, "score": 0, "solved": false, "isDrawing": false},
           {"id": "p_robin", "name": "Robin", "status": "joined", "isHost": false, "score": 0, "solved": false, "isDrawing": false}
         ],
         "standings": null, "winnerIds": [], "serverNow": \(ms(now))}
        """
    }

    // MARK: - The leaderboard

    /// `GET api/native/games/leaderboard?window=`. Alex leads Boggle with a
    /// best set on a 5×5; Sam leads on wins; Wordle Race has no score and
    /// ranks by wins. Today is a smaller board than the week, all time a bigger
    /// one. Boggle and Wordle Race are left out of the store shots (marks).
    static func gamesLeaderboard(window: String) -> String {
        let scale: Int
        switch window {
        case "day": scale = 1
        case "all": scale = 9
        default: scale = 3
        }
        let shots = storeShotsSkipsWordle
        var games: [String] = []
        if !shots {
            games.append("""
            {"game": "boggle", "title": "Kelloggle", "scored": true, "rows": [
              {"rank": 1, "playerId": "p_alex", "name": "Alex", "best": \(14 + scale), "bestLabel": "5×5 · 2 minutes · medium", "wins": \(scale), "played": \(2 * scale)},
              {"rank": 2, "playerId": "p_sam", "name": "Sam", "best": \(9 + scale), "bestLabel": "4×4 · 90 seconds · easy", "wins": \(scale), "played": \(2 * scale)}
            ]}
            """)
        }
        games.append("""
        {"game": "maths-sprint", "title": "Quick Maths Sprint", "scored": true, "rows": [
          {"rank": 1, "playerId": "p_sam", "name": "Sam", "best": \(20 + scale), "bestLabel": "medium", "wins": \(scale), "played": \(scale + 1)},
          {"rank": 2, "playerId": "p_robin", "name": "Robin", "best": \(12 + scale), "bestLabel": "easy", "wins": 0, "played": \(scale)},
          {"rank": 3, "playerId": "p_alex", "name": "Alex", "best": 11, "bestLabel": "hard", "wins": 1, "played": \(scale + 1)}
        ]}
        """)
        if !shots {
            games.append("""
            {"game": "wordle-race", "title": "Word Race", "scored": false, "rows": [
              {"rank": 1, "playerId": "p_robin", "name": "Robin", "best": null, "bestLabel": null, "wins": \(scale), "played": \(scale)},
              {"rank": 2, "playerId": "p_alex", "name": "Alex", "best": null, "bestLabel": null, "wins": 0, "played": \(scale)}
            ]}
            """)
        }
        // The games each phone plays alone: "Beat the family" on Games.
        games.append("""
        {"game": "offline:snake", "title": "Snake", "scored": true, "rows": [
          {"rank": 1, "playerId": "p_sam", "name": "Sam", "best": 240, "bestLabel": "Classic", "wins": 0, "played": 6},
          {"rank": 2, "playerId": "p_alex", "name": "Alex", "best": 180, "bestLabel": "Classic", "wins": 0, "played": 4}
        ]},
        {"game": "offline:merge-2048", "title": "2048", "scored": true, "rows": [
          {"rank": 1, "playerId": "p_alex", "name": "Alex", "best": 12480, "bestLabel": "4×4", "wins": 0, "played": 3},
          {"rank": 2, "playerId": "p_robin", "name": "Robin", "best": 9316, "bestLabel": "4×4", "wins": 0, "played": 2}
        ]},
        {"game": "offline:pinball", "title": "Pinball", "scored": true, "rows": [
          {"rank": 1, "playerId": "p_robin", "name": "Robin", "best": 48250, "bestLabel": null, "wins": 0, "played": 2}
        ]}
        """)
        return """
        {"me": {"id": "p_alex"}, "window": \(s(window)), "from": null,
         "overall": [
           {"rank": 1, "playerId": "p_sam", "name": "Sam", "wins": \(2 * scale), "played": \(3 * scale + 1)},
           {"rank": 2, "playerId": "p_alex", "name": "Alex", "wins": \(scale + 1), "played": \(4 * scale + 1)},
           {"rank": 3, "playerId": "p_robin", "name": "Robin", "wins": \(scale), "played": \(2 * scale)}
         ],
         "games": [\(games.joined(separator: ","))]}
        """
    }
}

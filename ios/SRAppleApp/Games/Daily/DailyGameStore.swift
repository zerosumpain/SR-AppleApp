import Foundation

/// Today's game, for its card on Games and its page.
@MainActor
final class DailyGameStore: ObservableObject {
    static let shared = DailyGameStore()

    @Published private(set) var day: DailyGame?
    @Published private(set) var input = WordleInput()
    @Published private(set) var working = false
    /// The last refusal, in the site's words.
    @Published private(set) var problem: String?
    /// Bumped with each refused guess: the row shakes.
    @Published private(set) var shakes = 0
    /// The site does not offer it (404): the card is not drawn.
    @Published private(set) var missing = false

    private let client = SiteClient.shared
    private static let path = "api/native/games/daily"

    var canType: Bool { day.map { !$0.word.done } ?? false }

    func load() async {
        do {
            take(try await client.send(Self.path))
            problem = nil
        } catch is CancellationError {
            return
        } catch SiteError.status(let code, _) where code == 404 || code == 403 {
            missing = true
        } catch {
            if (error as? URLError)?.code == .cancelled { return }
            // A day already on screen stays; only an empty page needs a reason.
            if day == nil { problem = error.localizedDescription }
        }
    }

    // MARK: - The word

    func press(_ letter: Character) {
        guard canType, !working else { return }
        problem = nil
        if input.add(letter) { SRHaptic.select() }
    }

    func delete() {
        guard canType, !working else { return }
        problem = nil
        if input.delete() { SRHaptic.select() }
    }

    func submit() async {
        guard let day, canType, !working else { return }
        guard input.isComplete else {
            refuse("\(day.word.length) letters, please.")
            return
        }
        if await send(Move(date: day.date, action: "guess", word: input.word)) {
            input = WordleInput(length: self.day?.word.length ?? 5)
            if self.day?.word.solved == true { SRHaptic.ok() } else { SRHaptic.tap() }
        }
    }

    // MARK: - The question

    func vote(_ personId: String) async {
        guard let day, !working, day.question.mine != personId else { return }
        SRHaptic.tap()
        _ = await send(Move(date: day.date, action: "vote", for: personId))
    }

    // MARK: -

    private func take(_ next: DailyGame) {
        missing = false
        // Midnight passed: whatever was half typed was for another word.
        if next.date != day?.date || next.word.length != input.length { input = WordleInput(length: next.word.length) }
        if next != day { day = next }
    }

    private func refuse(_ sentence: String) {
        problem = sentence
        shakes += 1
        SRHaptic.bad()
    }

    private func send(_ move: Move) async -> Bool {
        working = true
        defer { working = false }
        do {
            let next: DailyGame = try await client.send(Self.path, method: "POST", body: try JSONEncoder().encode(move))
            take(next)
            problem = nil
            return true
        } catch SiteError.status(let code, let sentence) where code == 409 {
            // A new day, or finished on another phone: show what is true now.
            await load()
            refuse(sentence)
            return false
        } catch {
            refuse(error.localizedDescription)
            return false
        }
    }

    /// The POST's body. Nil fields are left out of the JSON.
    private struct Move: Encodable {
        let date: String
        let action: String
        var word: String? = nil
        var `for`: String? = nil
    }
}

/// Sends this phone's bests to the family's boards, and reads everybody's.
@MainActor
final class FamilyBestsStore: ObservableObject {
    @Published private(set) var cards: [FamilyBests.Card] = []

    private static let sentKey = "games.bests.sent.v1"
    private static let phoneKey = "games.bests.phone.v1"

    func refresh() async {
        guard SRDemo.isOn || SiteClient.shared.isPaired else { return }
        let bests = SRDemo.isOn ? [] : FamilyBests.onPhone()
        if !SRDemo.isOn { file(bests) }
        do {
            let board: GameLeaderboard = try await SiteClient.shared.send("api/native/games/leaderboard?window=all")
            var boards: [String: [FamilyBests.Row]] = [:]
            for game in board.games where game.game.hasPrefix(OfflineResultUpload.gamePrefix) {
                let id = String(game.game.dropFirst(OfflineResultUpload.gamePrefix.count))
                boards[id] = game.rows.compactMap { row in
                    row.best.map { FamilyBests.Row(playerId: row.playerId, name: row.name, best: Int($0)) }
                }
            }
            let next = FamilyBests.cards(boards: boards, meId: board.meId, onPhone: bests)
            if next != cards { cards = next }
        } catch {
            // Quietly: a strip that keeps what it had, or is not there yet.
        }
    }

    /// Queue anything better than the site has heard; the queue does the retrying.
    private func file(_ bests: [PhoneBest]) {
        let defaults = UserDefaults.standard
        var sent = (defaults.dictionary(forKey: Self.sentKey) as? [String: Int]) ?? [:]
        let news = FamilyBests.unsent(bests, sent: sent)
        guard !news.isEmpty else { return }
        let phone = defaults.string(forKey: Self.phoneKey) ?? {
            let made = String(UUID().uuidString.prefix(8)).lowercased()
            defaults.set(made, forKey: Self.phoneKey)
            return made
        }()
        for best in news {
            OfflineResultStore.shared.record(OfflineResult(
                id: "best-\(best.game)-\(phone)-\(best.score)", game: best.game, title: best.title, mode: .solo,
                finishedAt: (Date().timeIntervalSince1970 * 1000).rounded(), players: 1, bots: 0, rank: 1,
                score: best.score, won: false, detail: best.detail, opponents: []))
            sent[best.game] = best.score
        }
        defaults.set(sent, forKey: Self.sentKey)
    }
}

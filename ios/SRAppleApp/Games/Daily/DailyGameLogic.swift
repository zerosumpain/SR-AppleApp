import Foundation

// Today's game: one five-letter word and one question about the family, the
// same for everyone, played whenever each person has two minutes
// (`GET/POST api/native/games/daily`). Every other shared game needs the
// family free at the same moment; this one does not.
//
// The site deals the day, judges each guess and holds back how the others did
// until I have finished. Foundation only, so the Linux harness tests it.

/// The day, as the site lets me see it.
struct DailyGame: Decodable, Equatable {
    struct Word: Decodable, Equatable {
        let length: Int
        let max: Int
        let guesses: [WordleRow]
        let done: Bool
        let solved: Bool
        /// Sent once I have finished.
        let answer: String?
    }

    /// Somebody else who has started. `solved` and `marks` are nil until I finish.
    struct Other: Decodable, Equatable, Identifiable {
        let id: String
        let name: String
        let done: Bool
        let solved: Bool?
        let marks: [[WordleMark]]?
    }

    struct Person: Decodable, Equatable, Identifiable {
        let id: String
        let name: String
    }

    struct Votes: Decodable, Equatable, Identifiable {
        let id: String
        let name: String
        let votes: Int
    }

    struct Question: Decodable, Equatable {
        let text: String
        let people: [Person]
        /// Who I picked.
        let mine: String?
        /// Everyone's picks, sent once I have picked.
        let tally: [Votes]?
        let answered: Int
    }

    struct Yesterday: Decodable, Equatable {
        let word: String
        let question: String
        let tally: [Votes]
    }

    struct WeekRow: Decodable, Equatable, Identifiable {
        let id: String
        let name: String
        let points: Int
        let played: Int
    }

    let date: String
    let meId: String
    let word: Word
    let others: [Other]
    let question: Question
    let yesterday: Yesterday?
    let streak: Int
    let week: [WeekRow]

    /// Nothing left for me to do today.
    var finished: Bool { word.done && question.mine != nil }
}

/// What the page and its card on Games say.
enum DailyWords {
    /// The card's line.
    static func card(_ day: DailyGame?) -> String {
        guard let day else { return "One word and one question, the same for everyone." }
        if !day.word.done {
            if !day.word.guesses.isEmpty {
                let left = day.word.max - day.word.guesses.count
                return left == 1 ? "One guess left." : "\(left) guesses left."
            }
            let done = day.others.filter(\.done).map(\.name)
            guard !done.isEmpty else { return "One word and one question. Nobody has played yet." }
            return "\(names(done)) \(done.count == 1 ? "has" : "have") played. Your turn."
        }
        if day.question.mine == nil { return "Word done. Now the question: \(day.question.text)" }
        let waiting = day.others.filter { !$0.done }.map(\.name)
        if !waiting.isEmpty { return "\(result(day)) \(names(waiting)) still playing." }
        return "\(result(day)) A new one tomorrow."
    }

    /// "Got it in 4." / "Missed it today."
    static func result(_ day: DailyGame) -> String {
        guard day.word.solved else { return "Missed it today." }
        return day.word.guesses.count == 1 ? "Got it first time!" : "Got it in \(day.word.guesses.count)."
    }

    /// Under the finished board.
    static func finished(_ day: DailyGame) -> String {
        if day.word.solved { return result(day) }
        guard let answer = day.word.answer else { return "Out of guesses." }
        return "Out of guesses. It was \(answer.uppercased())."
    }

    static func streak(_ days: Int) -> String? {
        days < 2 ? nil : "\(days) days in a row"
    }

    /// Another person's line, once I may see it.
    static func other(_ other: DailyGame.Other) -> String {
        guard other.done else { return "Still playing" }
        guard let solved = other.solved else { return "Finished" }
        guard solved else { return "Missed it" }
        guard let marks = other.marks else { return "Got it" }
        return "Got it in \(marks.count)"
    }

    /// The question's result: "Sam, by a mile", "Sam and Alex, level".
    static func verdict(_ tally: [DailyGame.Votes]) -> String? {
        guard let top = tally.first else { return nil }
        let level = tally.filter { $0.votes == top.votes }.map(\.name)
        let total = tally.reduce(0) { $0 + $1.votes }
        if total == 1 { return "One answer so far." }
        if level.count > 1 { return "\(names(level)) are level." }
        if top.votes == total { return "Everyone says \(top.name)." }
        return "\(top.name), with \(top.votes) of \(total)."
    }

    /// "Sam", "Sam and Alex", "Sam, Alex and Kit".
    static func names(_ all: [String]) -> String {
        guard all.count > 1, let last = all.last else { return all.first ?? "" }
        return all.dropLast().joined(separator: ", ") + " and " + last
    }

    /// Points for a word, said once under the week's table.
    static let scoring = "Six points for getting it first time, down to one for the last guess."
}

/// Who a new game asks, remembered from last time: a family plays with the
/// same people, and picking them by hand each time is the slowest part of
/// starting. Kept per game, so a game played alone stays alone.
struct GameInviteMemory {
    var defaults: UserDefaults = .standard

    static let key = "games.invited.v1"
    private static let lastGroup = "last"

    private func book() -> [String: [String]] {
        (defaults.dictionary(forKey: Self.key) as? [String: [String]]) ?? [:]
    }

    /// The people to have ticked when `game`'s sheet opens. `most` is how many
    /// the game seats, the host included; a group too big for it is not guessed at.
    func suggestion(game: String, people: [String], fewest: Int, most: Int?) -> Set<String> {
        let saved = book()
        let here = Set(people)
        if let mine = saved[game] { return fitting(Set(mine).intersection(here), most: most) }
        // Two in the family and a game for two: there is only one person to ask.
        if fewest >= 2, people.count == 1 { return here }
        // Never started: a game that needs company offers the last company kept.
        guard fewest >= 2, let last = saved[Self.lastGroup] else { return [] }
        return fitting(Set(last).intersection(here), most: most)
    }

    func remember(game: String, invited: Set<String>) {
        var saved = book()
        saved[game] = invited.sorted()
        if !invited.isEmpty { saved[Self.lastGroup] = invited.sorted() }
        defaults.set(saved, forKey: Self.key)
    }

    private func fitting(_ group: Set<String>, most: Int?) -> Set<String> {
        guard let most, group.count + 1 > most else { return group }
        return []
    }
}

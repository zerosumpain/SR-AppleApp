import Foundation

extension SRDemoFixtures {
    /// `GET/POST api/native/games/daily`, in memory for the session: two
    /// guesses in, and "plant" finds it. Any other word is taken as a wrong
    /// guess, marked as the site would.
    static func dailyGame(method: String, body: Data?, clock: DemoClock) -> String? {
        DailyDemo.shared.route(method: method, body: body, date: clock.date(minutesAgo: 0))
    }
}

/// The demo's day, held for as long as the app runs. Requests are answered off
/// the main thread, so it keeps its own lock.
final class DailyDemo: @unchecked Sendable {
    static let shared = DailyDemo()

    private let lock = NSLock()
    private var guesses = ["crane", "slant"]
    private var vote: String?
    private static let answer = "plant"

    func route(method: String, body: Data?, date: Date) -> String? {
        lock.lock()
        defer { lock.unlock() }
        if method == "POST" {
            let fields = body.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
            if let word = fields["word"] as? String, !done { guesses.append(word.lowercased()) }
            if let pick = fields["for"] as? String { vote = pick }
        } else if method != "GET" {
            return nil
        }
        return wire(date)
    }

    private var solved: Bool { guesses.last == Self.answer }
    private var done: Bool { solved || guesses.count >= 6 }

    /// Greens first, then ambers for the letters still unspent.
    static func marks(_ guess: String, answer: String) -> [String] {
        let g = Array(guess), a = Array(answer)
        var out = [String](repeating: "absent", count: g.count)
        var spare: [Character: Int] = [:]
        for i in g.indices {
            if i < a.count, g[i] == a[i] { out[i] = "correct" } else if i < a.count { spare[a[i], default: 0] += 1 }
        }
        for i in g.indices where out[i] == "absent" {
            if let n = spare[g[i]], n > 0 {
                out[i] = "present"
                spare[g[i]] = n - 1
            }
        }
        return out
    }

    private func wire(_ date: Date) -> String {
        let day = ISO8601DateFormatter().string(from: date).prefix(10)
        func row(_ word: String) -> String {
            "[" + Self.marks(word, answer: Self.answer).map { "\"\($0)\"" }.joined(separator: ",") + "]"
        }
        let mine = guesses.map { "{\"word\": \"\($0)\", \"marks\": \(row($0))}" }.joined(separator: ",")
        let sam = "[" + ["stare", "plate", "plant"].map(row).joined(separator: ",") + "]"
        let tally = vote.map { pick -> String in
            var votes = ["p_sam": 2, "p_robin": 1, "p_alex": 0]
            votes[pick, default: 0] += 1
            let names = ["p_sam": "Sam", "p_robin": "Robin", "p_alex": "Alex"]
            return "[" + votes.filter { $0.value > 0 }.sorted { ($1.value, $0.key) < ($0.value, $1.key) }
                .map { "{\"id\": \"\($0.key)\", \"name\": \"\(names[$0.key] ?? "Kit")\", \"votes\": \($0.value)}" }.joined(separator: ",") + "]"
        }
        return """
        {"date": "\(day)", "meId": "p_alex",
         "word": {"length": 5, "max": 6, "guesses": [\(mine)], "done": \(done), "solved": \(solved),
                  "answer": \(done ? "\"\(Self.answer)\"" : "null")},
         "others": [
           {"id": "p_sam", "name": "Sam", "done": true, "solved": \(done ? "true" : "null"), "marks": \(done ? sam : "null")},
           {"id": "p_robin", "name": "Robin", "done": false, "solved": null, "marks": \(done ? "[\(row("house"))]" : "null")}
         ],
         "question": {"text": "Who would last longest without their phone?",
           "people": [{"id": "p_alex", "name": "Alex"}, {"id": "p_robin", "name": "Robin"}, {"id": "p_sam", "name": "Sam"}],
           "mine": \(vote.map { "\"\($0)\"" } ?? "null"), "tally": \(tally ?? "null"), "answered": \(vote == nil ? 3 : 4)},
         "yesterday": {"word": "bread", "question": "Who takes the longest to get ready?",
           "tally": [{"id": "p_robin", "name": "Robin", "votes": 2}, {"id": "p_alex", "name": "Alex", "votes": 1}]},
         "streak": \(done ? 4 : 3),
         "week": [{"id": "p_sam", "name": "Sam", "points": 13, "played": 3}, {"id": "p_alex", "name": "Alex", "points": \(solved ? 12 : 8), "played": \(done ? 3 : 2)},
                  {"id": "p_robin", "name": "Robin", "points": 5, "played": 2}],
         "serverNow": \(Int64(date.timeIntervalSince1970 * 1000))}
        """
    }
}

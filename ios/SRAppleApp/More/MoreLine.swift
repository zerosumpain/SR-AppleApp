import Foundation

// The top of More as one line (John, 2026-12-22, of Home: "i want the same
// design system approach to flow through"): what is waiting behind the doors,
// each a stop that opens the right one, and then the doors.
//
// The small doors have room for a name and no more, so this is the only place
// on the page that says what they are holding.
//
// Foundation only and pure, so every rule is a unit test the Linux harness
// runs (`scripts/home-check.sh`).
enum MoreLine {
    struct Facts: Equatable {
        /// Captures is recording on this phone now.
        var recording = false
        /// Flows that stopped to ask something, and ones that failed, by name.
        var asking: [String] = []
        var failing: [String] = []
        /// Tasks done and waiting for this parent.
        var toConfirm = 0
        var toDo = 0
        var nextTask: String? = nil
        /// The next trip's open questions, most important first, and its name.
        var questions: [String] = []
        var trip: String? = nil
        /// Daydream's notes waiting for a call.
        var ideas = 0
        var followUps = 0
        /// Recordings still on this phone.
        var unsent = 0
        /// Backlog items picked for this person.
        var forMe = 0
    }

    struct Waiting: Equatable, Identifiable {
        let id: String
        /// The door it is behind: `MoreScreen.Item.id`.
        let door: String
        /// In the sentence, "2 ideas to decide". Nil is going on, not waiting.
        var phrase: String? = nil
        let title: String
        let detail: String
        let figure: String
        var tone: HomeInsight.Tone = .plain
    }

    /// Stops shown at once: the doors are what the page is for.
    static let most = 4

    /// What is behind the doors, the most pressing first. PURE.
    static func waiting(_ f: Facts) -> [Waiting] {
        var out: [Waiting] = []
        if f.recording {
            out.append(Waiting(id: "recording", door: "captures", title: "Recording", detail: "Open Captures to stop or keep it", figure: "Now", tone: .bad))
        }
        if !f.asking.isEmpty {
            out.append(Waiting(id: "asking", door: "flows", phrase: "\(counted(f.asking.count, "flow")) with a question",
                               title: f.asking.count == 1 ? "A flow has a question" : "Flows have questions",
                               detail: named(f.asking), figure: "\(f.asking.count)", tone: .warn))
        }
        if !f.failing.isEmpty {
            out.append(Waiting(id: "failing", door: "flows", phrase: "\(counted(f.failing.count, "flow")) failing",
                               title: f.failing.count == 1 ? "Flow failing" : "Flows failing",
                               detail: named(f.failing), figure: "\(f.failing.count)", tone: .bad))
        }
        if f.toConfirm > 0 {
            out.append(Waiting(id: "confirm", door: "tasks", phrase: "\(counted(f.toConfirm, "task")) to confirm", title: "Tasks to confirm",
                               detail: "Done, and waiting for a parent", figure: "\(f.toConfirm)"))
        }
        if let first = f.questions.first {
            let trip = f.trip ?? "Your trip"
            out.append(Waiting(id: "questions", door: "trips", phrase: "\(counted(f.questions.count, "question")) about \(f.trip ?? "your trip")",
                               title: f.questions.count == 1 ? "\(trip) has a question" : "\(trip) has questions",
                               detail: first, figure: "\(f.questions.count)"))
        }
        if f.ideas > 0 {
            out.append(Waiting(id: "ideas", door: "daydream", phrase: "\(counted(f.ideas, "idea")) to decide", title: "Ideas to decide",
                               detail: "What jkai spotted in your days", figure: "\(f.ideas)"))
        }
        if f.followUps > 0 {
            out.append(Waiting(id: "follow-ups", door: "captures", phrase: "\(counted(f.followUps, "follow-up")) to decide", title: "Follow-ups to decide",
                               detail: "From what you recorded", figure: "\(f.followUps)"))
        }
        if f.toDo > 0 {
            out.append(Waiting(id: "to-do", door: "tasks", phrase: "\(counted(f.toDo, "task")) to do", title: "Tasks to do",
                               detail: f.nextTask.map { "Next: \($0)" } ?? "On the family’s list", figure: "\(f.toDo)"))
        }
        if f.forMe > 0 {
            out.append(Waiting(id: "for-me", door: "backlog", phrase: "\(counted(f.forMe, "pick")) for you", title: "Picked for you",
                               detail: "On the family’s backlog", figure: "\(f.forMe)"))
        }
        if f.unsent > 0 {
            out.append(Waiting(id: "unsent", door: "captures", title: f.unsent == 1 ? "Recording to send" : "Recordings to send",
                               detail: "Still on this iPhone", figure: "\(f.unsent)"))
        }
        return out
    }

    /// The ones with a stop of their own, the most pressing first. Never all
    /// but one: a single one left over gets its stop too. PURE.
    static func shown(_ waiting: [Waiting]) -> [Waiting] {
        waiting.count <= most ? waiting : Array(waiting.prefix(most - 1))
    }

    /// Where the others are, so the stops and the sentence's count agree:
    /// their doors say the same. PURE.
    static func rest(_ waiting: [Waiting]) -> String? {
        let left = waiting.dropFirst(shown(waiting).count).filter { $0.phrase != nil }.count
        return left == 0 ? nil : "\(left) more on the doors below"
    }

    /// "You have 1 task to confirm and 2 ideas to decide." PURE.
    static func sentence(_ waiting: [Waiting]) -> LineSentence {
        let phrases = waiting.compactMap(\.phrase)
        switch phrases.count {
        case 0: return LineSentence(runs: [.init("Nothing is waiting on you here.")])
        case 1: return LineSentence(runs: [.init("You have "), .init(phrases[0], .strong), .init(".")])
        case 2: return LineSentence(runs: [.init("You have "), .init(phrases[0], .strong), .init(" and "), .init(phrases[1], .strong), .init(".")])
        default: return LineSentence(runs: [.init("\(phrases.count) things", .strong), .init(" are waiting on you.")])
        }
    }

    private static func counted(_ n: Int, _ thing: String) -> String { "\(n) \(thing)\(n == 1 ? "" : "s")" }

    private static func named(_ names: [String]) -> String {
        names.count <= 2 ? FamilyLine.listed(names) : "\(names[0]), \(names[1]) and \(names.count - 2) more"
    }
}

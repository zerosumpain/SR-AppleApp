import Foundation

// What Landgrab says on the line: the top of its map in words, and what goes
// beside a person's mark or an outing's. The rules, and what VoiceOver reads,
// are in `LandgrabModels.swift`.

extension Landgrab {
    // MARK: The family's ground

    /// "The Kellys have explored 18.4 km², 1.3 km² of it new today."
    static func lead(_ explored: LandgrabExplored) -> LineSentence {
        guard explored.total.cells > 0 else { return LineSentence(runs: [.init(exploredSentence(explored))]) }
        var runs: [LineSentence.Run] = [.init("\(exploredLead(explored)) "), .init(area(explored.total.km2), .strong)]
        let today = explored.todayNew.cells > 0, new = today ? explored.todayNew : explored.weekNew
        if new.cells > 0 {
            runs += [.init(", "), .init(area(new.km2), .good), .init(" of it new \(today ? "today" : "this week")")]
        }
        return LineSentence(runs: runs + [.init(".")])
    }

    /// "1.3 km² new today, 2.0 km² this week"
    static func news(_ explored: LandgrabExplored) -> String {
        let today = explored.todayNew.cells > 0 ? "\(area(explored.todayNew.km2)) new today" : nil
        let week = explored.weekNew.cells > explored.todayNew.cells ? "\(area(explored.weekNew.km2)) \(today == nil ? "new this week" : "this week")" : nil
        let news = [today, week].compactMap { $0 }
        return news.isEmpty ? "Nothing new this week yet" : news.joined(separator: ", ")
    }

    // MARK: The week's game

    /// "312 hexes changed hands this week, and Lee won the most."
    static func lead(_ changes: LandgrabChanges, weekLabel: String, name: (String?) -> String) -> LineSentence {
        let when = phrase(weekLabel), count = changes.hexes.count
        guard count > 0 else { return LineSentence(runs: [.init("No ground", .strong), .init(" changed hands \(when).")]) }
        // The site leaves the smallest changes out of a very big week.
        var runs: [LineSentence.Run] = [.init(changes.truncated ? "At least \(hexes(count))" : hexes(count), .strong), .init(" changed hands \(when)")]
        var won: [String: Int] = [:]
        for owner in changes.hexes.compactMap(\.owner) { won[owner, default: 0] += 1 }
        let most = won.values.max() ?? 0, leaders = won.filter { $0.value == most }.map(\.key)
        if leaders.count == 1, let leader = leaders.first {
            runs.append(won.count == 1 ? .init(count == 1 ? ", won by " : ", all won by ") : .init(", and "))
            runs.append(.init(name(leader), .strong))
            if won.count > 1 { runs.append(.init(" won the most")) }
        }
        return LineSentence(runs: runs + [.init(".")])
    }

    /// "1st, won 41 hexes, lost 3"
    static func standing(_ person: LandgrabPerson, tied: Bool) -> String {
        let place = FamilySteps.ordinal(person.rank)
        return [tied ? "Joint \(place)" : place, person.won == 0 ? "won none" : "won \(hexes(person.won))",
                person.lost == 0 ? "lost none" : "lost \(figure(person.lost))"].joined(separator: ", ")
    }

    /// How a person's week measures up to the best one, by the figure beside
    /// it: ground lost overall is no bar at all.
    static func share(_ person: LandgrabPerson, in people: [LandgrabPerson]) -> Double {
        guard let top = people.map(\.net).max(), top > 0 else { return 0 }
        return Double(max(0, person.net)) / Double(top)
    }

    /// "Sat 09:12, 3.4 km, closed a loop, 9 from John"
    static func outing(_ change: LandgrabChange, name: (String?) -> String) -> String? {
        let words = [shortTime(change.activity?.startedAt ?? change.at), distance(change.activity?.distanceM),
                     change.activity?.loop == true ? "closed a loop" : nil, taken(change, name: name)].compactMap { $0 }
        return words.isEmpty ? nil : words.joined(separator: ", ")
    }
}

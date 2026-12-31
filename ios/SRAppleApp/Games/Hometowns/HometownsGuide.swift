import Foundation

// What to do next, worked out from the frame: the town's goals (the checklist
// it must meet to move up a tier) and the ONE step the Town screen suggests.
// Kept apart from the views so both can be tested on their own. The server
// judges the checklist; this only names what it said (`civicMemo.check`).

/// One thing the town needs before it moves up.
struct HometownsGoal: Equatable, Identifiable {
    let id: String
    let done: Bool

    /// What the map page is asked for when the mayor wants a spot for it.
    var ask: String { "check:\(id)" }
}

struct HometownsGoals: Equatable {
    /// The tier being worked towards (5 is the Great Metropolis title).
    let tier: Int
    /// People living here, and how many the tier takes (0: no head-count to reach).
    let people: Int
    let peopleNeeded: Int
    let items: [HometownsGoal]

    /// The items of each tier in the engine's order (tiers.ts CHECKLISTS), which the bits of `met` follow.
    static let lists: [[String]] = [
        [],
        ["water90", "market", "school", "green70", "approval50"],
        ["surgery70", "police50", "fire70", "power95", "primary80", "jobs90", "approval55"],
        ["secondary75", "healthCentre", "libraryMuseum", "bus40", "safety60", "jobs90", "approval55"],
        ["university", "culture60", "transit20", "landmarks2", "pollution45", "ratingA", "approval60"],
        ["culture75"],
    ]

    /// Nil for a tier this build does not know. A memo for another tier (the
    /// month a town moves up), or of another length (a newer checklist),
    /// ticks nothing rather than the wrong things.
    static func of(tier: Int, population: Int, check: HometownsCheck?) -> HometownsGoals? {
        let next = tier + 1
        guard tier >= 0, lists.indices.contains(next) else { return nil }
        let ids = lists[next]
        let met = check.map { $0.tier == next && $0.items == ids.count ? $0.met : 0 } ?? 0
        let floors = HometownsCatalogue.tierPopulation
        return HometownsGoals(tier: next, people: population,
                              peopleNeeded: floors.indices.contains(next) ? floors[next] : 0,
                              items: ids.enumerated().map { HometownsGoal(id: $1, done: met & (1 << $0) != 0) })
    }

    static func of(_ town: HometownsTown) -> HometownsGoals? {
        of(tier: town.tier, population: town.population, check: town.check)
    }

    var enoughPeople: Bool { people >= peopleNeeded }
    /// Goals met and goals in all, the head-count being one of them.
    var total: Int { items.count + (peopleNeeded > 0 ? 1 : 0) }
    var done: Int { items.filter(\.done).count + (peopleNeeded > 0 && enoughPeople ? 1 : 0) }
    var allDone: Bool { done == total }
}

/// The one suggestion on the Town screen: who says it, one line, one button.
struct HometownsNextStep: Equatable {
    let advisor: String
    let line: String
    let button: String
    /// A deep link for `HometownsStore.follow`.
    let action: String

    /// The advisors' first card that has something to press, else the first
    /// goal still open. A child only ever hears lines this build has words for.
    static func of(advisors: [HometownsAdvisorCard], goals: HometownsGoals?, copy: HometownsCopy, level: HometownsCopyLevel) -> HometownsNextStep? {
        for card in advisors {
            guard let action = card.action, copy.has("advisor.\(card.key)"), copy.has("action.\(action)") else { continue }
            return HometownsNextStep(advisor: card.advisor, line: copy.line("advisor.\(card.key)", level),
                                     button: copy.line("action.\(action)", level), action: action)
        }
        guard let goals else { return nil }
        if let goal = goals.items.first(where: { !$0.done && copy.has("check.\($0.id)") }) {
            return HometownsNextStep(advisor: "bramble", line: "Next goal: \(copy.line("check.\(goal.id)", level)).",
                                     button: "Find a spot", action: goal.ask)
        }
        guard !goals.enoughPeople else { return nil }
        return HometownsNextStep(advisor: "bramble", line: level == .kid ? "Let's make room for more people." : "All goals met but one: more people.",
                                 button: "Find a spot", action: "check:people")
    }
}

/// The policy cards that cover the whole town (content.ts POLICIES). The three
/// painted ones need an area drawn on the map, which the app cannot do yet.
enum HometownsPolicies {
    static let cards: [(id: String, tier: Int)] = [
        ("litterPickers", 1), ("neighbourhoodWatch", 1), ("farmersMarket", 1), ("smokeAlarms", 1),
        ("cleanAirRules", 2), ("nightMarket", 2), ("freeBusFridays", 2), ("readingChallenge", 2), ("treePlanting", 2),
        ("startupHoliday", 2), ("shortLetLimits", 2), ("tourismPromotion", 2), ("greenEnergyPledge", 3),
    ]

    static func open(tier: Int) -> [String] { cards.filter { $0.tier <= tier }.map(\.id) }
}

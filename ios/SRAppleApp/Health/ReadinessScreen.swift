import SwiftUI
import HealthKit

// MARK: - Move, Exercise and Stand, from this iPhone

/// Today's three Activity rings, read from Apple Health on the phone.
///
/// `MoveRingStore` reads Move alone; Home's line and the top of Health draw
/// all three, nested the way the Watch draws them, so this reads the whole
/// summary. Same rules: no permission sheet from here (the companion
/// asks for the activity summary), and nothing granted reads as no rings,
/// not as a screen that opens on a system prompt.
@MainActor
final class ActivityRingsStore: ObservableObject {
    /// One watch on Apple Health for Home, Health and Chat.
    static let shared = ActivityRingsStore()

    struct Ring: Equatable, Sendable, Identifiable {
        let key: String
        let label: String
        let value: Double
        let goal: Double
        /// "kcal", "min" or "h".
        let unit: String

        var id: String { key }
        var fraction: Double { goal > 0 ? value / goal : 0 }
        /// "412 / 600 kcal".
        var spoken: String { "\(label) \(Int(value.rounded())) of \(Int(goal.rounded())) \(unit)" }
    }

    struct Rings: Equatable, Sendable {
        let move: Ring?
        let exercise: Ring?
        let stand: Ring?

        /// Outermost first, as they nest.
        var all: [Ring?] { [move, exercise, stand] }
        var isEmpty: Bool { move == nil && exercise == nil && stand == nil }
    }

    @Published private(set) var rings: Rings?

    private let store = HKHealthStore()
    private var query: HKActivitySummaryQuery?
    private var day: DateComponents?

    /// Start watching today's rings, or re-point the watch at a new day.
    /// Cheap to call on every refresh: a query already on today is left alone.
    func start(now: Date = Date()) {
        // Demo mode has no HealthKit to read: the rings the screenshots show.
        if SRDemo.isOn {
            rings = Self.demo
            return
        }
        guard HKHealthStore.isHealthDataAvailable() else { return }
        let calendar = Calendar.current
        var today = calendar.dateComponents([.era, .year, .month, .day], from: now)
        today.calendar = calendar
        if query != nil, day == today { return }
        stop()
        day = today

        let predicate = HKQuery.predicate(forActivitySummariesBetweenStart: today, end: today)
        let handler: (HKActivitySummaryQuery, [HKActivitySummary]?, Error?) -> Void = { [weak self] _, summaries, _ in
            let latest = summaries?.last.map(Self.rings(from:))
            Task { @MainActor in self?.rings = latest }
        }
        let summaryQuery = HKActivitySummaryQuery(predicate: predicate, resultsHandler: handler)
        summaryQuery.updateHandler = handler
        store.execute(summaryQuery)
        query = summaryQuery
    }

    func stop() {
        if let query { store.stop(query) }
        query = nil
    }

    nonisolated static func rings(from summary: HKActivitySummary) -> Rings {
        let move = MoveRingStore.reading(from: summary).map {
            Ring(key: "move", label: "Move", value: $0.value, goal: $0.goal, unit: $0.unit)
        }
        var exercise: Ring?
        if let goal = summary.exerciseTimeGoal?.doubleValue(for: .minute()), goal > 0 {
            exercise = Ring(key: "exercise", label: "Exercise",
                            value: summary.appleExerciseTime.doubleValue(for: .minute()), goal: goal, unit: "min")
        }
        var stand: Ring?
        if let goal = summary.standHoursGoal?.doubleValue(for: .count()), goal > 0 {
            stand = Ring(key: "stand", label: "Stand",
                         value: summary.appleStandHours.doubleValue(for: .count()), goal: goal, unit: "h")
        }
        return Rings(move: move, exercise: exercise, stand: stand)
    }

    nonisolated static let demo = Rings(
        move: Ring(key: "move", label: "Move", value: 412, goal: 600, unit: "kcal"),
        exercise: Ring(key: "exercise", label: "Exercise", value: 22, goal: 30, unit: "min"),
        stand: Ring(key: "stand", label: "Stand", value: 9, goal: 12, unit: "h")
    )
}

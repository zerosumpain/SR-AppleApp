import Foundation
import HealthKit
import WidgetKit

/// The family step board, from the site (`GET /api/native/family/steps`).
///
/// Shared — Today's card, the Steps page and the widget bridge all read one
/// board, so the page opens on the numbers the card showed. The site refreshes
/// the board every fifteen minutes; this phone's own Apple Health count is
/// laid over the caller's row when it is higher (`FamilySteps.withLive`).
@MainActor
final class FamilyStepsStore: ObservableObject {
    static let shared = FamilyStepsStore()
    /// The silent push's category: "send your steps and where you are".
    nonisolated static let reportCategory = "family-report"

    /// A round of "ask everyone" while its answers are coming in: how many
    /// people the site woke. Nil when none is out.
    @Published private(set) var asking: Int?

    /// As the site sent it.
    @Published private(set) var board: FamilyStepsBoard?
    /// This iPhone's steps today, from Apple Health; nil when unreadable.
    @Published private(set) var live: Int?
    @Published private(set) var loaded = false
    @Published var message: String?

    /// Steps opened while Home is reading the board waits for that read, rather
    /// than saying nobody is on it.
    private let reading = SharedRead()

    /// What every screen draws: the board, with this phone's count in.
    var shown: FamilyStepsBoard? {
        guard let board else { return nil }
        // Only on today's board, and only for this phone's own person —
        // "View as" shows somebody else's seat, and this phone's count is not
        // theirs.
        guard AccessStore.shared.viewingAs == nil, FamilySteps.isToday(board) else { return board }
        return FamilySteps.withLive(board, liveSteps: live)
    }

    func load() async {
        guard SiteClient.shared.isPaired else { return }
        await reading.join { await self.read() }
    }

    private func read() async {
        defer { loaded = true }
        do {
            let fetched: FamilyStepsBoard = try await SiteClient.shared.send("api/native/family/steps")
            board = fetched
            message = nil
            FamilyWidgetBridge.save(steps: fetched)
        } catch is CancellationError {
            return
        } catch {
            if (error as? URLError)?.code == .cancelled { return }
            // Authentication failures discard the sensitive cached board.
            if let failure = error as? SiteError, failure.status == 401 || failure.status == 403 {
                board = nil; FamilyWidgetBridge.clear()
            }
            // Yesterday's board is no answer about today.
            message = board.map { FamilySteps.isToday($0) } == true ? nil : Self.sentence(for: error)
        }
        if AccessStore.shared.viewingAs == nil { live = await LiveSteps.today() }
    }

    /// Opening Steps asks every other family phone, by a silent push, to
    /// send its steps and where it is now (John, 2026-10-27), then re-reads
    /// the board and the family's places as the answers land: phones take a
    /// few seconds to wake, and the site re-reads the counts at about 25 s
    /// and 60 s. The site holds a round to one a minute for the family, so
    /// opening the page twice wakes nobody twice.
    func askEveryone() async {
        guard SiteClient.shared.isPaired, !SRDemo.isOn, AccessStore.shared.viewingAs == nil, asking == nil else { return }
        struct Reply: Decodable { let asked: Int; let people: Int; let throttled: Bool? }
        guard let reply: Reply = try? await SiteClient.shared.send(
            "api/native/family/steps/ask", method: "POST", body: Data("{}".utf8), asSelf: true
        ), reply.throttled != true, reply.people > 0 else { return }
        asking = reply.people
        defer { asking = nil }
        for wait in [12, 18, 35] {
            try? await Task.sleep(for: .seconds(wait))
            if Task.isCancelled { return }
            await load()
            await FamilyStore.current?.load()
        }
    }

    /// "View as" changed: the board was somebody else's.
    func reset() {
        board = nil
        live = nil
        loaded = false
        message = nil
    }

    static func sentence(for error: Error) -> String {
        if case .status(let code, _)? = error as? SiteError {
            if code == 403 { return "The step board is for the family." }
            if code == 404 { return "The step board isn't on the site yet." }
        }
        return error.localizedDescription
    }
}

/// This iPhone's steps since midnight, from Apple Health.
///
/// A cumulative-sum statistic, so a phone and a Watch counting the same walk
/// are counted once. Never asks for permission: the app asks for Activity in
/// Settings → Apple Health, and a denied read looks like no data, which is
/// nil here and simply no "live" figure.
enum LiveSteps {
    private static let store = HKHealthStore()

    /// The demo's own figure, above the board's, so the screenshot shows the
    /// "live" row — and a reviewer's own steps stay out of a made-up board.
    private static let demo = 9_120

    static func today(now: Date = Date()) async -> Int? {
        if SRDemo.isOn { return demo }
        guard HKHealthStore.isHealthDataAvailable(),
              let type = HKQuantityType.quantityType(forIdentifier: .stepCount) else { return nil }
        let start = Calendar.current.startOfDay(for: now)
        let predicate = HKQuery.predicateForSamples(withStart: start, end: now, options: .strictStartDate)
        return await withCheckedContinuation { continuation in
            let query = HKStatisticsQuery(quantityType: type, quantitySamplePredicate: predicate, options: .cumulativeSum) { _, statistics, _ in
                let value = statistics?.sumQuantity()?.doubleValue(for: .count())
                continuation.resume(returning: value.map { Int($0.rounded()) })
            }
            store.execute(query)
        }
    }

    /// Steps by the hour, 24 to a day: the `days` whole days before today, oldest
    /// first, and then today so far. Empty when Apple Health says nothing.
    static func hours(days: Int, now: Date = Date()) async -> [[Double]] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        if SRDemo.isOn {
            let past = ReadDemo.steps.suffix(days).enumerated().map { ReadDemo.hours($0.element, seed: $0.offset) }
            return past + [ReadDemo.hours(Double(demo), seed: 7, until: now.timeIntervalSince(today) / 3600)]
        }
        guard HKHealthStore.isHealthDataAvailable(),
              let type = HKQuantityType.quantityType(forIdentifier: .stepCount),
              let start = calendar.date(byAdding: .day, value: -days, to: today) else { return [] }
        let predicate = HKQuery.predicateForSamples(withStart: start, end: now, options: .strictStartDate)
        return await withCheckedContinuation { continuation in
            let query = HKStatisticsCollectionQuery(quantityType: type, quantitySamplePredicate: predicate, options: .cumulativeSum,
                                                    anchorDate: today, intervalComponents: DateComponents(hour: 1))
            query.initialResultsHandler = { _, results, _ in
                var each = [[Double]](repeating: [Double](repeating: 0, count: 24), count: days + 1)
                // Placed by the clock and not by counting: a day the clocks
                // change has 23 hours in it, or 25.
                results?.enumerateStatistics(from: start, to: now) { hour, _ in
                    guard let steps = hour.sumQuantity()?.doubleValue(for: .count()),
                          let day = calendar.dateComponents([.day], from: start, to: hour.startDate).day, each.indices.contains(day) else { return }
                    each[day][calendar.component(.hour, from: hour.startDate)] += steps
                }
                continuation.resume(returning: each.contains { $0.contains { $0 > 0 } } ? each : [])
            }
            store.execute(query)
        }
    }

    /// Steps on each of the `days` whole days before today, oldest first: the
    /// little bars at the foot of Home, and the year on the Steps page. Empty
    /// when Apple Health says nothing, which it also does when it was never
    /// allowed to be asked.
    static func before(days: Int, now: Date = Date()) async -> [Double] {
        if SRDemo.isOn { return Array(ReadDemo.steps.suffix(days)) }
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        guard HKHealthStore.isHealthDataAvailable(),
              let type = HKQuantityType.quantityType(forIdentifier: .stepCount),
              let start = calendar.date(byAdding: .day, value: -days, to: today) else { return [] }
        let predicate = HKQuery.predicateForSamples(withStart: start, end: today, options: .strictStartDate)
        return await withCheckedContinuation { continuation in
            let query = HKStatisticsCollectionQuery(quantityType: type, quantitySamplePredicate: predicate, options: .cumulativeSum,
                                                    anchorDate: today, intervalComponents: DateComponents(day: 1))
            query.initialResultsHandler = { _, results, _ in
                var totals: [Double] = []
                // The end is inside the last whole day: today is `today(now:)`'s.
                results?.enumerateStatistics(from: start, to: today.addingTimeInterval(-1)) { day, _ in
                    totals.append(day.sumQuantity()?.doubleValue(for: .count()) ?? 0)
                }
                continuation.resume(returning: totals.contains { $0 > 0 } ? totals : [])
            }
            store.execute(query)
        }
    }
}

/// The family task list, from the site (`/api/native/family/tasks`).
@MainActor
final class FamilyTasksStore: ObservableObject {
    static let shared = FamilyTasksStore()

    @Published private(set) var board: FamilyTasksBoard?
    @Published private(set) var loading = false
    @Published private(set) var loaded = false
    /// The task ids with an action on its way, and "new" while one is being
    /// added. One per task, not one for the list: ticking off two in a row
    /// dropped the second tap (or full swipe) without a word while the first
    /// was still saving.
    @Published private(set) var busy: Set<String> = []
    @Published var message: String?
    /// Asked to read while a read was running: that one goes round again, so
    /// an action that lands during another's reload is still shown.
    private var loadAgain = false

    var summary: FamilyTasksSummary? { board.map { FamilyTasksSummary.make($0) } }

    func load() async {
        guard SiteClient.shared.isPaired else { return }
        guard !loading else { loadAgain = true; return }
        loading = true
        defer { loading = false; loaded = true }
        repeat {
            loadAgain = false
            do {
                let fetched: FamilyTasksBoard = try await SiteClient.shared.send("api/native/family/tasks")
                board = fetched
                message = nil
                FamilyWidgetBridge.save(tasks: fetched)
            } catch is CancellationError {
                return
            } catch {
                if (error as? URLError)?.code == .cancelled { return }
                if let failure = error as? SiteError, failure.status == 401 || failure.status == 403 {
                    board = nil; FamilyWidgetBridge.clear()
                }
                message = board == nil ? Self.sentence(for: error) : nil
            }
        } while loadAgain
    }

    /// Add a task. Nil when it went; otherwise the sentence for the sheet.
    func create(_ body: FamilyTaskCreateBody) async -> String? {
        guard !busy.contains("new") else { return "Saving already…" }
        busy.insert("new")
        defer { busy.remove("new") }
        do {
            try await SiteClient.shared.post("api/native/family/tasks", body: try JSONEncoder().encode(body))
            SRHaptic.ok()
            await load()
            return nil
        } catch {
            return Self.sentence(for: error)
        }
    }

    /// Done, undo, confirm, send back, paid, delete. False when refused; the
    /// reason is in `message`.
    @discardableResult
    func act(_ action: FamilyTaskAction, on task: FamilyTask, note: String? = nil) async -> Bool {
        guard !busy.contains(task.id) else { return false }
        busy.insert(task.id)
        defer { busy.remove(task.id) }
        do {
            let body = FamilyTaskActionBody(action: action.rawValue, note: note, expectedUpdatedAt: task.updatedAt)
            try await SiteClient.shared.call("api/native/family/tasks/\(task.id)", method: "PATCH", body: try JSONEncoder().encode(body))
            if action == .delete { SRHaptic.tap() } else { SRHaptic.ok() }
            message = nil
            await load()
            return true
        } catch {
            SRHaptic.bad()
            message = Self.sentence(for: error)
            await load()
            return false
        }
    }

    func reset() {
        board = nil
        loaded = false
        message = nil
    }

    static func sentence(for error: Error) -> String {
        switch error as? SiteError {
        case .status(let code, let text)?:
            switch code {
            case 403 where AccessStore.shared.viewingAs != nil: return "View as is look-only."
            case 403: return text.isEmpty ? "That's for a parent to do." : text
            case 404: return "That task has gone."
            case 409: return "Someone got there first — the list is up to date now."
            default: return text
            }
        case .invalid(let text, _)?:
            return text
        default:
            return error.localizedDescription
        }
    }
}

/// The app's half of the family widgets: it keeps the shared Keychain shelf
/// (`FamilyShelf`) filled and tells WidgetKit when something changed.
///
/// Never in demo mode (the simulator's Keychain is not a phone's), and never
/// while viewing the app as somebody — the widgets are this phone's person.
@MainActor
enum FamilyWidgetBridge {
    private static var active: Bool {
        if SRDemo.isOn { return false }
        return AccessStore.shared.viewingAs == nil
    }

    static func save(steps board: FamilyStepsBoard) {
        guard active else { return }
        // Compared without the timestamp, so an unchanged board does not
        // cost a reload.
        if FamilyShelf.load(FamilyStepsSnapshot.self, .steps)?.board == board { return }
        if FamilyShelf.save(FamilyStepsSnapshot(board: board, savedAt: Date()), .steps) {
            WidgetCenter.shared.reloadTimelines(ofKind: FamilyWidgetKind.steps)
        }
    }

    static func save(tasks board: FamilyTasksBoard) {
        guard active else { return }
        let summary = FamilyTasksSummary.make(board)
        if FamilyShelf.load(FamilyTasksSnapshot.self, .tasks)?.summary == summary { return }
        if FamilyShelf.save(FamilyTasksSnapshot(summary: summary, savedAt: Date()), .tasks) {
            WidgetCenter.shared.reloadTimelines(ofKind: FamilyWidgetKind.tasks)
        }
    }

    /// Hand the widgets the site credential while this person may see the
    /// boards; take it and the snapshots away the moment they may not.
    ///
    /// `drive`: they have Drive, so the share extension may offer it. The
    /// credential is shelved for that alone too (a Drive-only member), and
    /// `allowed` should already include it. `family`: they have the boards.
    static func sync(allowed: Bool, drive: Bool = false, research: Bool = false, family: Bool = true) {
        guard active else { return }
        if allowed, let token = SiteClient.shared.token {
            let credential = FamilyWidgetCredential(origin: SiteClient.shared.origin.absoluteString, token: token)
            FamilyShelf.save(drive, .driveAllowed)
            FamilyShelf.save(research, .researchAllowed)
            FamilyShelf.save(family, .familyAllowed)
            if FamilyShelf.save(credential, .credential) {
                for kind in FamilyWidgetKind.all { WidgetCenter.shared.reloadTimelines(ofKind: kind) }
            }
        } else {
            clear()
        }
    }

    /// Signed out, or no longer family: nothing left behind for a widget.
    static func clear() {
        if SRDemo.isOn { return }
        // Anything a widget draws, or the credential. Not the palette (kept)
        // nor the share queue alone (it only goes with the rest, as before).
        let held: [FamilyShelf.Account] = [.credential, .steps, .tasks, .messages, .familyNow, .trips, .games, .health, .driveAllowed, .researchAllowed,
                                             .familyAllowed]
        guard held.contains(where: { FamilyShelf.read($0) != nil }) else { return }
        FamilyShelf.clearAll()
        for kind in FamilyWidgetKind.all { WidgetCenter.shared.reloadTimelines(ofKind: kind) }
    }
}

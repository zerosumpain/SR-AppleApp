import Foundation

/// What is told to the coach from this phone, and the page as it then stands.
///
/// The site works the day out again on every answer and sends it back whole, so
/// a sore knee changes the word at the top, the week and the reasons together.
/// Answers go one at a time and in order: a slow one cannot land on top of a
/// later one.
@MainActor
final class CoachDesk: ObservableObject {
    enum Status: Equatable {
        case quiet, saving, saved
        case failed(String)
    }

    /// This morning, as it has been answered here.
    @Published private(set) var morning = CoachLog.morning
    @Published private(set) var status = Status.quiet

    let store: ReadStore<CoachRead>
    private let client = SiteClient.shared
    private var line: Task<Void, Never>?
    private var waiting: Task<Void, Never>?
    /// The last thing that was not saved, to be tried again.
    private var unsaved: (@MainActor () -> Void)?
    private var turn = 0
    private var day: String?

    /// Where what's said goes, when that isn't the site.
    typealias Keeper = @MainActor (_ path: String, _ body: Data) async throws -> CoachRead
    private let keeper: Keeper?

    init(store: ReadStore<CoachRead>, keeper: Keeper? = nil) {
        self.store = store
        self.keeper = keeper
        settle()
    }

    /// Takes up what the site has of today, unless something said here is still
    /// on its way.
    func settle() {
        guard let read = store.value, status != .saving else { return }
        let said = read.today.first { $0.kind == "morning" }
        if case .failed = status, day == read.brief.day { return }
        day = read.brief.day
        morning = said ?? .morning
    }

    func answer(_ change: (inout CoachLog) -> Void) {
        morning = CoachWords.answered(morning, change)
        // Raised by a press and by nothing else: sent again with the next
        // answer it would undo a doctor's clearing.
        morning.flag = false
        status = .saving
        // What is on its way back does not know of this one.
        turn += 1
        waiting?.cancel()
        waiting = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled, let self else { return }
            self.send(CoachPath.log, self.morning)
        }
    }

    /// Chest pain, a faint, a racing heart: told at once.
    func raise() {
        waiting?.cancel()
        var log = morning
        log.flag = true
        send(CoachPath.log, log)
    }

    func rate(_ activity: String, effort: Int) {
        var log = CoachLog(kind: "after")
        log.activityId = activity
        log.effort = effort
        send(CoachPath.log, log)
    }

    func lifted(_ minutes: Int, _ lifts: [CoachLifted] = []) {
        var log = CoachLog(kind: "strength")
        log.minutes = minutes
        log.lifts = lifts.isEmpty ? nil : lifts
        send(CoachPath.log, log)
    }

    func set(_ change: (inout CoachProfile) -> Void) {
        var profile = store.value?.profile ?? CoachProfile()
        change(&profile)
        if let read = store.value { store.take(read.with(profile)) }
        send(CoachPath.profile, profile)
    }

    /// A doctor says so, or it was a slip of the thumb.
    func clear() {
        guard let today = store.value?.brief.day else { return }
        set { $0.cleared = today }
    }

    func again() { unsaved?() }

    private func send<Body: Encodable>(_ path: String, _ body: Body) {
        turn += 1
        let mine = turn, before = line
        status = .saving
        line = Task { [weak self] in
            await before?.value
            guard let self else { return }
            do {
                let data = try JSONEncoder().encode(body)
                let answer: CoachRead
                if let keeper = self.keeper { answer = try await keeper(path, data) } else { answer = try await self.client.send(path, method: "POST", body: data) }
                guard mine == self.turn else { return }
                self.unsaved = nil
                self.store.take(answer.keeping(self.store.value?.evidence))
                self.status = .saved
            } catch {
                guard mine == self.turn else { return }
                self.unsaved = { [weak self] in self?.send(path, body) }
                self.status = .failed(error.localizedDescription)
            }
        }
    }
}

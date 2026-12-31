import SwiftUI

/// Setting a goal: the poster it would be, changing as each part of it is
/// chosen, with the site's own verdict on it. One there is no time for says so
/// and offers the two ways of putting it right, and cannot be saved.
struct GoalStudio: View {
    let aims: [GoalAim]
    let today: String
    let saved: () -> Void
    @StateObject private var work: GoalWork
    @Environment(\.dismiss) private var dismiss

    init(draft: GoalDraft, aims: [GoalAim], today: String, saved: @escaping () -> Void) {
        self.aims = aims
        self.today = today
        self.saved = saved
        _work = StateObject(wrappedValue: GoalWork(draft: draft))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    GoalPoster(work: work, aim: aim)
                    GoalChoosing(work: work, aims: aims, today: today)
                }
            }
            .background(BillInk(.cream).ground.ignoresSafeArea())
            .navigationTitle(work.goal == nil ? "Set a goal" : "Change it")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(SR.paper, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .disabled(!work.ready)
                        .accessibilityIdentifier("goal-save")
                }
            }
        }
        .interactiveDismissDisabled(work.saving)
        .task { work.ask(after: .zero) }
    }

    private var aim: GoalAim? { aims.first { $0.metric == work.spec.metric && $0.metres == work.spec.metres } }

    private func save() {
        Task {
            guard await work.save() else { return }
            SRHaptic.ok()
            saved()
            dismiss()
        }
    }
}

@MainActor
final class GoalWork: ObservableObject {
    @Published private(set) var spec: GoalSpec
    /// What the site makes of it. Kept while the next is asked for.
    @Published private(set) var tried: GoalTried?
    @Published private(set) var asking = false
    @Published private(set) var saving = false
    @Published private(set) var trouble: String?

    let goal: String?
    private var question: Task<Void, Never>?

    init(draft: GoalDraft) {
        spec = draft.spec
        goal = draft.goal
    }

    /// It has been looked at as it stands, and there is time for it.
    var ready: Bool {
        guard !asking, !saving, case .yes = tried else { return false }
        return true
    }

    func change(_ part: (inout GoalSpec) -> Void) {
        let before = spec
        part(&spec)
        guard spec != before else { return }
        var painted = before
        painted.ground = spec.ground
        // Another colour is not another goal.
        if painted != spec { ask(after: .milliseconds(350)) }
    }

    func ask(after pause: Duration) {
        question?.cancel()
        asking = true
        question = Task { [weak self] in
            try? await Task.sleep(for: pause)
            guard !Task.isCancelled, let self else { return }
            do {
                let answer: GoalTried = try await SiteClient.shared.send(CoachPath.tryGoal, method: "POST", body: JSONEncoder().encode(self.spec))
                guard !Task.isCancelled else { return }
                self.tried = answer
                self.trouble = nil
            } catch {
                guard !Task.isCancelled else { return }
                self.tried = nil
                self.trouble = error.localizedDescription
            }
            self.asking = false
        }
    }

    func save() async -> Bool {
        saving = true
        defer { saving = false }
        do {
            let body = try JSONEncoder().encode(spec)
            if let goal {
                try await SiteClient.shared.call(CoachPath.goal(goal), method: "PATCH", body: body)
            } else {
                try await SiteClient.shared.post(CoachPath.goals, body: body)
            }
            return true
        } catch {
            trouble = error.localizedDescription
            return false
        }
    }
}

// MARK: - The poster

private struct GoalPoster: View {
    @ObservedObject var work: GoalWork
    let aim: GoalAim?

    var body: some View {
        let spec = work.spec
        Bill(ground: spec.ground, label: aim?.name ?? "Goal", aside: aim?.nowWords.map { "\($0) now" } ?? "No reading yet") {
            BillWord(text: GoalWords.say(spec.metric, spec.target))
                .accessibilityIdentifier("goal-target")
            if let aim { target(aim) }
            verdict
                .opacity(work.asking ? 0.5 : 1)
                .animation(.easeOut(duration: 0.15), value: work.asking)
        }
    }

    private func target(_ aim: GoalAim) -> some View {
        let reach = GoalWords.reach(aim), low = min(reach.lowerBound, work.spec.target), high = max(reach.upperBound, work.spec.target)
        return HStack(spacing: 12) {
            step(aim, -1, "minus")
            Slider(value: Binding(get: { work.spec.target }, set: { to in work.change { $0.target = GoalWords.snapped(to, aim) } }), in: low...high)
                .accessibilityLabel("Target")
                .accessibilityValue(GoalWords.say(aim.metric, work.spec.target))
            step(aim, 1, "plus")
        }
    }

    private func step(_ aim: GoalAim, _ way: Double, _ symbol: String) -> some View {
        Button {
            SRHaptic.select()
            work.change { $0.target = GoalWords.snapped($0.target + way * aim.step, aim) }
        } label: {
            BillCell(text: way < 0 ? "\u{2212}" : "+", on: false)
        }
        .buttonStyle(.plain)
        .buttonRepeatBehavior(.enabled)
        .accessibilityLabel(way < 0 ? "Less" : "More")
        .accessibilityIdentifier("goal-\(symbol)")
    }

    @ViewBuilder
    private var verdict: some View {
        if let trouble = work.trouble {
            BillSays(text: trouble)
            Button { work.ask(after: .zero) } label: { BillKey(title: "Try again") }.buttonStyle(SRPressStyle())
        } else {
            switch work.tried {
            case .yes(let card): GoalVerdict(goal: card)
            case .no(let refusal): GoalTooSoon(refusal: refusal, work: work)
            case nil: BillSays(text: "Working it out")
            }
        }
    }
}

/// Turned down, with what would do instead.
private struct GoalTooSoon: View {
    let refusal: GoalTried.Refusal
    @ObservedObject var work: GoalWork

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            BillRule()
            BillSays(text: refusal.error)
                .accessibilityIdentifier("goal-refused")
            if let due = refusal.due, let words = refusal.dueWords {
                Button { work.change { $0.due = due } } label: { BillKey(title: "Do it by \(words)", wide: true) }
                    .accessibilityIdentifier("goal-later")
            }
            if let target = refusal.target, let words = refusal.targetWords {
                Button { work.change { $0.target = target } } label: { BillKey(title: "Aim for \(words) instead", filled: false, wide: true) }
                    .accessibilityIdentifier("goal-nearer")
            }
        }
        .buttonStyle(SRPressStyle())
    }
}

// MARK: - What there is to choose

private struct GoalChoosing: View {
    @ObservedObject var work: GoalWork
    let aims: [GoalAim]
    let today: String

    private static let days = ReadWords.weekdays.enumerated().map { CoachWords.Choice(id: "\($0.offset)", label: String($0.element.prefix(3))) }

    var body: some View {
        let spec = work.spec
        Bill(ground: "cream") {
            part("By when")
            DatePicker("By when", selection: due, in: soonest...furthest, displayedComponents: .date)
                .labelsHidden()
                .datePickerStyle(.compact)
                .accessibilityIdentifier("goal-due")
            if work.goal == nil {
                part("What for")
                BillChips(label: "What for", choices: aims.map { .init(id: $0.id, label: $0.name) }, picked: Set([picked?.id].compactMap { $0 }), identifier: "goal-aim", pick: choose)
            }
            if GoalWords.trained(spec.metric) {
                part("Days a week to train")
                BillChips(label: "Days a week", choices: (2...6).map { .init(id: "\($0)", label: "\($0)") }, picked: ["\(spec.days)"], identifier: "goal-days") { n in
                    work.change { $0.days = Int(n) ?? $0.days }
                }
                part("The long one")
                BillChips(label: "The long one", choices: Self.days, picked: ["\(spec.long)"], identifier: "goal-long") { n in
                    work.change { $0.long = Int(n) ?? $0.long }
                }
                part("The most time you have in a week")
                Stepper(value: Binding(get: { spec.most }, set: { to in work.change { $0.most = to } }), in: 60...1200, step: 30) {
                    Text(ReadWords.figure(Double(spec.most), .minutes)).font(SR.Text.figure(24))
                }
                .accessibilityIdentifier("goal-most")
            }
            part("Its colour")
            BillChips(label: "Colour", choices: CoachWords.grounds, picked: [spec.ground], identifier: "goal-ground") { ground in
                work.change { $0.ground = ground }
            }
        }
    }

    private func part(_ title: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            BillRule()
            Text(title).font(SR.Text.display(20)).accessibilityAddTraits(.isHeader)
        }
    }

    private var picked: GoalAim? { aims.first { $0.metric == work.spec.metric && $0.metres == work.spec.metres } }

    /// Another thing to aim for keeps the day and the week already chosen.
    private func choose(_ id: String) {
        guard let aim = aims.first(where: { $0.id == id }), aim != picked else { return }
        let new = GoalWords.start(aim, today: today)
        work.change {
            $0.metric = new.metric
            $0.metres = new.metres
            $0.sport = new.sport
            $0.target = new.target
            $0.ground = new.ground
        }
    }

    // MARK: The day, which the site has as words and a picker as an instant

    private var due: Binding<Date> {
        Binding(get: { Self.date(work.spec.due) ?? soonest }, set: { to in work.change { $0.due = GoalWords.iso(ReadWords.day(to)) } })
    }

    private var soonest: Date { offset(7) }
    private var furthest: Date { offset(365) }

    private func offset(_ days: Int) -> Date {
        let from = ReadWords.Day(today) ?? ReadWords.day(Date())
        return Self.date(GoalWords.iso(ReadWords.Day(number: from.number + days))) ?? Date()
    }

    /// Noon, so that no change of the clocks can make it another day.
    private static func date(_ iso: String) -> Date? {
        guard let day = ReadWords.Day(iso) else { return nil }
        return Calendar.current.date(from: DateComponents(year: day.year, month: day.month, day: day.day, hour: 12))
    }
}

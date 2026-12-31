import SwiftUI

/// What is being aimed at, each on a poster of its own; what is within reach in
/// a few weeks; and what could be raced today.
///
/// `GET api/native/health/goals`. A goal there is no time for is turned down by
/// the site, which says when there would be (`GoalStudio`).
struct GoalsScreen: View {
    /// A goal changes the week, which is the coach's.
    let coach: ReadStore<CoachRead>
    @StateObject private var store = ReadStore<GoalsRead>(CoachPath.goals)
    @State private var draft: GoalDraft?
    @State private var trouble: String?

    var body: some View {
        BillPage(title: "Goals", identifier: "health-goals-page", top: store.value?.goals.first?.ground ?? "cream", foot: "ink",
                 refresh: { await store.load(fresh: true) }) {
            if let read = store.value {
                GoalBills(read: read, asOf: store.asOf, edit: { draft = $0 }, end: end)
            } else {
                BillWaiting(state: store.state, what: "Your goals page", retry: again)
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if let read = store.value, let aim = read.aims.first {
                    Button { draft = GoalDraft(spec: GoalWords.start(aim, today: read.today)) } label: { Image(systemName: "plus") }
                        .accessibilityLabel("Set a goal")
                        .accessibilityIdentifier("goals-add")
                }
            }
        }
        .sheet(item: $draft) { draft in
            GoalStudio(draft: draft, aims: store.value?.aims ?? [], today: store.value?.today ?? "") { changed() }
        }
        .alert("That wasn\u{2019}t saved", isPresented: Binding(get: { trouble != nil }, set: { if !$0 { trouble = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(trouble ?? "")
        }
        .task { await store.load() }
    }

    private func again() {
        Task { await store.load() }
    }

    private func changed() {
        Task {
            await store.load(fresh: true)
            await coach.load(fresh: true)
        }
    }

    /// "done", "dropped", or "active" for one picked up again.
    private func end(_ id: String, _ status: String) {
        Task {
            do {
                try await SiteClient.shared.call(CoachPath.goal(id), method: "PATCH", body: JSONEncoder().encode(["status": status]))
                SRHaptic.ok()
                changed()
            } catch {
                trouble = error.localizedDescription
            }
        }
    }
}

/// One being set, or changed where it has an id.
struct GoalDraft: Identifiable {
    let id = UUID()
    var goal: String? = nil
    var spec: GoalSpec
}

private struct GoalBills: View {
    let read: GoalsRead
    let asOf: String?
    let edit: (GoalDraft) -> Void
    let end: (String, String) -> Void

    var body: some View {
        if read.goals.isEmpty { GoalNone(read: read, edit: edit) }
        ForEach(read.goals, id: \.self) { goal in
            GoalBill(goal: goal, asOf: asOf, edit: edit, end: end)
        }
        if read.offers.contains(where: { !$0.all.isEmpty }) { GoalReach(offers: read.offers, edit: edit) }
        if !read.races.isEmpty { GoalRaces(races: read.races) }
        if !read.done.isEmpty { GoalsDone(done: read.done, end: end) }
    }
}

private struct GoalNone: View {
    let read: GoalsRead
    let edit: (GoalDraft) -> Void

    var body: some View {
        Bill(ground: "cream", label: "Goals") {
            BillWord(text: "None yet", size: 92)
            BillSays(text: "Set one and the coach writes each week for it, and changes the week as you go.")
            if let aim = read.aims.first {
                Button { edit(GoalDraft(spec: GoalWords.start(aim, today: read.today))) } label: { BillKey(title: "Set a goal", icon: "plus") }
                    .buttonStyle(SRPressStyle())
                    .accessibilityIdentifier("goals-first")
            }
        }
    }
}

private struct GoalBill: View {
    let goal: GoalCard
    let asOf: String?
    let edit: (GoalDraft) -> Void
    let end: (String, String) -> Void
    @State private var dropping = false
    @EnvironmentObject private var router: Router

    var body: some View {
        Bill(ground: goal.ground, label: goal.name, aside: asOf.map { "As it was on \($0)" } ?? "By \(goal.dueWords)") {
            VStack(alignment: .leading, spacing: 6) {
                BillWord(text: goal.said)
                BillSays(text: goal.line)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("goal-figure")
            GoalVerdict(goal: goal)
            if let last = goal.last { latest(last) }
            BillRule(thin: true)
            SRFlowLayout(spacing: 8) {
                Button { edit(GoalDraft(goal: goal.id, spec: goal.spec)) } label: { BillKey(title: "Change it") }
                    .accessibilityIdentifier("goal-change")
                if let id = goal.id {
                    Button { end(id, "done") } label: { BillKey(title: "Done", filled: false) }
                        .accessibilityIdentifier("goal-done")
                    Button { dropping = true } label: { BillKey(title: "Drop it", filled: false) }
                        .accessibilityIdentifier("goal-drop")
                }
            }
            .buttonStyle(SRPressStyle())
        }
        .confirmationDialog("Drop \(goal.name)?", isPresented: $dropping, titleVisibility: .visible) {
            Button("Drop it", role: .destructive) { if let id = goal.id { end(id, "dropped") } }
        }
    }

    private func latest(_ last: GoalCard.Last) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            BillRule(thin: true)
            Button {
                SRHaptic.tap()
                router.push(ActivityRef(id: last.activityId, name: last.name), on: .health)
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(last.name), \(last.day)").font(SR.Text.title(15)).underline()
                    Text(last.word).font(SR.Text.display(22))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            BillNote(text: last.line)
        }
    }
}

/// How it is going, drawn and in figures. The same on a goal and on one being
/// tried.
struct GoalVerdict: View {
    let goal: GoalCard

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(goal.word).font(SR.Text.hero(34))
            if let chart = goal.road.flatMap({ GoalRoadChart($0) }) {
                GoalRoadView(chart: chart, target: goal.target)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(goal.said) now, aiming for \(goal.target) by \(goal.dueWords)")
            }
            if let come = goal.come { BillBar(share: come) }
            ForEach(goal.facts, id: \.self) { fact in
                VStack(alignment: .leading, spacing: 1) {
                    Text(fact.value).font(SR.Text.figure(26))
                    BillNote(text: fact.note)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// Where it has been, where carrying on goes, and the target across it.
private struct GoalRoadView: View {
    let chart: GoalRoadChart
    let target: String
    @Environment(\.bill) private var ink

    var body: some View {
        Canvas { context, size in
            func at(_ spot: GoalRoadChart.Spot) -> CGPoint { CGPoint(x: spot.x * size.width, y: spot.y * size.height) }
            func line(_ spots: [GoalRoadChart.Spot]) -> Path {
                var path = Path()
                path.addLines(spots.map(at))
                return path
            }
            var band = line(chart.band)
            band.closeSubpath()
            context.fill(band, with: .color(ink.words.opacity(0.18)))
            let y = chart.target * size.height
            var across = Path()
            across.move(to: CGPoint(x: 0, y: y))
            across.addLine(to: CGPoint(x: size.width, y: y))
            context.stroke(across, with: .color(ink.words), style: StrokeStyle(lineWidth: 2, dash: [2, 5]))
            context.stroke(line(chart.so), with: .color(ink.words), style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
            context.stroke(line(chart.ahead), with: .color(ink.words), style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [8, 7]))
            if let now = chart.so.last.map(at) {
                context.fill(Path(ellipseIn: CGRect(x: now.x - 7, y: now.y - 7, width: 14, height: 14)), with: .color(ink.words))
                context.fill(Path(ellipseIn: CGRect(x: now.x - 3, y: now.y - 3, width: 6, height: 6)), with: .color(ink.ground))
            }
            let words = Text(target).font(SR.Text.label(14)).foregroundColor(ink.words)
            context.draw(words, at: CGPoint(x: 0, y: y < 26 ? y + 4 : y - 4), anchor: y < 26 ? .topLeading : .bottomLeading)
        }
        .frame(height: 170)
    }
}

/// What could be done in four weeks, eight or twelve. A tap takes it to the
/// studio already filled in.
private struct GoalReach: View {
    let offers: [GoalOffers]
    let edit: (GoalDraft) -> Void
    @State private var weeks = 8

    var body: some View {
        let all = offers.first { $0.weeks == weeks }?.all ?? []
        Bill(ground: "petrol", label: "Within reach") {
            BillWord(text: "\(weeks) weeks", size: 88)
            BillChips(label: "How long", choices: offers.map { .init(id: "\($0.weeks)", label: "\($0.weeks) weeks") }, picked: ["\(weeks)"], identifier: "goals-weeks") {
                weeks = Int($0) ?? weeks
            }
            if all.isEmpty { BillSays(text: "Nothing much moves in \(weeks) weeks. Try longer.") }
            VStack(alignment: .leading, spacing: 0) {
                ForEach(all, id: \.self) { offer in
                    Button {
                        SRHaptic.tap()
                        edit(GoalDraft(spec: offer.spec))
                    } label: { GoalOfferRow(offer: offer) }
                    .buttonStyle(.plain)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("goals-reach")
    }
}

private struct GoalOfferRow: View {
    let offer: GoalOffer

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            BillRule(thin: true).padding(.bottom, 10)
            HStack(alignment: .firstTextBaseline) {
                Text(offer.name).font(SR.Text.title(17))
                Spacer(minLength: 8)
                Text(offer.figure).font(SR.Text.figure(26))
                Image(systemName: "plus").font(SR.Text.title(15)).accessibilityHidden(true)
            }
            BillNote(text: offer.line)
        }
        .padding(.bottom, 12)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityHint("Sets it as a goal")
    }
}

private struct GoalRaces: View {
    let races: [GoalRace]

    var body: some View {
        Bill(ground: "olive", label: "What you could race today") {
            ForEach(races, id: \.self) { race in
                VStack(alignment: .leading, spacing: 2) {
                    BillRule()
                    Text(race.name).font(SR.Text.title(16))
                    Text(race.figure).font(SR.Text.figure(44)).opacity(race.ready ? 1 : 0.6)
                    BillNote(text: race.line)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("goals-races")
    }
}

private struct GoalsDone: View {
    let done: [GoalsRead.Done]
    let end: (String, String) -> Void

    var body: some View {
        Bill(ground: "ink", label: "Done") {
            ForEach(done, id: \.self) { goal in
                HStack {
                    Text(goal.name).font(SR.Text.display(20))
                    Spacer(minLength: 8)
                    Button { end(goal.id, "active") } label: { BillKey(title: "Pick it up", filled: false) }
                        .buttonStyle(SRPressStyle())
                }
            }
        }
    }
}

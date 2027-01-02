import SwiftUI

/// The coach: what to do today, set as big as it goes; how you are, which
/// changes it as you answer; what became of the last few days against the plan;
/// and what was changed because of it. Under all of it, the published studies
/// it goes by.
///
/// `GET api/native/health/coach`. The rules and the words are SR-Health's.
struct CoachScreen: View {
    @ObservedObject var store: ReadStore<CoachRead>
    @StateObject private var desk: CoachDesk

    init(store: ReadStore<CoachRead>) {
        self.store = store
        _desk = StateObject(wrappedValue: CoachDesk(store: store))
    }

    var body: some View {
        ScrollViewReader { page in
            BillPage(title: "Coach", identifier: "health-coach-page", top: store.value?.brief.call.ground ?? "sky", foot: "pale",
                     refresh: { await store.load(fresh: true) }) {
                if let read = store.value {
                    CoachBills(read: read, asOf: store.asOf, desk: desk) {
                        withAnimation { page.scrollTo("coach-today", anchor: .top) }
                    }
                } else {
                    BillWaiting(state: store.state, what: "The coach", retry: again)
                }
            }
        }
        .environment(\.coachCards, store.value?.evidence ?? [:])
        .task { await store.load() }
        .onChange(of: store.value?.generatedAt) { desk.settle() }
    }

    private func again() {
        Task { await store.load() }
    }
}

private struct CoachForFamilyKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    /// Somebody else's coach, on their own phone: the pages the site keeps about
    /// the owner's goals and outings aren't there to be opened.
    var coachForFamily: Bool {
        get { self[CoachForFamilyKey.self] }
        set { self[CoachForFamilyKey.self] = newValue }
    }
}

struct CoachBills: View {
    let read: CoachRead
    let asOf: String?
    @ObservedObject var desk: CoachDesk
    let toTop: () -> Void
    @Environment(\.coachForFamily) private var family

    var body: some View {
        let brief = read.brief
        CoachToday(read: read, asOf: asOf, desk: desk).id("coach-today")
        CoachCheckIn(read: read, desk: desk, toTop: toTop)
        if let said = brief.verdict.headline { CoachVerdictBill(said: said, verdict: brief.verdict) }
        if !brief.verdict.changes.isEmpty { CoachChangesBill(changes: brief.verdict.changes) }
        CoachWeekBill(week: brief.week)
        CoachWhyBill(brief: brief, desk: desk)
        let lifted = read.today.first { $0.kind == "strength" }
        if brief.weights?.on == true {
            // The routine takes the short session's place.
        } else if let strength = brief.strength {
            CoachStrengthBill(strength: strength, desk: desk)
        } else if lifted != nil {
            Bill(ground: "olive", label: "Strength") {
                BillWord(text: "Done", size: 84)
                BillSays(text: "That\u{2019}s one of the week\u{2019}s two. Leave a day before the next.")
            }
        }
        if let weights = brief.weights { CoachWeightsBill(weights: weights, done: lifted, desk: desk) }
        if let history = brief.history { CoachHistoryBill(history: history) }
        if let review = brief.review { CoachReviewBill(review: review) }
        if !family { CoachTalkBill(brief: brief) }
        CoachYouBill(profile: read.profile, advice: brief.advice, desk: desk)
    }
}

// MARK: - Today

private struct CoachToday: View {
    let read: CoachRead
    let asOf: String?
    @ObservedObject var desk: CoachDesk
    @State private var picked: String?
    @Environment(\.openURL) private var openURL
    @Environment(\.coachForFamily) private var family

    var body: some View {
        let brief = read.brief, call = brief.call, option = brief.options.first { $0.id == picked }
        Bill(ground: call.ground, label: asOf.map { "As it was on \($0)" } ?? "Today", aside: brief.goal.map { "Training for \($0)" } ?? (family ? nil : "No goal set")) {
            BillWord(text: call.word)
                .accessibilityIdentifier("coach-word")
            BillSays(text: option?.line ?? call.line, size: 22)
                .accessibilityIdentifier("coach-line")
            BillStudy(option?.evidence).id(option?.id)
            BillFacts(facts: option?.figures ?? call.figures)
            if call.kind == "stop" { stop }
            if !brief.options.isEmpty {
                BillRule(thin: true)
                Text("Change today").font(SR.Text.title(16))
                BillChips(label: "Change today", choices: brief.options.map { .init(id: $0.id, label: $0.label) }, picked: Set([picked].compactMap { $0 }),
                          identifier: "coach-option") { picked = picked == $0 ? nil : $0 }
            }
            if !brief.watch.isEmpty {
                BillRule(thin: true)
                Text("While you\u{2019}re out").font(SR.Text.title(16))
                ForEach(brief.watch, id: \.self) { BillNote(text: $0) }
            }
        }
        .animation(.easeOut(duration: 0.2), value: picked)
        .onChange(of: call) { picked = nil }
    }

    private var stop: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button { ring("999") } label: { BillKey(title: "Ring 999", icon: "phone.fill", wide: true) }
                .accessibilityIdentifier("coach-ring-999")
            Button { ring("111") } label: { BillKey(title: "Ring 111", icon: "phone", filled: false, wide: true) }
                .accessibilityIdentifier("coach-ring-111")
            BillRule(thin: true)
            Button { desk.clear() } label: { BillKey(title: "A doctor says I can train", filled: false, wide: true) }
                .accessibilityIdentifier("coach-cleared")
            Button { desk.clear() } label: { BillKey(title: "I pressed it by mistake", filled: false, wide: true) }
                .accessibilityIdentifier("coach-mistake")
        }
        .buttonStyle(SRPressStyle())
    }

    /// The phone asks before it rings.
    private func ring(_ number: String) {
        guard let url = URL(string: "tel:\(number)") else { return }
        openURL(url)
    }
}

private struct CoachCheckIn: View {
    let read: CoachRead
    @ObservedObject var desk: CoachDesk
    let toTop: () -> Void
    @Environment(\.bill) private var ink

    var body: some View {
        let now = desk.morning
        Bill(ground: "cream", label: "How are you today?", aside: "The word at the top changes as you answer.") {
            BillScale(label: "Energy", range: 1...5, low: "Worn out", high: "Full of it", value: now.energy, identifier: "coach-energy") { n in desk.answer { $0.energy = n } }
            BillScale(label: "Legs", range: 1...5, low: "Heavy", high: "Fresh", value: now.legs, identifier: "coach-legs") { n in desk.answer { $0.legs = n } }
            BillScale(label: "Pain", range: 0...10, low: "None", high: "The worst", value: now.pain, identifier: "coach-pain") { n in desk.answer { $0.pain = n } }
            if (now.pain ?? 0) > 0 { hurts(now) }
            Text("Ill?").font(SR.Text.title(16))
            BillChips(label: "Ill", choices: CoachWords.ills, picked: Set([now.ill].compactMap { $0 }), identifier: "coach-ill") { ill in desk.answer { $0.ill = ill } }
            if read.brief.call.kind != "stop" {
                Button {
                    SRHaptic.bad()
                    desk.raise()
                    toTop()
                } label: {
                    BillKey(title: "I\u{2019}ve had chest pain, a faint, a racing heart or trouble breathing", icon: "exclamationmark.triangle.fill", filled: false, wide: true)
                }
                .buttonStyle(SRPressStyle())
                .accessibilityIdentifier("coach-flag")
            }
            CoachStatus(blind: read.blind, desk: desk)
        }
    }

    private func hurts(_ now: CoachLog) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Where?").font(SR.Text.title(16))
            BillChips(label: "Where it hurts", choices: CoachWords.places, picked: Set([now.place].compactMap { $0 }), identifier: "coach-place") { place in
                desk.answer { $0.place = place }
            }
            Toggle(isOn: Binding(get: { now.limp ?? false }, set: { on in desk.answer { $0.limp = on } })) {
                Text("I limp, it\u{2019}s swollen, or it hurts sitting still").font(SR.Text.bodyMedium(16))
            }
            .accessibilityIdentifier("coach-limp")
        }
    }
}

/// Whether it has been saved, and a way to try again when it was not.
private struct CoachStatus: View {
    let blind: Bool
    @ObservedObject var desk: CoachDesk

    var body: some View {
        switch desk.status {
        case .quiet:
            if blind { BillNote(text: "Your check-ins can\u{2019}t be read just now, so this is from your readings alone.") }
        case .saving: BillNote(text: "Saving\u{2026}")
        case .saved: BillNote(text: "Saved")
        case .failed(let why):
            BillSays(text: "That wasn\u{2019}t saved. \(why)", size: 16)
            Button { desk.again() } label: { BillKey(title: "Try again") }
                .buttonStyle(SRPressStyle())
                .accessibilityIdentifier("coach-again")
        }
    }
}

// MARK: - What was done

private struct CoachVerdictBill: View {
    let said: CoachHeadline
    let verdict: CoachVerdict

    var body: some View {
        Bill(ground: CoachWords.ground(said.tone), label: "What you did", aside: said.about) {
            BillWord(text: said.word, size: 92)
                .accessibilityIdentifier("coach-verdict")
            BillSays(text: said.line)
            BillStudy(said.evidence)
            if let track = verdict.track { CoachTrackPart(track: track, told: track.line == said.line) }
            ForEach(verdict.outings) { CoachOutingRow(outing: $0, told: $0.line == said.line) }
        }
    }
}

private struct CoachTrackPart: View {
    let track: CoachTrack
    /// Its line is the bill's own, over it.
    let told: Bool
    @EnvironmentObject private var router: Router
    @Environment(\.coachForFamily) private var family

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            BillRule()
            Button {
                SRHaptic.tap()
                router.push(HealthRoute.goals, on: .health)
            } label: {
                HStack {
                    Text(track.goal).font(SR.Text.display(22))
                    Spacer(minLength: 8)
                    if !family { Image(systemName: "arrow.right").accessibilityHidden(true) }
                }
                .frame(minHeight: SR.tapTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .allowsHitTesting(!family)
            .accessibilityRemoveTraits(family ? .isButton : [])
            .accessibilityIdentifier("coach-goal")
            BillFacts(facts: facts)
            if let share = track.share { BillBar(share: share) }
            if !told {
                BillNote(text: track.line)
                BillStudy(track.evidence)
            }
        }
    }

    private var facts: [CoachFact] {
        [CoachFact(label: "Now", value: track.now),
         track.heading.map { CoachFact(label: "Heading for", value: $0) },
         track.share.map { CoachFact(label: "Training done", value: CoachWords.share($0)) }].compactMap { $0 }
    }
}

private struct CoachOutingRow: View {
    let outing: CoachOuting
    let told: Bool
    @EnvironmentObject private var router: Router
    @Environment(\.bill) private var ink
    @Environment(\.coachForFamily) private var family

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            BillRule(thin: true)
            Button {
                guard !family else { return }
                SRHaptic.tap()
                router.push(ActivityRef(id: outing.activityId, name: outing.name), on: .health)
            } label: {
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(outing.day): \(outing.name)").font(SR.Text.title(17))
                        Text(outing.did).font(SR.Text.secondary(14))
                        Text("Asked for: \(outing.asked ?? "whatever you like")").font(SR.Text.secondary(14)).foregroundStyle(ink.quiet)
                    }
                    Spacer(minLength: 0)
                    mark
                }
                .multilineTextAlignment(.leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(outing.day), \(outing.name), \(outing.did). \(outing.word)")
            .accessibilityAddTraits(family ? [] : .isButton)
            .accessibilityIdentifier("coach-outing-\(outing.activityId)")
            if !told {
                BillNote(text: outing.line)
                BillStudy(outing.evidence)
            }
        }
    }

    private var mark: some View {
        Text(outing.word)
            .font(SR.Text.title(16))
            .underline(outing.tone == .firm)
            .foregroundStyle(outing.tone == .stern ? ink.ground : ink.words)
            .padding(.horizontal, outing.tone == .stern ? 8 : 0)
            .padding(.vertical, outing.tone == .stern ? 4 : 0)
            .background(outing.tone == .stern ? ink.words : .clear)
            .fixedSize()
    }
}

private struct CoachChangesBill: View {
    let changes: [CoachChange]

    var body: some View {
        Bill(ground: "ink", label: "What I\u{2019}ve changed because of it") {
            ForEach(changes, id: \.self) { change in
                VStack(alignment: .leading, spacing: 6) {
                    BillRule()
                    Text(change.day).font(SR.Text.title(15))
                    Text(change.was).strikethrough().font(SR.Text.display(20)).opacity(0.7)
                    Text(change.now).font(SR.Text.display(28))
                    BillNote(text: change.why)
                    BillStudy(change.evidence)
                }
                .accessibilityElement(children: .contain)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("coach-changes")
    }
}

// MARK: - The week and why

private struct CoachWeekBill: View {
    let week: [CoachWeekDay]
    @EnvironmentObject private var router: Router
    @Environment(\.coachForFamily) private var family

    var body: some View {
        Bill(ground: "sky", label: "This week") {
            VStack(spacing: 0) {
                ForEach(week) { CoachDayRow(day: $0) }
            }
            if !family {
                Button {
                    SRHaptic.tap()
                    router.push(HealthRoute.goals, on: .health)
                } label: { BillKey(title: "Your goals", icon: "target", filled: false) }
                .buttonStyle(SRPressStyle())
                .accessibilityIdentifier("coach-goals")
            }
        }
    }
}

private struct CoachDayRow: View {
    let day: CoachWeekDay
    @Environment(\.bill) private var ink

    var body: some View {
        let today = day.state == "today", tags = [CoachWords.state(day), day.strength ? "Strength" : nil].compactMap { $0 }
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline) {
                Text(day.name).font(SR.Text.title(14))
                Spacer(minLength: 8)
                Text(tags.joined(separator: ", ")).font(SR.Text.label(13))
            }
            Text(day.what)
                .font(SR.Text.display(20))
                .strikethrough(day.state == "missed")
                .opacity(day.state == "rest" ? 0.7 : 1)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(today ? ink.ground : ink.words)
        .padding(.vertical, 12)
        .padding(.horizontal, today ? 12 : 0)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(today ? ink.words : .clear)
        .overlay(alignment: .top) { BillRule(thin: true) }
        .accessibilityElement(children: .combine)
    }
}

/// Points to be made, each numbered and each with its study.
private struct CoachPoints: View {
    let points: [CoachReason]

    var body: some View {
        ForEach(Array(points.enumerated()), id: \.element) { index, point in
            VStack(alignment: .leading, spacing: 8) {
                BillRule()
                HStack(alignment: .top, spacing: 14) {
                    Text("\(index + 1)").font(SR.Text.figure(44)).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        BillSays(text: point.text, size: 17)
                        BillStudy(point.evidence)
                    }
                }
            }
        }
    }
}

private struct CoachWhyBill: View {
    let brief: CoachBrief
    @ObservedObject var desk: CoachDesk

    var body: some View {
        let ask = brief.asks.first { $0.id == "after" && $0.activityId != nil }
        Bill(ground: "cream", label: "Why") {
            CoachPoints(points: brief.reasons)
            if let ask, let activity = ask.activityId {
                BillRule()
                BillSays(text: ask.line, size: 17)
                BillScale(label: "Effort", range: 1...10, low: "Hardly anything", high: "All I had", value: nil, identifier: "coach-effort") { desk.rate(activity, effort: $0) }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("coach-why")
    }
}

private struct CoachStrengthBill: View {
    let strength: CoachStrength
    @ObservedObject var desk: CoachDesk

    var body: some View {
        Bill(ground: "olive", label: strength.title, aside: "\(strength.minutes) minutes") {
            ForEach(strength.lifts, id: \.self) { lift in
                VStack(alignment: .leading, spacing: 3) {
                    BillRule()
                    Text(lift.name).font(SR.Text.display(26))
                    Text(lift.sets).font(SR.Text.title(18))
                    BillNote(text: lift.how)
                }
                .accessibilityElement(children: .combine)
            }
            BillSays(text: strength.how, size: 17)
            Button {
                SRHaptic.ok()
                desk.lifted(strength.minutes)
            } label: { BillKey(title: "Done it", icon: "checkmark") }
            .buttonStyle(SRPressStyle())
            .accessibilityIdentifier("coach-lifted")
        }
    }
}

// MARK: - Looking back

private struct CoachHistoryBill: View {
    let history: CoachHistory

    var body: some View {
        let longest = Double(max(1, history.builds.map(\.weeks).max() ?? 1))
        Bill(ground: "petrol", label: "Your running so far") {
            Text(history.title.heldTogether).font(SR.Text.hero(32)).fixedSize(horizontal: false, vertical: true)
            BillFacts(facts: history.figures)
            if history.builds.count > 1 {
                BillRule()
                Text("Every time you\u{2019}ve built up").font(SR.Text.display(20))
                ForEach(history.builds, id: \.self) { build in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(build.label).font(SR.Text.title(15))
                            Spacer(minLength: 8)
                            Text(CoachWords.build(build)).font(SR.Text.secondary(13)).multilineTextAlignment(.trailing)
                        }
                        BillBar(share: Double(build.weeks) / longest, height: 18, going: build.going)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            CoachPoints(points: history.points)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("coach-history")
    }
}

private struct CoachReviewBill: View {
    let review: CoachReview

    var body: some View {
        Bill(ground: "orange", label: "The week looked back on", aside: review.span) {
            Text(review.focus.title.heldTogether).font(SR.Text.hero(34)).fixedSize(horizontal: false, vertical: true)
            BillSays(text: review.focus.line, size: 17)
            BillStudy(review.focus.evidence)
            ForEach(review.findings) { CoachFindingRow(finding: $0) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("coach-review")
    }
}

private struct CoachFindingRow: View {
    let finding: CoachFinding

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            BillRule(thin: true)
            Text(finding.title).font(SR.Text.title(15))
            HStack(spacing: 8) {
                if finding.tone == "warn" { Image(systemName: "exclamationmark.square.fill").accessibilityLabel("Worth a look") }
                Text(finding.value)
            }
            .font(SR.Text.figure(28))
            BillNote(text: finding.line)
            BillStudy(finding.evidence)
        }
    }
}

// MARK: - Talking to it, and what it should know

private struct CoachTalkBill: View {
    let brief: CoachBrief
    @EnvironmentObject private var router: Router

    var body: some View {
        if AccessStore.shared.allows(.chat) {
            Bill(ground: "ink", label: "Talk it through") {
                Text("Ask jkai").font(SR.Text.hero(34))
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(CoachWords.questions(brief), id: \.self) { question in
                        Button {
                            SRHaptic.tap()
                            router.ask(question, refs: [.healthDay(TurnRef.localDay())])
                        } label: {
                            BillSays(text: question, size: 18)
                                .multilineTextAlignment(.leading)
                                .padding(.vertical, 14)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .overlay(alignment: .top) { BillRule(thin: true) }
                    }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("coach-talk")
        }
    }
}

private struct CoachYouBill: View {
    let profile: CoachProfile?
    let advice: String
    @ObservedObject var desk: CoachDesk

    private static let days = ReadWords.weekdays.enumerated().map { CoachWords.Choice(id: "\($0.offset)", label: String($0.element.prefix(3))) }

    var body: some View {
        let had = profile ?? CoachProfile(), days = Set(had.strengthDays.map(String.init))
        Bill(ground: "pale", label: "What the coach should know") {
            BillRule()
            Text("What have you got to lift?").font(SR.Text.display(20))
            BillChips(label: "To lift", choices: CoachWords.kits, picked: Set([profile?.kit].compactMap { $0 }), identifier: "coach-kit") { kit in
                desk.set {
                    $0.kit = kit
                    $0.weights = $0.weights && CoachWords.heavy.contains(kit)
                }
            }
            BillRule()
            Text("Strength days").font(SR.Text.display(20))
            BillChips(label: "Strength days", choices: Self.days, picked: days,
                      off: days.count >= CoachWords.mostStrengthDays ? Set(Self.days.map(\.id)).subtracting(days) : [], identifier: "coach-day") { day in
                desk.set { $0.strengthDays = CoachWords.flipped($0.strengthDays, Int(day) ?? 0).sorted() }
            }
            BillNote(text: days.isEmpty ? "With none picked, it chooses the days that suit the week." : "It keeps to these.")
            BillRule()
            Text("Leave out of strength work").font(SR.Text.display(20))
            BillChips(label: "Leave out", choices: CoachWords.places, picked: Set(had.avoid), identifier: "coach-avoid") { place in
                desk.set { $0.avoid = CoachWords.flipped($0.avoid, place) }
            }
            BillRule()
            Toggle(isOn: Binding(get: { had.careful }, set: { on in desk.set { $0.careful = on } })) {
                Text("A doctor has told me to take care with exercise").font(SR.Text.bodyMedium(16))
            }
            .accessibilityIdentifier("coach-careful")
            BillNote(text: "While it\u{2019}s on, nothing hard is ever asked for.")
            BillRule(thin: true)
            BillNote(text: advice)
        }
    }
}

// MARK: - On the front page

/// The coach on Health's front page: the day's word, and anything firm there is
/// to say about the last few. All of it opens the coach.
struct CoachFront: View {
    let read: CoachRead?
    let open: () -> Void

    var body: some View {
        Button {
            SRHaptic.tap()
            open()
        } label: {
            VStack(spacing: 0) {
                Bill(ground: read?.brief.call.ground ?? "sky") {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("Your coach").font(SR.Text.title(16))
                            Spacer(minLength: 8)
                            Image(systemName: "arrow.right").font(SR.Text.title(16)).accessibilityHidden(true)
                        }
                        BillWord(text: read?.brief.call.word ?? "Today", size: 96)
                        Text((read?.brief.call.line ?? "Working out what to do today from last night and the week.").heldTogether)
                            .font(SRType.plain(17, .semibold, .headline))
                            .lineLimit(3, reservesSpace: true)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .redacted(reason: read == nil ? .placeholder : [])
                }
                if let said = read?.brief.verdict.headline, said.tone != .good { CoachFrontVerdict(said: said) }
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("health-coach")
    }

    private var spoken: String {
        guard let brief = read?.brief else { return "Your coach, loading" }
        let told = brief.verdict.headline.flatMap { $0.tone == .good ? nil : "\($0.word). \($0.line)" }
        return ["Your coach. \(brief.call.word). \(brief.call.line)", told].compactMap { $0 }.joined(separator: " ")
    }
}

private struct CoachFrontVerdict: View {
    let said: CoachHeadline

    var body: some View {
        Bill(ground: CoachWords.ground(said.tone)) {
            VStack(alignment: .leading, spacing: 4) {
                Text(said.word).font(SR.Text.hero(30))
                Text(said.line.heldTogether)
                    .font(SRType.plain(16, .medium, .body))
                    .lineLimit(4)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

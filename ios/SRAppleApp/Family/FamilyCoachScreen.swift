import SwiftUI

/// Somebody's own coach. Off until they turn it on.
struct FamilyCoachScreen: View {
    @ObservedObject private var coach = FamilyCoach.shared
    @State private var opened = false

    var body: some View {
        FamilyCoachPage(coach: coach, store: coach.store, opened: opened)
            .environment(\.coachForFamily, true)
            .task {
                await coach.open()
                opened = true
            }
    }
}

private struct FamilyCoachPage: View {
    @ObservedObject var coach: FamilyCoach
    @ObservedObject var store: ReadStore<CoachRead>
    let opened: Bool

    private var on: Bool { coach.state?.on == true }

    var body: some View {
        ScrollViewReader { page in
            BillPage(title: "Coach", identifier: "family-coach-page", top: on ? coach.light == nil ? store.value?.brief.call.ground ?? "sky" : "orange" : "petrol", foot: on ? "ink" : "petrol",
                     refresh: { await coach.open() }) {
                if coach.state == nil {
                    BillWaiting(state: opened ? .failed("It couldn\u{2019}t be reached.") : .loading, what: "The coach") { Task { await coach.open() } }
                } else if !on {
                    FamilyCoachOffer(coach: coach)
                } else {
                    if let light = coach.light {
                        FamilyCoachLightBills(light: light, child: coach.state?.kind == "light")
                    } else if let read = store.value {
                        CoachBills(read: read, asOf: nil, desk: coach.desk) { withAnimation { page.scrollTo("coach-today", anchor: .top) } }
                    } else {
                        BillWaiting(state: coach.failure.map { .failed($0) } ?? .loading, what: "The coach") { Task { await coach.refresh() } }
                    }
                    FamilyCoachOff(coach: coach)
                }
            }
        }
        .environment(\.coachCards, store.value?.evidence ?? [:])
        .onChange(of: store.value?.generatedAt) { coach.desk.settle() }
    }
}

private struct FamilyCoachOffer: View {
    @ObservedObject var coach: FamilyCoach

    var body: some View {
        let light = coach.state?.kind == "light"
        Bill(ground: "petrol", label: "A coach, if you\u{2019}d like one") {
            BillWord(text: light ? "Let\u{2019}s go" : "Your coach")
            BillSays(text: light ? "Something fun to do each day, and a well done for your steps, your moving about and your sleep."
                : "What to do today and why, from your own steps, sleep, heart and workouts. Say how you feel, or what hurts, and it changes on the spot.")
            if light {
                BillNote(text: "Whoever looks after you can see what it says to you.")
            } else {
                BillNote(text: "It\u{2019}s yours. What you tell it stays on this iPhone. Your figures go to the family\u{2019}s own site to be worked out and aren\u{2019}t kept there. John can see that it\u{2019}s on, and nothing else.")
                BillNote(text: "It isn\u{2019}t medical advice, and a doctor or physio who has seen you comes first.")
            }
            if let failure = coach.failure { BillSays(text: failure, size: 16) }
            Button { Task { await coach.turn(true) } } label: { BillKey(title: coach.busy ? "Turning it on\u{2026}" : "Turn it on", icon: "figure.walk", wide: true) }
                .buttonStyle(SRPressStyle())
                .disabled(coach.busy)
                .accessibilityIdentifier("family-coach-on")
        }
    }
}

private struct FamilyCoachLightBills: View {
    let light: FamilyCoachLight
    /// Somebody's child, and not a grown-up with no age in Apple Health.
    let child: Bool

    var body: some View {
        Bill(ground: "orange", label: "Today") {
            BillWord(text: light.word).accessibilityIdentifier("family-coach-word")
            BillSays(text: light.line, size: 22)
        }
        Bill(ground: "cream") {
            ForEach(light.notes, id: \.title) { note in
                VStack(alignment: .leading, spacing: 4) {
                    Text(note.title).font(SR.Text.display(24)).fixedSize(horizontal: false, vertical: true)
                    BillSays(text: note.line, size: 17)
                }
                .accessibilityElement(children: .combine)
            }
        }
        if !child {
            Bill(ground: "sky", label: "For the whole coach") {
                BillSays(text: "It needs your age. Put your date of birth in the Health app, under your picture, and let SR read it.", size: 17)
            }
        }
    }
}

private struct FamilyCoachOff: View {
    @ObservedObject var coach: FamilyCoach
    @State private var asking = false

    var body: some View {
        Bill(ground: "ink") {
            if let failure = coach.failure { BillNote(text: failure) }
            Button { asking = true } label: { BillKey(title: "Turn the coach off", filled: false, wide: true) }
                .buttonStyle(SRPressStyle())
                .disabled(coach.busy)
                .accessibilityIdentifier("family-coach-off")
        }
        .confirmationDialog("Turn the coach off?", isPresented: $asking, titleVisibility: .visible) {
            Button("Turn it off", role: .destructive) { Task { await coach.turn(false) } }
        } message: {
            Text("What you\u{2019}ve told it is deleted from this iPhone.")
        }
    }
}

/// On the Steps page: the way in, and whoever of theirs has it on.
struct FamilyCoachStops: View {
    let hue: SR.Hue
    @ObservedObject private var coach = FamilyCoach.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let state = coach.state, state.kind != "own" || !state.children.isEmpty || !state.others.isEmpty {
                SRLineHeading(text: "Coaching")
                if state.kind != "own" {
                    NavigationLink(value: FamilyCoachRef()) {
                        SRStopRow(stop: SRStop(mark: .symbol("figure.walk.motion", hue), title: state.on ? "Your coach" : "A coach, if you\u{2019}d like one",
                                               detail: state.on ? "What to do today" : "What to do today, from your own steps and sleep. Off until you turn it on.", detailLines: 3, tint: hue.onPage))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("steps-coach")
                }
                ForEach(state.children, id: \.name) { child in
                    SRStopRow(stop: SRStop(mark: .symbol("figure.and.child.holdinghands", .family), title: "\(child.name)\u{2019}s coach",
                                           detail: child.light.map { "\($0.word). \($0.line)" } ?? "On, and not opened yet", detailLines: 3, tint: SR.Hue.family.onPage))
                        .accessibilityElement(children: .combine)
                }
                if !state.others.isEmpty {
                    SRStopRow(stop: SRStop(mark: .symbol("lock.fill", .family), title: "\(OutingLine.listed(state.others)) \(state.others.count == 1 ? "has" : "have") the coach on",
                                           detail: "What it says to them is theirs", titleLines: 2, tint: SR.Hue.family.onPage))
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("steps-coach-others")
                }
            }
        }
        .task { await coach.look() }
    }
}

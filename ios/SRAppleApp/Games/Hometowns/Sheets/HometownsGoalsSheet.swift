import SwiftUI

/// Goals: what the town needs to move up a tier. A bar for people, then each
/// thing on the list, ticked or with one "Find a spot" key that shows a good
/// place for it on the map.
struct HometownsGoalsSheet: View {
    @ObservedObject var store: HometownsStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: SR.sectionGap) {
                    if let town = store.town, let goals = HometownsGoals.of(town) {
                        header(goals)
                        list(goals)
                        note(goals)
                    } else {
                        SREmpty(title: "Nothing left to reach", icon: "flag.checkered",
                                message: "Your town has met every goal there is.")
                    }
                }
                .padding(.horizontal, SR.gutter)
                .padding(.vertical, 12)
            }
            .srGround(.warm)
            .navigationTitle("Goals")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("hometowns-goals")
    }

    private func tierName(_ tier: Int) -> String {
        if tier > 4 { return "Great Metropolis" }
        return store.copy.say("tier.\(tier)", store.level, or: HometownsCatalogue.tierName(tier))
    }

    private func header(_ goals: HometownsGoals) -> some View {
        SRPageHeader(kicker: "\(goals.done) of \(goals.total) done",
                     title: "Become a \(tierName(goals.tier))", strap: nil)
    }

    private func list(_ goals: HometownsGoals) -> some View {
        VStack(spacing: 0) {
            if goals.peopleNeeded > 0 {
                row(id: "people", title: "\(HometownsText.people(goals.people)) of \(HometownsText.people(goals.peopleNeeded)) people",
                    done: goals.enoughPeople, ask: "check:people")
            }
            ForEach(goals.items) { goal in
                Divider().overlay(SR.divider)
                row(id: goal.id, title: store.copy.say("check.\(goal.id)", store.level, or: HometownsCatalogue.humanised(goal.id)),
                    done: goal.done, ask: goal.ask)
            }
        }
        .padding(.horizontal, SR.cardPadding)
        .padding(.vertical, 4)
        .srGlassCard(.paper)
    }

    private func row(id: String, title: String, done: Bool, ask: String) -> some View {
        let line: String = title.prefix(1).uppercased() + title.dropFirst()
        return HStack(spacing: 12) {
            Image(systemName: done ? "checkmark.circle.fill" : "circle")
                .font(SR.Text.title(22))
                .foregroundStyle(done ? SR.good : SR.inkGhost)
                .accessibilityHidden(true)
            Text(line)
                .font(SR.Text.bodyMedium(16))
                .foregroundStyle(done ? SR.inkMuted : SR.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityValue(done ? "Done" : "Not yet")
            Spacer(minLength: 8)
            if !done {
                Button {
                    SRHaptic.tap()
                    store.suggest(ask)
                } label: {
                    HometownsBigLabel(title: "Find a spot")
                }
                .srButton(.regular)
                .accessibilityLabel("Find a spot for: \(title)")
                .accessibilityIdentifier("hometowns-goal-\(id)")
            }
        }
        .frame(minHeight: 56)
        .padding(.vertical, 4)
    }

    private func note(_ goals: HometownsGoals) -> some View {
        Text(goals.allDone ? "All done! Keep it up for two Regional Days and your town moves up."
             : "Goals are checked at the end of each month. Meet them all for two Regional Days to move up.")
            .font(SR.Text.secondary())
            .foregroundStyle(SR.inkMuted)
            .fixedSize(horizontal: false, vertical: true)
    }
}

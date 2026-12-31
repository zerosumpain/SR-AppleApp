import SwiftUI

/// The weights routine. Offered in a line until it is asked for; after that,
/// each lift with the weight to try, and somewhere to put what was done, big
/// enough to use between sets.
struct CoachWeightsBill: View {
    let weights: CoachWeights
    /// Today's session, once it has been written down.
    let done: CoachLog?
    @ObservedObject var desk: CoachDesk

    var body: some View {
        if weights.on { routine } else { offer }
    }

    private var offer: some View {
        Bill(ground: "sky", label: "Weights, if you want them") {
            Text("Want a weights routine?").font(SR.Text.hero(34)).fixedSize(horizontal: false, vertical: true)
            BillSays(text: "Two sessions that take turns, with your next weight worked out from what you write down. They keep clear of your long and hard days.", size: 17)
            Button { ask("gym") } label: { BillKey(title: "Yes, at my gym", wide: true) }
                .accessibilityIdentifier("coach-weights-gym")
            Button { ask("dumbbells") } label: { BillKey(title: "Yes, with dumbbells at home", filled: false, wide: true) }
                .accessibilityIdentifier("coach-weights-dumbbells")
        }
        .buttonStyle(SRPressStyle())
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("coach-weights-offer")
    }

    private func ask(_ kit: String) {
        SRHaptic.ok()
        desk.set {
            $0.kit = kit
            $0.weights = true
        }
    }

    private var routine: some View {
        Bill(ground: "olive", label: weights.place.map { "Weights at \($0)" } ?? "Weights", aside: "\(weights.session.minutes) minutes") {
            if let done {
                BillWord(text: "Done", size: 84)
                BillSays(text: (done.lifts ?? []).isEmpty ? "That\u{2019}s one of the week\u{2019}s two. Leave a day before the next." : "Written down. Next time\u{2019}s weights come from these. Leave a day before the next.")
            } else {
                BillWord(text: weights.day == nil ? weights.session.title : weights.when, size: 84)
                if weights.day == nil { BillSays(text: weights.when, size: 17) }
                BillSays(text: weights.session.how, size: 17)
                CoachWeightsForm(session: weights.session, desk: desk)
            }
            if !weights.progress.isEmpty { progress }
            CoachWeightsWhy(why: weights.why)
            BillRule(thin: true)
            CoachGymName(name: weights.place ?? "", desk: desk)
            Button {
                SRHaptic.tap()
                desk.set { $0.weights = false }
            } label: { BillKey(title: "Go back to the short session", filled: false, wide: true) }
            .buttonStyle(SRPressStyle())
            .accessibilityIdentifier("coach-weights-off")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("coach-weights")
    }

    private var progress: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("How far they\u{2019}ve come").font(SR.Text.display(20)).padding(.bottom, 10)
            ForEach(weights.progress, id: \.self) { lift in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(lift.name).font(SR.Text.title(16))
                        Text("\(lift.from) to \(lift.to)").font(SR.Text.secondary(14))
                    }
                    Spacer(minLength: 0)
                    Text(lift.change).font(SR.Text.title(16).monospacedDigit())
                }
                .padding(.vertical, 10)
                .overlay(alignment: .top) { BillRule(thin: true) }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// The lifts, and what was done of each.
private struct CoachWeightsForm: View {
    let session: CoachWeightSession
    @ObservedObject var desk: CoachDesk
    @State private var swapped: Set<String> = []
    @State private var wrote: [String: CoachWeightEntry] = [:]
    @FocusState private var typing: String?

    var body: some View {
        if session.lifts.isEmpty {
            BillSays(text: "There\u{2019}s nothing left to give you with those places left out.", size: 17)
        } else {
            let shown = session.lifts.map { $0.shown(swapped: swapped.contains($0.id)) }
            let ready = shown.compactMap { (wrote[$0.id] ?? CoachWeightEntry($0)).lifted($0.id) }
            ForEach(session.lifts) { lift in
                let way = lift.shown(swapped: swapped.contains(lift.id))
                CoachWeightRow(way: way, other: lift.other(than: way), entry: Binding(get: { wrote[way.id] ?? CoachWeightEntry(way) }, set: { wrote[way.id] = $0 }),
                               typing: $typing) {
                    SRHaptic.tap()
                    swapped.formSymmetricDifference([lift.id])
                }
            }
            Button {
                typing = nil
                SRHaptic.ok()
                desk.lifted(session.minutes, ready)
            } label: {
                BillKey(title: ready.isEmpty ? "Say what you had left to save it" : ready.count == shown.count ? "Save the session" : "Save \(ready.count) of \(shown.count)", icon: "checkmark", wide: true)
            }
            .buttonStyle(SRPressStyle())
            .disabled(ready.isEmpty)
            .accessibilityIdentifier("coach-weights-save")
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { typing = nil }
                }
            }
        }
    }
}

private struct CoachWeightRow: View {
    let way: CoachWay
    let other: String?
    @Binding var entry: CoachWeightEntry
    var typing: FocusState<String?>.Binding
    let swap: () -> Void
    @Environment(\.bill) private var ink

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            BillRule()
            Text(way.name).font(SR.Text.display(24)).fixedSize(horizontal: false, vertical: true)
            HStack(alignment: .lastTextBaseline, spacing: 14) {
                Text(way.kg.map(CoachWeightEntry.kilos) ?? "Find it").font(SR.Text.figure(48)).lineLimit(1).minimumScaleFactor(0.6)
                Text(way.each ? "\(way.sets), in each hand" : way.sets).font(SR.Text.title(18))
            }
            .accessibilityElement(children: .combine)
            BillNote(text: "\(way.how) Rest \(way.rest).")
            BillNote(text: [way.last.map { "Last time \($0)." }, way.next].compactMap { $0 }.joined(separator: " "))
            kilos
            BillScale(label: "How many in the last set", range: CoachWeightEntry.counts(way.reps), value: entry.reps, identifier: "coach-reps-\(way.id)") { entry.reps = $0 }
            Text("Left in the tank").font(SR.Text.title(16)).accessibilityHidden(true)
            BillChips(label: "Left in the tank, \(way.name)", choices: CoachWeightEntry.tank, picked: Set([entry.left.map(String.init)].compactMap { $0 }), identifier: "coach-left-\(way.id)") {
                entry.left = Int($0)
            }
            if let other {
                Button(action: swap) {
                    Text("Do \(CoachWords.within(other)) instead").underline().font(SR.Text.title(15)).frame(minHeight: SR.tapTarget).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("coach-swap-\(way.id)")
            }
        }
    }

    private var kilos: some View {
        HStack(spacing: 0) {
            step("minus", "lighter", -1)
            TextField("kg", text: $entry.text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.center)
                .font(SR.Text.figure(26))
                .focused(typing, equals: way.id)
                .frame(minHeight: 54)
                .accessibilityLabel("\(way.name), kilos")
                .accessibilityIdentifier("coach-kg-\(way.id)")
            step("plus", "heavier", 1)
        }
        .overlay(Rectangle().strokeBorder(ink.words, lineWidth: 2))
    }

    private func step(_ icon: String, _ word: String, _ by: Double) -> some View {
        Button {
            SRHaptic.select()
            entry.bump(by * way.step, least: way.step)
        } label: {
            Image(systemName: icon).font(SR.Text.title(20)).frame(width: 60, height: 54).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(way.name), \(word)")
    }
}

private struct CoachWeightsWhy: View {
    let why: [CoachReason]
    @State private var open = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                SRHaptic.tap()
                withAnimation(.easeOut(duration: 0.2)) { open.toggle() }
            } label: {
                HStack(spacing: 7) {
                    Text("Why it\u{2019}s built like this").underline()
                    Image(systemName: open ? "chevron.up" : "chevron.down")
                }
                .font(SR.Text.title(16))
                .frame(minHeight: SR.tapTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(open ? "Open" : "Closed")
            .accessibilityIdentifier("coach-weights-why")
            if open {
                ForEach(why, id: \.self) { reason in
                    BillRule(thin: true)
                    BillSays(text: reason.text, size: 16)
                    BillStudy(reason.evidence)
                }
            }
        }
    }
}

private struct CoachGymName: View {
    let name: String
    @ObservedObject var desk: CoachDesk
    @State private var text = ""
    @Environment(\.bill) private var ink

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Where you lift").font(SR.Text.title(16))
            TextField("Your gym", text: $text)
                .font(SR.Text.bodyMedium(17))
                .submitLabel(.done)
                .onSubmit {
                    let said = text.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard said != name else { return }
                    desk.set { $0.gym = said.isEmpty ? nil : said }
                }
                .padding(.horizontal, 12)
                .frame(minHeight: 48)
                .overlay(Rectangle().strokeBorder(ink.words, lineWidth: 2))
                .accessibilityIdentifier("coach-gym")
        }
        .onAppear { text = name }
        .onChange(of: name) { text = name }
    }
}

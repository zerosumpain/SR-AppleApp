import SwiftUI

/// Everything made from research.
struct ResearchThingsScreen: View {
    @StateObject private var store = ResearchThingsStore()
    @Environment(\.scenePhase) private var phase

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: SR.cardGap) {
                SRChipStrip(chips: chips, selected: store.kind, identifier: "research-kinds") { store.kind = $0.id }
                    .padding(.horizontal, -SR.gutter)
                if let message = store.message { ResearchNote(text: message, tone: SR.error) }
                if !store.loaded && store.message == nil {
                    ProgressView().tint(SR.accent).frame(maxWidth: .infinity, minHeight: 120)
                } else if store.loaded && store.items.isEmpty {
                    ResearchNote(text: "Reports, pages to share, drawings, drafts and things to listen to are listed here once they are made from your research.")
                }
                ForEach(store.items) { ResearchThingRow(thing: $0) }
                if store.next != nil {
                    SRButton(title: "Show more", disabled: store.loading) { Task { await store.load(more: true) } }
                }
                if AccessStore.shared.current.owner {
                    VStack(alignment: .leading, spacing: 0) {
                        ResearchDoor(title: "Make something", detail: "From one piece of research", icon: "plus.circle",
                                     value: ResearchPage.make(runId: nil))
                    }
                    .researchCard()
                }
            }
            .padding(SR.gutter)
        }
        .accessibilityIdentifier("research-things")
        .srGround(.quiet)
        .navigationTitle("Things made")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: store.kind) { await store.load() }
        // Only while this screen shows, and only while something is being made.
        .task(id: "\(phase == .active) \(ResearchMadeWords.pollSeconds(store.items) ?? 0)") {
            guard phase == .active else { return }
            await store.follow()
        }
        .srRefreshable { await store.load() }
    }

    private var chips: [SRChip] {
        let kinds: [SRChip] = ResearchMakeKind.all.map { SRChip(id: $0.id, title: $0.label) }
        let all: [SRChip] = [SRChip(id: "", title: "Everything")] + kinds
        return all + [SRChip(id: "draft", title: "Draft")]
    }
}

/// One made thing in a list.
struct ResearchThingRow: View {
    let thing: ResearchThing

    var body: some View {
        NavigationLink(value: ResearchPage.thing(thing.id)) {
            VStack(alignment: .leading, spacing: 4) {
                Text(thing.title).font(SR.Text.title()).foregroundStyle(SR.ink).lineLimit(3)
                ResearchNote(text: [thing.kindLabel, thing.statusWords, ResearchWords.ago(thing.createdAt)]
                    .filter { !$0.isEmpty }.joined(separator: " · "))
                if let error = thing.error, !error.isEmpty { ResearchNote(text: error, tone: SR.warn) }
                if let stale = thing.stale, !stale.isEmpty { ResearchNote(text: stale, tone: SR.warn) }
                if let text = thing.preview?.text, !text.isEmpty {
                    Text(verbatim: text).font(SR.Text.secondary()).foregroundStyle(SR.inkSecondary).lineLimit(3)
                }
            }
            .multilineTextAlignment(.leading)
            .researchCard()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }
}

/// Ask for a thing to be made. A Casebook pack spends money, so its button
/// waits for a cap typed by hand.
struct ResearchMakeScreen: View {
    let runId: String?
    @StateObject private var store = ResearchMakeStore()
    @EnvironmentObject private var router: Router
    @State private var run = ""
    @State private var kind = "report-docx"
    @State private var shape = "long-read"
    @State private var need = ""
    @State private var cap = ""

    private var chosen: ResearchMakeKind { ResearchMakeKind.all.first { $0.id == kind } ?? ResearchMakeKind.all[0] }
    private var from: String { runId ?? (run.isEmpty ? store.runs.first?.id ?? "" : run) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SR.cardGap) {
                if runId == nil { source }
                what
                extras
                if let message = store.message { ResearchNote(text: message, tone: SR.error) }
                SRButton(title: store.busy ? "Asking" : "Make it", filled: true,
                         disabled: store.busy || from.isEmpty || !chosen.ready(capTyped: cap)) { make() }
                    .accessibilityIdentifier("research-make")
            }
            .padding(SR.gutter)
        }
        .scrollDismissesKeyboard(.interactively)
        .srGround(.quiet)
        .navigationTitle("Make something")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            if runId == nil { await store.loadRuns() }
        }
    }

    private var source: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("From which research").font(SR.Text.label()).foregroundStyle(SR.inkMuted)
            if store.runs.isEmpty {
                ResearchNote(text: "Ask a question first.")
            } else {
                Picker("From which research", selection: $run) {
                    Text(store.runs.first?.topic ?? "").tag("")
                    ForEach(store.runs.dropFirst()) { Text($0.topic).tag($0.id) }
                }
                .tint(SR.accentInk)
            }
        }
        .researchCard()
    }

    private var what: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(ResearchMakeKind.all) { one in
                Button {
                    SRHaptic.select()
                    kind = one.id
                } label: {
                    SRRow(title: one.label, subtitle: one.what, icon: one.id == kind ? "checkmark.circle.fill" : "circle")
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(one.id == kind ? .isSelected : [])
            }
        }
        .researchCard()
    }

    @ViewBuilder
    private var extras: some View {
        if chosen.id == "microsite" {
            VStack(alignment: .leading, spacing: 8) {
                Text("Shape of the page").font(SR.Text.label()).foregroundStyle(SR.inkMuted)
                Picker("Shape of the page", selection: $shape) {
                    ForEach(ResearchMakeKind.shapes, id: \.id) { Text($0.label).tag($0.id) }
                }
                .tint(SR.accentInk)
            }
            .researchCard()
        }
        if let needs = chosen.needs {
            VStack(alignment: .leading, spacing: 8) {
                TextField(needs, text: $need, axis: .vertical)
                    .lineLimit(1...5)
                    .researchBox()
                if chosen.spends {
                    TextField("Most it may spend, in US dollars", text: $cap)
                        .keyboardType(.decimalPad)
                        .researchBox()
                        .accessibilityIdentifier("research-make-cap")
                    ResearchNote(text: "The lowest setting costs $7 and the most is $25. The button works once you have typed a cap.")
                }
            }
            .researchCard()
        }
    }

    private func make() {
        Task {
            guard let id = await store.make(run: from, kind: chosen, need: need, shape: shape, cap: cap) else { return }
            SRHaptic.select()
            need = ""
            cap = ""
            router.pushFromHere(ResearchPage.thing(id))
        }
    }
}

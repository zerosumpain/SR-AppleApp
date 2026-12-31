import SwiftUI

/// Everything made from research.
struct ResearchThingsScreen: View {
    @StateObject private var store = ResearchThingsStore()
    @EnvironmentObject private var router: Router
    @Environment(\.scenePhase) private var phase

    var body: some View {
        let spans = ResearchLine.spans(store.items.count)
        ResearchListFrame(title: "Things made", identifier: "research-things") {
            SRChipStrip(chips: chips, selected: store.kind, identifier: "research-kinds") { store.kind = $0.id }
                .padding(.vertical, 8)
            if AccessStore.shared.current.owner, store.loaded {
                ResearchMain(title: "Make something", icon: "plus", identifier: "research-make-door") {
                    router.pushFromHere(ResearchPage.make(runId: nil))
                }
                .padding(.horizontal, SRLine.trailing)
                .padding(.top, 4)
                .padding(.bottom, 14)
            }
            if !store.loaded {
                ResearchWaiting(trouble: store.message) { Task { await store.load() } }
            } else if store.items.isEmpty {
                ResearchTop(sentence: LineSentence(runs: [.init("Nothing made yet.", .strong),
                                                          .init(" Reports, pages to share, drawings and things to listen to are kept here.")]),
                            identifier: "research-things-none")
            }
            ForEach(Array(store.items.enumerated()), id: \.element.id) { at, thing in
                ResearchThingStop(thing: thing, span: spans[at])
                    .onAppear { if at == store.items.count - 1, store.next != nil { Task { await store.load(more: true) } } }
            }
        }
        .researchBanner(store.loaded ? store.message : nil) { store.message = nil }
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
        ResearchPageFrame(title: "Make something", identifier: "research-make-screen") {
            VStack(alignment: .leading, spacing: 0) {
                ResearchTop(sentence: LineSentence(runs: [.init("What shall it be?", .strong), .init(" It is made from what the research found.")]),
                            identifier: "research-make-sentence")
                if runId == nil { source }
                ForEach(ResearchMakeKind.all) { one in
                    kindStop(one)
                    if one.id == kind { extras }
                }
            }
            .srPoster(0, foot: 24)
        }
        .safeAreaInset(edge: .bottom) {
            ResearchFoot(title: "Make it", icon: "arrow.right", busy: store.busy, disabled: from.isEmpty || !chosen.ready(capTyped: cap),
                         identifier: "research-make") { make() }
        }
        .researchBanner(store.message) { store.message = nil }
        .task {
            if runId == nil { await store.loadRuns() }
        }
    }

    private func kindStop(_ one: ResearchMakeKind) -> some View {
        let on = one.id == kind
        return Button {
            SRHaptic.select()
            withAnimation(.easeInOut(duration: 0.2)) { kind = one.id }
        } label: {
            SRStopRow(stop: SRStop(mark: on ? .symbol("checkmark", ResearchInk.hue) : .ring(ResearchInk.hue.onPage),
                                   title: one.label, detail: one.what, detailLines: 3))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("research-kind-\(one.id)")
    }

    private var source: some View {
        Group {
            if store.runs.isEmpty {
                ResearchNote(text: "Ask a question first.")
            } else {
                Menu {
                    Picker("From which research", selection: $run) {
                        Text(store.runs.first?.topic ?? "").tag("")
                        ForEach(store.runs.dropFirst()) { Text($0.topic).tag($0.id) }
                    }
                } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("From: \(store.runs.first { $0.id == from }?.topic ?? "")").multilineTextAlignment(.leading)
                        Image(systemName: "chevron.up.chevron.down").font(.system(size: 12, weight: .bold)).accessibilityHidden(true)
                    }
                    .font(SR.Text.title(16))
                    .foregroundStyle(SR.accentInk)
                    .frame(maxWidth: .infinity, minHeight: SR.tapTarget, alignment: .leading)
                }
            }
        }
        .padding(.horizontal, SRLine.trailing)
        .padding(.bottom, 6)
    }

    /// What the kind chosen needs to be told, under it.
    @ViewBuilder
    private var extras: some View {
        if chosen.id == "microsite" || chosen.needs != nil {
            ResearchBeside {
                if chosen.id == "microsite" {
                    Picker("Shape of the page", selection: $shape) {
                        ForEach(ResearchMakeKind.shapes, id: \.id) { Text($0.label).tag($0.id) }
                    }
                    .tint(SR.accentInk)
                }
                if let needs = chosen.needs {
                    TextField(needs, text: $need, axis: .vertical).lineLimit(1...5).researchBox()
                }
                if chosen.spends {
                    TextField("Most it may spend, in US dollars", text: $cap)
                        .keyboardType(.decimalPad)
                        .researchBox()
                        .accessibilityIdentifier("research-make-cap")
                    ResearchNote(text: "The lowest setting costs $7 and the most is $25. The button works once you have typed a cap.")
                }
            }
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

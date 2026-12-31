import SwiftUI

/// Studio: tick findings, say what you need, and get a draft that shows its
/// sources.
struct ResearchStudioScreen: View {
    @StateObject private var store: ResearchStudioStore
    @EnvironmentObject private var router: Router
    @State private var asking = false

    init(runId: String?) {
        _store = StateObject(wrappedValue: ResearchStudioStore(runId: runId))
    }

    var body: some View {
        let spans = ResearchLine.spans(store.findings.count)
        ResearchListFrame(title: "Studio", identifier: "research-studio") {
            if let studio = store.studio {
                ResearchTop(sentence: LineSentence(runs: [.init("Pick what matters", .strong), .init(" and have it written up, with its sources kept.")]),
                            identifier: "research-studio-sentence")
                SRChipStrip(chips: runChips(studio), selected: store.runId, identifier: "research-studio-runs") { store.runId = $0.id }
                SRChipStrip(chips: standingChips, selected: store.standing, identifier: "research-studio-standing") { store.standing = $0.id }
                    .padding(.bottom, 8)
                if store.findings.isEmpty { ResearchNote(text: "No findings here.").padding(.horizontal, SRLine.trailing) }
                ForEach(Array(store.findings.enumerated()), id: \.element.id) { at, finding in row(finding, spans[at]) }
                if store.next != nil {
                    Button { Task { await store.load(more: true) } } label: { SRAnswer(title: "Show more", busy: store.loading) }
                        .buttonStyle(.plain)
                        .disabled(store.loading)
                        .padding(.leading, SRLine.words)
                        .padding(.vertical, 10)
                }
                if !studio.drafts.isEmpty {
                    let ends = ResearchLine.spans(studio.drafts.count)
                    SRLineHeading(text: "Already written")
                    ForEach(Array(studio.drafts.enumerated()), id: \.element.id) { ResearchThingStop(thing: $0.element, span: ends[$0.offset]) }
                }
            } else {
                ResearchWaiting(trouble: store.message) { Task { await store.load() } }
            }
        }
        .searchable(text: $store.search, prompt: "Search findings")
        .toolbar {
            if !store.picked.isEmpty {
                ToolbarItem(placement: .topBarTrailing) { Button("Clear") { store.clearPicks() }.accessibilityLabel("Untick all \(store.picked.count)") }
            }
        }
        .safeAreaInset(edge: .bottom) {
            if store.studio?.canDraft == true {
                // With nothing ticked, one piece of research is used whole.
                ResearchFoot(title: store.picked.isEmpty ? (store.runId.isEmpty ? "Pick a finding first" : "Write from all of it") : "Write from \(store.picked.count)", icon: "square.and.pencil",
                             disabled: store.picked.isEmpty && store.runId.isEmpty, identifier: "research-write") { asking = true }
            }
        }
        .researchBanner(store.studio == nil || asking ? nil : store.message) { store.message = nil }
        .sheet(isPresented: $asking) {
            if let studio = store.studio {
                ResearchDraftSheet(studio: studio, store: store) { id in router.pushFromHere(ResearchPage.thing(id)) }
            }
        }
        .task(id: store.filters) {
            // A pause, so typing in the search box is one request.
            if store.studio != nil { try? await Task.sleep(for: .milliseconds(300)) }
            if !Task.isCancelled { await store.load() }
        }
        .srRefreshable { await store.load() }
    }

    private func runChips(_ studio: ResearchStudio) -> [SRChip] {
        let runs: [SRChip] = studio.runs.map { SRChip(id: $0.id, title: String($0.topic.prefix(40))) }
        return [SRChip(id: "", title: "All research")] + runs
    }

    private var standingChips: [SRChip] {
        let sure: [SRChip] = ["agreed", "single", "disputed", "contradicted"].map {
            SRChip(id: $0, title: ResearchWords.standing($0) ?? $0)
        }
        return [SRChip(id: "", title: "All")] + sure
    }

    private func row(_ finding: ResearchStudio.Finding, _ span: LineSpan) -> some View {
        let on = store.picked.contains(finding.id)
        let sure = finding.standingLabel ?? finding.standing.flatMap(ResearchWords.standing) ?? ""
        return Button {
            SRHaptic.select()
            store.toggle(finding.id)
        } label: {
            SRStopRow(stop: SRStop(mark: on ? .symbol("checkmark", ResearchInk.hue) : .ring(ResearchInk.hue.onPage), title: finding.text,
                                   detail: [sure, finding.source?.title ?? "", finding.runTopic].filter { !$0.isEmpty }.joined(separator: ", "),
                                   titleLines: 8, detailLines: 3),
                      span: span, ramp: ResearchInk.ramp)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// What the writing is for, who reads it, and how long.
struct ResearchDraftSheet: View {
    let studio: ResearchStudio
    @ObservedObject var store: ResearchStudioStore
    let started: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var need = ""
    @State private var audience = ""
    @State private var form = "briefing"
    @State private var words = 500
    @State private var voice = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("What is it for?", text: $need, axis: .vertical).lineLimit(2...6).accessibilityIdentifier("research-need")
                    TextField("Who will read it", text: $audience)
                } footer: {
                    Text(store.picked.isEmpty ? "It uses all of that research." : "It uses the \(ResearchWords.count(store.picked.count, "finding")) you ticked.")
                }
                Section {
                    Picker("Kind of writing", selection: $form) { ForEach(studio.forms) { Text($0.label).tag($0.id) } }
                    Picker("Length", selection: $words) { ForEach(studio.lengths, id: \.words) { Text($0.label).tag($0.words) } }
                    Toggle("Write in my voice", isOn: $voice).tint(SR.accent)
                } footer: {
                    if let message = store.message { Text(message).foregroundStyle(SR.error) }
                }
            }
            .font(SR.Text.body())
            .srGround(.quiet)
            .navigationTitle("Write from it")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .safeAreaInset(edge: .bottom) {
                ResearchFoot(title: "Write the draft", icon: "arrow.right", busy: store.drafting, identifier: "research-draft") { draft() }
            }
            .onAppear { store.message = nil }
        }
    }

    private func draft() {
        Task {
            guard let id = await store.draft(need: need, audience: audience, form: form, words: words, voice: voice) else { return }
            SRHaptic.ok()
            dismiss()
            started(id)
        }
    }
}

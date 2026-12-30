import SwiftUI

/// Studio: tick findings, say what you need, and get a draft that shows its
/// sources.
struct ResearchStudioScreen: View {
    @StateObject private var store: ResearchStudioStore
    @EnvironmentObject private var router: Router
    @State private var need = ""
    @State private var audience = ""
    @State private var form = "briefing"
    @State private var words = 500
    @State private var voice = false

    init(runId: String?) {
        _store = StateObject(wrappedValue: ResearchStudioStore(runId: runId))
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: SR.cardGap) {
                if let studio = store.studio {
                    filters(studio)
                    ForEach(store.findings) { row($0) }
                    if store.findings.isEmpty { ResearchNote(text: "No findings here.") }
                    if store.next != nil {
                        SRButton(title: "Show more", disabled: store.loading) { Task { await store.load(more: true) } }
                    }
                    if studio.canDraft { asking(studio) }
                    drafts(studio)
                } else if let message = store.message {
                    SREmpty(title: "Studio", icon: "square.and.pencil", message: message, actionLabel: "Try again", action: { retry() })
                } else {
                    ProgressView().tint(SR.accent).frame(maxWidth: .infinity, minHeight: 200)
                }
            }
            .padding(SR.gutter)
        }
        .scrollDismissesKeyboard(.interactively)
        .accessibilityIdentifier("research-studio")
        .srGround(.quiet)
        .navigationTitle("Studio")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: store.filters) {
            // A pause, so typing in the search box is one request.
            if store.studio != nil { try? await Task.sleep(for: .milliseconds(300)) }
            if !Task.isCancelled { await store.load() }
        }
        .srRefreshable { await store.load() }
    }

    private func retry() {
        Task { await store.load() }
    }

    @ViewBuilder
    private func filters(_ studio: ResearchStudio) -> some View {
        SRChipStrip(chips: runChips(studio), selected: store.runId, identifier: "research-studio-runs") { store.runId = $0.id }
            .padding(.horizontal, -SR.gutter)
        SRChipStrip(chips: standingChips, selected: store.standing, identifier: "research-studio-standing") { store.standing = $0.id }
            .padding(.horizontal, -SR.gutter)
        TextField("Search findings", text: $store.search)
            .submitLabel(.search)
            .researchBox()
        if !store.picked.isEmpty {
            SRButton(title: "Untick all \(store.picked.count)") { store.clearPicks() }
        }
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

    private func row(_ finding: ResearchStudio.Finding) -> some View {
        let on = store.picked.contains(finding.id)
        let sure = finding.standingLabel ?? finding.standing.flatMap(ResearchWords.standing) ?? ""
        return Button {
            SRHaptic.select()
            store.toggle(finding.id)
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Image(systemName: on ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(on ? SR.accent : SR.inkMuted)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(finding.text).font(SR.Text.body()).foregroundStyle(SR.ink)
                    ResearchNote(text: [sure, finding.source?.title ?? "", finding.runTopic].filter { !$0.isEmpty }.joined(separator: " · "))
                }
                .multilineTextAlignment(.leading)
            }
            .researchCard()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func asking(_ studio: ResearchStudio) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ResearchNote(text: store.picked.isEmpty
                ? (store.runId.isEmpty ? "Tick findings above, or choose one piece of research." : "With nothing ticked, it uses all of that research.")
                : "\(ResearchWords.count(store.picked.count, "finding")) ticked.")
            TextField("What is it for?", text: $need, axis: .vertical)
                .lineLimit(2...6)
                .researchBox()
                .accessibilityIdentifier("research-need")
            TextField("Who will read it", text: $audience)
                .researchBox()
            Picker("Kind of writing", selection: $form) {
                ForEach(studio.forms) { Text($0.label).tag($0.id) }
            }
            .tint(SR.accentInk)
            Picker("Length", selection: $words) {
                ForEach(studio.lengths, id: \.words) { Text($0.label).tag($0.words) }
            }
            .tint(SR.accentInk)
            Toggle("Write in my voice", isOn: $voice)
                .font(SR.Text.body())
                .tint(SR.accent)
            if let message = store.message { ResearchNote(text: message, tone: SR.error) }
            SRButton(title: store.drafting ? "Asking" : "Write the draft", filled: true, disabled: store.drafting) { draft() }
                .accessibilityIdentifier("research-draft")
        }
        .researchCard()
    }

    @ViewBuilder
    private func drafts(_ studio: ResearchStudio) -> some View {
        if !studio.drafts.isEmpty {
            SRSectionLabel(text: "Drafts").padding(.top, 8)
            ForEach(studio.drafts) { ResearchThingRow(thing: $0) }
        }
    }

    private func draft() {
        Task {
            guard let id = await store.draft(need: need, audience: audience, form: form, words: words, voice: voice) else { return }
            SRHaptic.select()
            router.pushFromHere(ResearchPage.thing(id))
        }
    }
}

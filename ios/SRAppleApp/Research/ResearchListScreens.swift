import SwiftUI

/// A run's findings, or its sources.
struct ResearchListScreen: View {
    let ref: ResearchListRef

    var body: some View {
        switch ref.what {
        case .findings: ResearchFindingsScreen(ref: ref)
        case .sources: ResearchSourcesScreen(runId: ref.runId)
        }
    }
}

/// Every finding, with who says it and in what words.
private struct ResearchFindingsScreen: View {
    @StateObject private var store: ResearchFindingsStore
    @EnvironmentObject private var router: Router
    private let canDismiss: Bool

    init(ref: ResearchListRef) {
        canDismiss = ref.canDismiss
        _store = StateObject(wrappedValue: ResearchFindingsStore(id: ref.runId, standing: ref.standing, only: ref.findings))
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: SR.cardGap) {
                if store.only.isEmpty {
                    SRChipStrip(chips: chips, selected: store.standing, identifier: "research-standing") { store.standing = $0.id }
                        .padding(.horizontal, -SR.gutter)
                    Toggle("Only dismissed", isOn: $store.dismissed)
                        .font(SR.Text.body())
                        .tint(SR.accent)
                }
                if let message = store.message { ResearchNote(text: message, tone: SR.error) }
                if !store.loaded && store.message == nil {
                    ProgressView().tint(SR.accent).frame(maxWidth: .infinity, minHeight: 120)
                } else if store.loaded && store.items.isEmpty {
                    ResearchNote(text: "No findings here.")
                }
                ForEach(store.items) { row($0) }
                if store.next != nil {
                    SRButton(title: "Show more", disabled: store.loading) { Task { await store.load(more: true) } }
                }
            }
            .padding(SR.gutter)
        }
        .srGround(.quiet)
        .navigationTitle("Findings")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: "\(store.standing) \(store.dismissed)") { await store.load() }
        .srRefreshable { await store.load() }
    }

    private var chips: [SRChip] {
        [SRChip(id: "", title: "All")] + ["agreed", "single", "disputed", "contradicted"].map {
            SRChip(id: $0, title: ResearchWords.standing($0) ?? $0)
        }
    }

    private func row(_ finding: ResearchFinding) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            let sure = finding.standingLabel ?? finding.standing.flatMap(ResearchWords.standing)
            let said: [String?] = [finding.isCounter ? "Against" : nil, sure, ResearchWords.day(finding.eventDate),
                                   finding.dismissed ? "Dismissed" : nil]
            let facts = said.compactMap { $0 }.filter { !$0.isEmpty }
            if !facts.isEmpty {
                Text(facts.joined(separator: " · "))
                    .font(SR.Text.label())
                    .foregroundStyle(finding.standing == "disputed" || finding.standing == "contradicted" ? SR.warn : SR.inkMuted)
            }
            Text(finding.text)
                .font(SR.Text.body())
                .foregroundStyle(SR.ink)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(Array(finding.quotes.enumerated()), id: \.offset) { _, quote in
                Button {
                    SRHaptic.tap()
                    router.pushFromHere(ResearchSourceRef(runId: store.id, sourceId: quote.sourceId))
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(quote.number.map { "[\($0)] \(ResearchWords.stance(quote.stance))" } ?? ResearchWords.stance(quote.stance))
                            .font(SR.Text.label())
                            .foregroundStyle(SR.accentInk)
                        // A stranger's words: shown as they are.
                        Text(verbatim: "“\(quote.quote)”").font(SR.Text.secondary()).foregroundStyle(SR.inkSecondary)
                    }
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, minHeight: SR.tapTarget, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityHint("Opens the source")
            }
            if canDismiss {
                SRButton(title: finding.dismissed ? "Restore" : "Dismiss") {
                    Task { await store.setDismissed(finding, !finding.dismissed) }
                }
            }
        }
        .researchCard()
    }
}

/// Every page and file it used.
private struct ResearchSourcesScreen: View {
    @StateObject private var store: ResearchSourcesStore

    init(runId: String) {
        _store = StateObject(wrappedValue: ResearchSourcesStore(id: runId))
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: SR.cardGap) {
                TextField("Search sources", text: $store.search)
                    .submitLabel(.search)
                    .researchBox()
                if let message = store.message { ResearchNote(text: message, tone: SR.error) }
                if !store.loaded && store.message == nil {
                    ProgressView().tint(SR.accent).frame(maxWidth: .infinity, minHeight: 120)
                } else if store.loaded && store.items.isEmpty {
                    ResearchNote(text: "No sources here.")
                }
                ForEach(store.items) { source in
                    NavigationLink(value: ResearchSourceRef(runId: store.id, sourceId: source.id)) { row(source) }
                        .buttonStyle(.plain)
                        .accessibilityElement(children: .combine)
                }
                if store.next != nil {
                    SRButton(title: "Show more", disabled: store.loading) { Task { await store.load(more: true) } }
                }
            }
            .padding(SR.gutter)
        }
        .scrollDismissesKeyboard(.interactively)
        .srGround(.quiet)
        .navigationTitle("Sources")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: store.search) {
            if store.loaded { try? await Task.sleep(for: .milliseconds(300)) }
            if !Task.isCancelled { await store.load() }
        }
        .srRefreshable { await store.load() }
    }

    private func row(_ source: ResearchSourceRow) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text([source.number.map { "[\($0)]" }, source.publisher].compactMap { $0 }.joined(separator: " "))
                .font(SR.Text.label())
                .foregroundStyle(SR.inkMuted)
            Text(source.title).font(SR.Text.title()).foregroundStyle(SR.ink)
            ResearchNote(text: [source.isNew ? "New" : "", ResearchWords.readState(source.readState),
                                source.findings > 0 ? ResearchWords.count(source.findings, "finding") : "",
                                source.watched ? "Watched" : "", source.isFile ? "A file in Drive" : ""]
                .filter { !$0.isEmpty }.joined(separator: " · "))
        }
        .multilineTextAlignment(.leading)
        .researchCard()
        .contentShape(Rectangle())
    }
}

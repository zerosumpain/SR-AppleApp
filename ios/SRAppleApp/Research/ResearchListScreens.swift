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

/// Every finding: how sure as its mark, and under it who says so, in their words.
private struct ResearchFindingsScreen: View {
    @StateObject private var store: ResearchFindingsStore
    @EnvironmentObject private var router: Router
    private let canDismiss: Bool

    init(ref: ResearchListRef) {
        canDismiss = ref.canDismiss
        _store = StateObject(wrappedValue: ResearchFindingsStore(id: ref.runId, standing: ref.standing, only: ref.findings))
    }

    var body: some View {
        let spans = ResearchLine.spans(store.items.count)
        ResearchListFrame(title: store.dismissed ? "Dismissed" : "Findings", identifier: "research-findings-list") {
            if store.only.isEmpty {
                SRChipStrip(chips: chips, selected: store.standing, identifier: "research-standing") { store.standing = $0.id }
                    .padding(.vertical, 8)
            }
            if !store.loaded {
                ResearchWaiting(trouble: store.message) { Task { await store.load() } }
            } else if store.items.isEmpty {
                ResearchNote(text: "No findings here.").padding(.horizontal, SRLine.trailing)
            }
            ForEach(Array(store.items.enumerated()), id: \.element.id) { at, finding in
                row(finding, spans[at])
                    .onAppear { if at == store.items.count - 1 { Task { await store.load(more: true) } } }
            }
        }
        .toolbar {
            if store.only.isEmpty, canDismiss {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Toggle("Show only dismissed", isOn: $store.dismissed)
                    } label: { Image(systemName: "line.3.horizontal.decrease.circle") }
                        .accessibilityLabel("Filter")
                }
            }
        }
        .task(id: "\(store.standing) \(store.dismissed)") { await store.load() }
        .srRefreshable { await store.load() }
        .researchBanner(store.loaded ? store.message : nil) { store.message = nil }
    }

    private var chips: [SRChip] {
        [SRChip(id: "", title: "All")] + ["agreed", "single", "disputed", "contradicted"].map {
            SRChip(id: $0, title: ResearchWords.standing($0) ?? $0)
        }
    }

    private func row(_ finding: ResearchFinding, _ span: LineSpan) -> some View {
        ResearchBeside(mark: ResearchInk.standing(finding.standing), span: span) {
            Text(finding.text)
                .font(SRType.rounded(17, .bold, .headline))
                .foregroundStyle(SR.ink)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
            let facts = said(finding)
            if !facts.isEmpty { ResearchNote(text: facts, tone: SR.inkSecondary) }
            ForEach(Array(finding.quotes.enumerated()), id: \.offset) { _, quote in
                Button {
                    SRHaptic.tap()
                    router.pushFromHere(ResearchSourceRef(runId: store.id, sourceId: quote.sourceId))
                } label: {
                    ResearchQuote(words: quote.quote, from: [ResearchWords.stance(quote.stance), quote.number.map { "source \($0)" }]
                        .compactMap { $0 }.joined(separator: ", "), against: quote.stance == "contradicts")
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityHint("Opens the source")
            }
            if canDismiss {
                ResearchAside(title: finding.dismissed ? "Restore" : "Dismiss", about: finding.text) {
                    Task { await store.setDismissed(finding, !finding.dismissed) }
                }
            }
        }
    }

    private func said(_ finding: ResearchFinding) -> String {
        [finding.isCounter ? "Against" : nil, finding.standingLabel ?? finding.standing.flatMap(ResearchWords.standing), ResearchWords.day(finding.eventDate)]
            .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

/// A stranger's words, shown as they are, beside a rule of their own.
struct ResearchQuote: View {
    let words: String
    let from: String
    var against = false

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(verbatim: "\u{201C}\(words)\u{201D}").font(SR.Text.body()).foregroundStyle(SR.ink)
            if !from.isEmpty { Text(from).font(SR.Text.secondary()).foregroundStyle(against ? SR.warn : SR.inkSecondary) }
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, minHeight: SR.tapTarget, alignment: .leading)
        .padding(.leading, 12)
        .overlay(alignment: .leading) { Capsule().fill(against ? SR.warn : SR.accent).frame(width: 3) }
    }
}

/// Every page and file it used, by the number the answer gives it.
private struct ResearchSourcesScreen: View {
    @StateObject private var store: ResearchSourcesStore

    init(runId: String) {
        _store = StateObject(wrappedValue: ResearchSourcesStore(id: runId))
    }

    var body: some View {
        let spans = ResearchLine.spans(store.items.count)
        ResearchListFrame(title: "Where it looked", identifier: "research-sources-list") {
            if !store.loaded {
                ResearchWaiting(trouble: store.message) { Task { await store.load() } }
            } else if store.items.isEmpty {
                ResearchNote(text: "No sources here.").padding(.horizontal, SRLine.trailing).padding(.top, 12)
            }
            ForEach(Array(store.items.enumerated()), id: \.element.id) { at, source in
                ResearchStopLink(stop: SRStop(mark: mark(source), title: source.title, detail: said(source),
                                              figure: source.isNew ? "New" : nil, figureColour: SR.accentInk, titleLines: 3, detailLines: 2),
                                 value: ResearchSourceRef(runId: store.id, sourceId: source.id), span: spans[at], identifier: "research-source-\(source.id)")
                    .onAppear { if at == store.items.count - 1 { Task { await store.load(more: true) } } }
            }
        }
        .searchable(text: $store.search, prompt: "Search sources")
        .task(id: store.search) {
            if store.loaded { try? await Task.sleep(for: .milliseconds(300)) }
            if !Task.isCancelled { await store.load() }
        }
        .srRefreshable { await store.load() }
        .researchBanner(store.loaded ? store.message : nil) { store.message = nil }
    }

    private func mark(_ source: ResearchSourceRow) -> SRStopMark {
        if let number = source.number { return .number(number, ResearchInk.hue) }
        return .ring(source.readState == "unreadable" ? SR.inkMuted : ResearchInk.hue.onPage)
    }

    private func said(_ source: ResearchSourceRow) -> String {
        [source.publisher ?? "", source.findings > 0 ? ResearchWords.count(source.findings, "finding") : ResearchWords.readState(source.readState),
         source.watched ? "Watched" : "", source.isFile ? "A file in Drive" : ""].filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

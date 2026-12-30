import SwiftUI

/// Check a claim: what sources say about one sentence, and the past checks.
struct ResearchChecksScreen: View {
    @StateObject private var store = ResearchChecksStore()
    @Environment(\.scenePhase) private var phase
    @State private var claim = ""
    @FocusState private var typing: Bool

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: SR.cardGap) {
                ask
                if let message = store.message { ResearchNote(text: message, tone: SR.error) }
                SRSectionLabel(text: "Past checks").padding(.top, 8)
                if !store.loaded && store.message == nil {
                    ProgressView().tint(SR.accent).frame(maxWidth: .infinity, minHeight: 120)
                } else if store.loaded && store.items.isEmpty {
                    ResearchNote(text: "Nothing checked yet.")
                }
                ForEach(store.items) { ResearchCheckCard(check: $0) }
                if store.next != nil {
                    SRButton(title: "Show more", disabled: store.loading) { Task { await store.load(more: true) } }
                }
            }
            .padding(SR.gutter)
        }
        .scrollDismissesKeyboard(.interactively)
        .accessibilityIdentifier("research-checks")
        .srGround(.quiet)
        .navigationTitle("Check a claim")
        .navigationBarTitleDisplayMode(.inline)
        .task { await store.load() }
        // Only while this screen shows, and only while one is being checked.
        .task(id: "\(phase == .active) \(store.open.map(\.id).joined())") {
            guard phase == .active else { return }
            await store.follow()
        }
        .srRefreshable { await store.load() }
    }

    private var ask: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("One claim, in a full sentence", text: $claim, axis: .vertical)
                .lineLimit(2...6)
                .focused($typing)
                .researchBox()
                .accessibilityIdentifier("research-claim")
            SRButton(title: store.asking ? "Asking" : "Check it", filled: true,
                     disabled: store.asking || claim.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) {
                typing = false
                Task {
                    if await store.ask(claim) { claim = "" }
                }
            }
        }
        .researchCard()
    }
}

/// One check: the claim, the verdict, and the words it rests on.
private struct ResearchCheckCard: View {
    let check: ResearchCheck
    @State private var open = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(check.claim)
                .font(SR.Text.title())
                .foregroundStyle(SR.ink)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
            if ResearchWords.checking(check.status) {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small).tint(SR.accent)
                    ResearchNote(text: "Checking", tone: SR.accentInk)
                }
            } else if let verdict = check.verdictLabel ?? check.verdict {
                Text(verdict).font(SR.Text.bodyMedium()).foregroundStyle(SR.accentInk)
            }
            if let summary = check.summary, !summary.isEmpty { ResearchNote(text: summary, tone: SR.inkSecondary) }
            if let error = check.error, !error.isEmpty { ResearchNote(text: error, tone: SR.error) }
            ResearchNote(text: ResearchWords.ago(check.checkedAt ?? check.createdAt))
            if !check.evidence.isEmpty {
                DisclosureGroup(isExpanded: $open) {
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(Array(check.evidence.enumerated()), id: \.offset) { _, one in
                            evidence(one)
                        }
                    }
                    .padding(.top, 8)
                } label: {
                    Text("What it rests on").font(SR.Text.body()).foregroundStyle(SR.ink).frame(minHeight: SR.tapTarget)
                }
                .tint(SR.accent)
            }
            if let runId = check.runId {
                ResearchDoor(title: "The research it came from", detail: "", icon: "doc.text.magnifyingglass",
                             value: ResearchRunRef(id: runId))
            }
        }
        .researchCard()
    }

    private func evidence(_ one: ResearchCheck.Evidence) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            ResearchNote(text: [ResearchWords.stance(one.stance), one.publisher].compactMap { $0 }.joined(separator: " · "))
            // A stranger's words: shown as they are.
            Text(verbatim: "“\(one.quote)”")
                .font(SR.Text.secondary())
                .foregroundStyle(SR.inkSecondary)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
            if let url = URL(string: one.url), ResearchCitations.mayLeave(url) {
                Link(destination: url) {
                    Text(one.title.isEmpty ? one.url : one.title)
                        .font(SR.Text.secondary())
                        .foregroundStyle(SR.accentInk)
                        .multilineTextAlignment(.leading)
                        .frame(minHeight: SR.tapTarget, alignment: .leading)
                }
            }
        }
    }
}

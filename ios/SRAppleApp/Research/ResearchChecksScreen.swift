import SwiftUI

/// Check a claim: what sources say about one sentence, and the checks before
/// it, each marked by the way it came out.
struct ResearchChecksScreen: View {
    @StateObject private var store = ResearchChecksStore()
    @Environment(\.scenePhase) private var phase
    @State private var claim = ""
    @FocusState private var typing: Bool

    private var empty: Bool { claim.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        let spans = ResearchLine.spans(store.items.count)
        ResearchListFrame(title: "Check a claim", identifier: "research-checks") {
            ResearchTop(sentence: LineSentence(runs: [.init("Is it true?", .strong), .init(" Write one claim, and see which sources back it and which do not.")]),
                        identifier: "research-checks-sentence")
            VStack(alignment: .leading, spacing: 10) {
                TextField("One claim, in a full sentence", text: $claim, axis: .vertical)
                    .lineLimit(2...6)
                    .focused($typing)
                    .researchBox(large: true)
                    .accessibilityIdentifier("research-claim")
                Button { ask() } label: {
                    SRAnswer(title: "Check it", icon: "checkmark", ink: SR.paper, fill: SR.accentDeep, busy: store.asking)
                }
                .buttonStyle(.plain)
                .disabled(store.asking || empty)
                .opacity(empty ? 0.45 : 1)
                .accessibilityIdentifier("research-check-it")
            }
            .padding(.horizontal, SRLine.trailing)
            if !store.loaded {
                if store.message == nil { ProgressView().tint(SR.accent).frame(maxWidth: .infinity, minHeight: 120) }
            } else if !store.items.isEmpty {
                SRLineHeading(text: "Checked before")
            }
            ForEach(Array(store.items.enumerated()), id: \.element.id) { at, check in
                ResearchCheckRow(check: check, span: spans[at])
                    .onAppear { if at == store.items.count - 1, store.next != nil { Task { await store.load(more: true) } } }
            }
        }
        .task { await store.load() }
        // Only while this screen shows, and only while one is being checked.
        .task(id: "\(phase == .active) \(store.open.map(\.id).joined())") {
            guard phase == .active else { return }
            await store.follow()
        }
        .srRefreshable { await store.load() }
        .researchBanner(store.message) { store.message = nil }
    }

    private func ask() {
        typing = false
        SRHaptic.tap()
        Task { if await store.ask(claim) { claim = "" } }
    }
}

/// One check: the claim, the way it came out, and the words that rests on.
private struct ResearchCheckRow: View {
    let check: ResearchCheck
    let span: LineSpan
    @State private var open = false

    private var verdict: ResearchLine.Verdict { ResearchLine.verdict(check) }

    private var mark: SRStopMark {
        switch verdict {
        case .checking: return .dot(SR.accent)
        case .holds: return .dot(SR.good)
        case .against: return .dot(SR.error)
        case .unclear: return .ring(SR.warn)
        case .failed: return .ring(SR.inkMuted)
        }
    }

    private var tone: Color {
        switch verdict {
        case .checking: return SR.accentInk
        case .holds: return SR.good
        case .against: return SR.error
        case .unclear: return SR.warn
        case .failed: return SR.inkMuted
        }
    }

    private var came: String {
        switch verdict {
        case .checking: return "Checking"
        case .failed: return "Could not be checked"
        default: return check.verdictLabel ?? check.verdict ?? "Not settled"
        }
    }

    var body: some View {
        ResearchBeside(mark: mark, span: span) {
            VStack(alignment: .leading, spacing: 4) {
                Text(check.claim)
                    .font(SRType.rounded(17, .bold, .headline))
                    .foregroundStyle(SR.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text(came).font(SR.Text.title(15)).foregroundStyle(tone)
                if let said = [check.error, check.summary].compactMap({ $0 }).first(where: { !$0.isEmpty }) {
                    ResearchNote(text: said, tone: SR.inkSecondary)
                }
                ResearchNote(text: ResearchWords.ago(check.checkedAt ?? check.createdAt))
            }
            .accessibilityElement(children: .combine)
            if !check.evidence.isEmpty {
                ResearchAside(title: open ? "Hide what it rests on" : "What it rests on", about: check.claim) {
                    withAnimation(.easeInOut(duration: 0.2)) { open.toggle() }
                }
                if open { ForEach(Array(check.evidence.enumerated()), id: \.offset) { evidence($0.element) } }
            }
            if let runId = check.runId {
                NavigationLink(value: ResearchRunRef(id: runId)) {
                    Text("The research it came from").font(SR.Text.title(14)).foregroundStyle(SR.accentInk)
                        .frame(minHeight: SR.tapTarget).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder
    private func evidence(_ one: ResearchCheck.Evidence) -> some View {
        let from = [ResearchWords.stance(one.stance), one.title.isEmpty ? one.publisher ?? "" : one.title].filter { !$0.isEmpty }.joined(separator: ", ")
        let quote = ResearchQuote(words: one.quote, from: from, against: one.stance == "contradicts")
        if let url = URL(string: one.url), ResearchCitations.mayLeave(url) {
            Link(destination: url) { quote }.accessibilityHint("Opens the page")
        } else {
            quote
        }
    }
}

import SwiftUI

/// One made thing: what it holds, and what can be done with it. Followed only
/// while it is being made and this screen shows.
struct ResearchThingScreen: View {
    @StateObject private var store: ResearchThingStore
    @EnvironmentObject private var router: Router
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var phase
    @State private var deleting = false
    @State private var showingPage = false
    @State private var sharing: DriveLocalFile?
    @State private var note = ""

    init(id: String) {
        _store = StateObject(wrappedValue: ResearchThingStore(id: id))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SR.cardGap) {
                if store.gone {
                    SREmpty(title: "Not there any more", icon: "shippingbox", message: store.said)
                } else if let thing = store.thing {
                    heading(thing)
                    holds(thing)
                    if thing.kind == "draft" && thing.status == "ready" && thing.can?.remake == true { redraft }
                    actions(thing)
                } else if let message = store.said {
                    SREmpty(title: "Could not read this", icon: "exclamationmark.triangle", message: message,
                            actionLabel: "Try again", action: { retry() })
                } else {
                    ProgressView().tint(SR.accent).frame(maxWidth: .infinity, minHeight: 200)
                }
            }
            .padding(SR.gutter)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollDismissesKeyboard(.interactively)
        .accessibilityIdentifier("research-thing")
        .srGround(.quiet)
        .navigationTitle(store.thing?.kindLabel ?? "Made")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: "\(phase == .active) \(store.thing?.status ?? "")") {
            guard phase == .active else { return }
            await store.load()
            await store.follow()
        }
        .srRefreshable { await store.load() }
        .overlay(alignment: .bottom) {
            if store.thing != nil, !store.gone, let message = store.said {
                SRBanner(text: message)
                    .onTapGesture { store.hush() }
            }
        }
        .confirmationDialog("Delete this?", isPresented: $deleting, titleVisibility: .visible) {
            Button("Delete", role: .destructive) { delete() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("It goes from the website too. This cannot be undone.")
        }
        .sheet(isPresented: $showingPage) {
            ResearchPageSheet(title: store.thing?.kindLabel ?? "Page", html: store.content?.html ?? "")
        }
        .sheet(item: $sharing) { file in
            DriveActivitySheet(url: file.url)
        }
    }

    private func retry() {
        Task { await store.load() }
    }

    private func delete() {
        Task {
            if await store.delete() { dismiss() }
        }
    }

    private func heading(_ thing: ResearchThing) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(thing.title)
                .font(SR.Text.display())
                .foregroundStyle(SR.ink)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            ResearchNote(text: [thing.statusWords, ResearchWords.ago(thing.createdAt)].filter { !$0.isEmpty }.joined(separator: " · "))
            if ResearchMadeWords.pending(thing.status) && (thing.error ?? "").isEmpty {
                ProgressView().controlSize(.small).tint(SR.accent)
            }
            if let error = thing.error, !error.isEmpty { ResearchNote(text: error, tone: SR.warn) }
            if let stale = thing.stale, !stale.isEmpty { ResearchNote(text: stale, tone: SR.warn) }
            if let cost = thing.costUsd, cost > 0 { ResearchNote(text: "Spent $\(String(format: "%.2f", cost)).") }
            if let runId = thing.runId {
                ResearchDoor(title: "The research it came from", detail: "", icon: "doc.text.magnifyingglass",
                             value: ResearchRunRef(id: runId))
            }
        }
    }

    @ViewBuilder
    private func holds(_ thing: ResearchThing) -> some View {
        if let content = store.content {
            switch content.type {
            case "page":
                VStack(alignment: .leading, spacing: 8) {
                    if let alt = content.alt, !alt.isEmpty { ResearchNote(text: alt, tone: SR.inkSecondary) }
                    SRButton(title: "Open it", filled: true) { showingPage = true }
                }
                .researchCard()
            case "markdown":
                writing(content.markdown ?? "", unsupported: content.unsupported.isEmpty ? thing.unsupported : content.unsupported)
            case "chapters":
                ResearchListenCard(chapters: content.chapters)
            case "link":
                onTheSite(content.path)
            default:
                ResearchNote(text: "This app cannot show this one. Open it on the website.")
                onTheSite("research/made")
            }
        } else if thing.status == "ready" {
            onTheSite("research/made")
        }
    }

    @ViewBuilder
    private func onTheSite(_ path: String?) -> some View {
        let trimmed = String((path ?? "").drop { $0 == "/" })
        if !trimmed.isEmpty {
            Link(destination: SiteClient.shared.webURL(trimmed)) {
                SRAnswer(title: "Open on the web", icon: "safari")
            }
        }
    }

    /// A report or a draft, read with its sources under it.
    @ViewBuilder
    private func writing(_ markdown: String, unsupported: [String]) -> some View {
        let read = ResearchDraftRead.read(markdown)
        ResearchProse(markdown: read.body, refs: read.refs) { open($0, read.refs) }
            .researchCard()
            .researchLinks { open($0, read.refs) }
        if !unsupported.isEmpty {
            SRSectionLabel(text: "Not resting on any finding").padding(.top, 8)
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(unsupported.enumerated()), id: \.offset) { _, sentence in
                    Text(verbatim: sentence)
                        .font(SR.Text.secondary())
                        .foregroundStyle(SR.warn)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .researchCard()
        }
        if !read.refs.isEmpty {
            SRSectionLabel(text: "Sources").padding(.top, 8)
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(read.refs.enumerated()), id: \.offset) { _, ref in
                    sourceLine(ref)
                }
            }
            .researchCard()
        }
        if !read.note.isEmpty { ResearchNote(text: read.note) }
    }

    @ViewBuilder
    private func sourceLine(_ ref: ResearchCitationRef) -> some View {
        if let url = ref.url.flatMap(URL.init(string:)), ResearchCitations.mayLeave(url) {
            Link(destination: url) {
                Text(verbatim: "[\(ref.number)] \(ref.title)")
                    .font(SR.Text.secondary())
                    .foregroundStyle(SR.accentInk)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, minHeight: SR.tapTarget, alignment: .leading)
            }
        } else {
            ResearchNote(text: "[\(ref.number)] \(ref.title)", tone: SR.inkSecondary)
        }
    }

    private func open(_ number: Int, _ refs: [ResearchCitationRef]) {
        if let url = refs.first(where: { $0.number == number })?.url.flatMap(URL.init(string:)), ResearchCitations.mayLeave(url) {
            openURL(url)
        }
    }

    private var redraft: some View {
        VStack(alignment: .leading, spacing: 8) {
            SRButton(title: "Check it against the findings", disabled: store.busy) { Task { await store.checkDraft() } }
            TextField("What to change", text: $note, axis: .vertical)
                .lineLimit(1...5)
                .researchBox()
            SRButton(title: "Write it again", disabled: store.busy || note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) {
                Task {
                    guard let id = await store.revise(note) else { return }
                    note = ""
                    router.pushFromHere(ResearchPage.thing(id))
                }
            }
        }
        .researchCard()
    }

    @ViewBuilder
    private func actions(_ thing: ResearchThing) -> some View {
        VStack(spacing: 8) {
            if thing.status == "ready" && ResearchMadeWords.hasFile(store.content) {
                SRButton(title: "Share the file", disabled: store.busy) {
                    Task {
                        if let url = await store.file() { sharing = DriveLocalFile(url: url) }
                    }
                }
            }
            if let content = store.content, content.type == "chapters" {
                ShareLink(item: ResearchMadeWords.chapterWords(content.chapters)) {
                    SRAnswer(title: "Share the words", icon: "square.and.arrow.up")
                }
            }
            if let link = store.link {
                ShareLink(item: link) {
                    SRAnswer(title: "Send the public link", icon: "link")
                }
                ResearchNote(text: link.absoluteString)
            }
            if thing.can?.share == true {
                if thing.shared {
                    SRButton(title: "Stop sharing the page", disabled: store.busy) { Task { await store.unshare() } }
                } else {
                    SRButton(title: "Get a public link", disabled: store.busy) { Task { await store.share(origin: SiteClient.shared.origin) } }
                }
            }
            if thing.can?.drive == true { SRButton(title: "Keep in Drive", disabled: store.busy) { Task { await store.keep() } } }
            if thing.can?.remake == true { SRButton(title: "Make it again", disabled: store.busy) { Task { await store.remake() } } }
            if thing.can?.delete == true { SRButton(title: "Delete", disabled: store.busy) { deleting = true } }
        }
    }
}

import SwiftUI

/// Research: ask, what is working, what is new, and every run. A door in More.
struct ResearchScreen: View {
    @StateObject private var store = ResearchBoardStore()
    @EnvironmentObject private var router: Router

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SR.cardGap) {
                if let board = store.board {
                    content(board)
                } else if let message = store.said {
                    SREmpty(title: "Research", icon: "doc.text.magnifyingglass", message: message,
                            actionLabel: "Try again", action: { retry() })
                } else {
                    ProgressView().tint(SR.accent).frame(maxWidth: .infinity, minHeight: 200)
                }
            }
            .padding(SR.gutter)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollDismissesKeyboard(.interactively)
        .accessibilityIdentifier("research-screen")
        .srGround(.quiet)
        .navigationTitle("Research")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .principal) { SRBarMark() } }
        // Every time it is shown, so a run just opened is no longer new.
        .task { await store.load() }
        .task(id: store.search + "|" + store.status) {
            guard store.board != nil else { return }
            try? await Task.sleep(for: .milliseconds(300))
            if !Task.isCancelled { await store.find() }
        }
        .srRefreshable { await store.load() }
        .overlay(alignment: .bottom) {
            if store.board != nil, let message = store.said {
                SRBanner(text: message)
                    .onTapGesture { store.hush() }
            }
        }
    }

    private func retry() {
        Task { await store.load() }
    }

    @ViewBuilder
    private func content(_ board: ResearchBoard) -> some View {
        SRLead(sentence: ResearchWords.sentence(working: board.live.count, new: board.recent.filter { $0.newCount > 0 }.count, total: board.total),
               identifier: "research-sentence")
            .frame(maxWidth: .infinity, alignment: .leading)

        ResearchAskCard(board: board, store: store) { id in
            router.pushFromHere(ResearchRunRef(id: id))
        }

        if let lead = board.lead {
            SRSectionLabel(text: "New").padding(.top, 8)
            NavigationLink(value: ResearchRunRef(id: lead.run.id)) {
                VStack(alignment: .leading, spacing: 4) {
                    ResearchNote(text: [lead.run.topic, ResearchWords.ago(lead.at)].filter { !$0.isEmpty }.joined(separator: " · "))
                    Text(lead.headline).font(SR.Text.display()).foregroundStyle(SR.ink)
                    if !lead.body.isEmpty { Text(lead.body).font(SR.Text.body()).foregroundStyle(SR.inkSecondary).lineLimit(5) }
                }
                .multilineTextAlignment(.leading)
                .researchCard()
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("research-lead")
        }

        if !board.live.isEmpty {
            SRSectionLabel(text: "Working").padding(.top, 8)
            ForEach(board.live) { ResearchRowView(row: $0) }
        }

        SRSectionLabel(text: "All research").padding(.top, 8)
        TextField("Search research", text: $store.search)
            .submitLabel(.search)
            .researchBox()
            .accessibilityIdentifier("research-search")
        SRChipStrip(chips: ResearchWords.filters.map { SRChip(id: $0.id, title: $0.label) }, selected: store.status,
                    identifier: "research-filter") { store.status = $0.id }
            .padding(.horizontal, -SR.gutter)
        if store.runs.isEmpty {
            ResearchNote(text: store.narrowed ? "Nothing matches that." : "Nothing here yet.")
        }
        LazyVStack(alignment: .leading, spacing: SR.cardGap) {
            ForEach(store.runs) { ResearchRowView(row: $0) }
        }
        if store.next != nil {
            SRButton(title: store.loading ? "Getting more" : "Show more", disabled: store.loading) {
                Task { await store.more() }
            }
        }

        SRSectionLabel(text: "More").padding(.top, 8)
        VStack(alignment: .leading, spacing: 0) {
            ResearchDoor(title: "Things made", detail: "Reports, pages, charts and audio", icon: "shippingbox", value: ResearchPage.things)
            if board.can?.draft == true {
                ResearchDoor(title: "Studio", detail: "Draft something from what was found", icon: "square.and.pencil", value: ResearchPage.studio(runId: nil))
            }
            ResearchDoor(title: "Check a claim", detail: "And past checks", icon: "checkmark.seal", value: ResearchPage.checks)
        }
        .researchCard()
    }
}

/// The question box: five ways, what type, and links to read.
private struct ResearchAskCard: View {
    let board: ResearchBoard
    @ObservedObject var store: ResearchBoardStore
    let started: (String) -> Void

    @State private var question = ""
    @State private var way = "brief"
    @State private var kind = "knowledge"
    @State private var grounding = "off"
    @State private var links = ""
    @State private var addingLinks = false
    @State private var everyHours = 24
    @State private var ends = false
    @State private var until = Date().addingTimeInterval(30 * 86_400)
    @FocusState private var typing: Bool

    private var chosen: ResearchWay? { board.ways.first { $0.id == way } ?? board.ways.first }
    private var badLink: String? { ResearchWords.badLink(links) }
    private var ready: Bool {
        !question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && badLink == nil && !store.starting
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField("What do you want to find out?", text: $question, axis: .vertical)
                .lineLimit(2...8)
                .focused($typing)
                .researchBox()
                .accessibilityIdentifier("research-question")
            chips(board.ways.map { SRChip(id: $0.id, title: $0.label) }, chosen?.id, "research-way") { way = $0 }
            if let chosen {
                ResearchNote(text: [chosen.gets, chosen.takes].filter { !$0.isEmpty }.joined(separator: " "))
            }
            if chosen?.long == true {
                Text("Type").font(SR.Text.label()).foregroundStyle(SR.inkMuted)
                chips(board.kinds.map { SRChip(id: $0.id, title: $0.label) }, kind, "research-kind") { kind = $0 }
                if let blurb = board.kinds.first(where: { $0.id == kind })?.blurb { ResearchNote(text: blurb) }
            }
            if chosen?.id == "instant" && !board.grounding.isEmpty {
                chips(board.grounding.map { SRChip(id: $0.id, title: $0.label) }, grounding, "research-grounding") { grounding = $0 }
            }
            if chosen?.id == "standing" {
                chips([SRChip(id: "24", title: "Every day"), SRChip(id: "168", title: "Every week")], String(everyHours),
                      "research-every") { everyHours = Int($0) ?? 24 }
                Toggle("Stop on a date", isOn: $ends)
                    .font(SR.Text.body())
                    .tint(SR.accent)
                if ends {
                    DatePicker("Until", selection: $until, in: Date()..., displayedComponents: .date)
                        .font(SR.Text.body())
                }
            }
            if addingLinks {
                TextField("Links to read, one to a line", text: $links, axis: .vertical)
                    .lineLimit(1...6)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .focused($typing)
                    .researchBox()
                if let badLink { ResearchNote(text: "Not a web address: \(badLink)", tone: SR.error) }
            } else {
                SRButton(title: "Add links to read") { addingLinks = true }
            }
            SRButton(title: store.starting ? "Starting" : "Start", filled: true, disabled: !ready) { start() }
                .accessibilityIdentifier("research-start")
        }
        .researchCard()
    }

    /// A strip of chips to the card's own edges.
    private func chips(_ all: [SRChip], _ selected: String?, _ identifier: String, choose: @escaping (String) -> Void) -> some View {
        SRChipStrip(chips: all, selected: selected, identifier: identifier) { choose($0.id) }
            .padding(.horizontal, -SR.gutter)
    }

    private func start() {
        guard let chosen else { return }
        typing = false
        let ask = ResearchAsk.made(question: question, way: chosen, kind: kind, links: links, everyHours: everyHours,
                                   until: ends ? until : nil, grounding: grounding)
        Task {
            guard let id = await store.start(ask) else { return }
            SRHaptic.select()
            question = ""
            links = ""
            addingLinks = false
            started(id)
        }
    }
}

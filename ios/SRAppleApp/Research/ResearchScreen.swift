import SwiftUI

/// Research, on the app's line: the newest thing found as the sentence, then
/// what is new, what is being looked into, what is done, and what can be made
/// of it. A door in More. What it says is decided in `ResearchLine.swift`.
struct ResearchScreen: View {
    @StateObject private var store = ResearchBoardStore()
    @EnvironmentObject private var router: Router
    @State private var asking = false

    var body: some View {
        ResearchPageFrame(title: "Research", identifier: "research-screen") {
            if let board = store.board {
                top(board).srPoster(0, foot: 14)
                finished(board)
                doors(board).srPoster(2, foot: 24)
            } else {
                ResearchWaiting(trouble: store.said) { Task { await store.load() } }.srPoster(0)
            }
        }
        .toolbar { ToolbarItem(placement: .principal) { SRBarMark() } }
        // Every time it is shown, so a run just opened is no longer new.
        .task { await store.load() }
        .srRefreshable { await store.load() }
        .researchBanner(store.board == nil || asking ? nil : store.said) { store.hush() }
        .sheet(isPresented: $asking) {
            if let board = store.board {
                ResearchAskSheet(board: board, store: store) { id in router.pushFromHere(ResearchRunRef(id: id)) }
            }
        }
    }

    // MARK: The top

    @ViewBuilder
    private func top(_ board: ResearchBoard) -> some View {
        let about = ResearchLine.about(board)
        VStack(alignment: .leading, spacing: 0) {
            // Something found opens the run it was found in.
            if let about, let lead = board.lead {
                NavigationLink(value: ResearchRunRef(id: lead.run.id)) {
                    ResearchTop(sentence: ResearchLine.board(board), identifier: "research-sentence", under: about)
                        .multilineTextAlignment(.leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("research-lead")
            } else {
                ResearchTop(sentence: ResearchLine.board(board), identifier: "research-sentence")
            }
            // Side by side, or one under the other at the largest sizes.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) { ways }
                VStack(alignment: .leading, spacing: 10) { ways }
            }
            .padding(.horizontal, SRLine.trailing)
            .padding(.bottom, 6)

            let news = ResearchLine.news(board), working = ResearchLine.working(board)
            if !news.isEmpty {
                SRLineHeading(text: "New since you looked")
                ForEach(news) { ResearchRunStop(stop: $0) }
            }
            if !working.isEmpty {
                SRLineHeading(text: "Being looked into")
                ForEach(working) { ResearchRunStop(stop: $0) }
            }
        }
    }

    @ViewBuilder
    private var ways: some View {
        Button {
            SRHaptic.tap()
            asking = true
        } label: { SRAnswer(title: "Ask something", icon: "plus", ink: SR.paper, fill: SR.accentDeep) }
            .buttonStyle(.plain)
            .accessibilityIdentifier("research-ask")
        NavigationLink(value: ResearchPage.checks) { SRAnswer(title: "Check a claim") }
            .buttonStyle(.plain)
            .accessibilityIdentifier("research-check")
    }

    // MARK: The rest

    @ViewBuilder
    private func finished(_ board: ResearchBoard) -> some View {
        let stops = ResearchLine.finished(board)
        if !stops.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                SRLineHeading(text: "To go back to")
                ForEach(stops) { ResearchRunStop(stop: $0) }
                ResearchDoor(title: "All your research", detail: "Search it, or show only what is finished", icon: "magnifyingglass",
                             figure: "\(board.total)", identifier: "research-all", value: ResearchPage.library)
            }
            .srPoster(1, foot: 14)
        }
    }

    private func doors(_ board: ResearchBoard) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SRLineHeading(text: "Made from it")
            ResearchDoor(title: "Things made", detail: "Reports, pages, charts and things to listen to", icon: "shippingbox.fill",
                         identifier: "research-things-door", value: ResearchPage.things)
            if board.can?.draft == true {
                ResearchDoor(title: "Studio", detail: "Pick findings and have something written from them", icon: "square.and.pencil",
                             identifier: "research-studio-door", value: ResearchPage.studio(runId: nil))
            }
        }
    }
}

// MARK: - Every run

/// All of it, to search. Its rows come and go as it scrolls.
struct ResearchLibraryScreen: View {
    @StateObject private var store = ResearchBoardStore()

    var body: some View {
        let spans = ResearchLine.spans(store.runs.count)
        ResearchListFrame(title: "All your research", identifier: "research-library") {
            SRChipStrip(chips: ResearchWords.filters.map { SRChip(id: $0.id, title: $0.label) }, selected: store.status,
                        identifier: "research-filter") { store.status = $0.id }
                .padding(.vertical, 8)
            if store.board == nil {
                ResearchWaiting(trouble: store.said) { Task { await store.load() } }
            } else if store.runs.isEmpty {
                ResearchNote(text: store.narrowed ? "Nothing matches that." : "Nothing here yet.").padding(.horizontal, SRLine.trailing)
            }
            ForEach(Array(store.runs.enumerated()), id: \.element.id) { at, row in
                ResearchRunStop(stop: ResearchLine.stop(row), span: spans[at])
                    // The next page is on its way before the end is reached.
                    .onAppear { if at == store.runs.count - 1 { Task { await store.more() } } }
            }
            if store.loading, !store.runs.isEmpty { ProgressView().tint(SR.accent).frame(maxWidth: .infinity, minHeight: 60) }
        }
        .searchable(text: $store.search, prompt: "Search your research")
        .task { await store.load() }
        .task(id: store.search + "|" + store.status) {
            guard store.board != nil else { return }
            try? await Task.sleep(for: .milliseconds(300))
            if !Task.isCancelled { await store.find() }
        }
        .srRefreshable { await store.load() }
        .researchBanner(store.board == nil ? nil : store.said) { store.hush() }
    }
}

// MARK: - Asking

/// The question, and how far to go with it, as stops on the line: a quick
/// answer first, and one that keeps looking last, reached dotted.
struct ResearchAskSheet: View {
    let board: ResearchBoard
    @ObservedObject var store: ResearchBoardStore
    let started: (String) -> Void

    @Environment(\.dismiss) private var dismiss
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
    private var missing: String? { ResearchLine.missing(question: question, links: links) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    TextField("What do you want to know?", text: $question, axis: .vertical)
                        .lineLimit(2...7)
                        .focused($typing)
                        .researchBox(large: true)
                        .accessibilityIdentifier("research-question")
                        .padding(.horizontal, SRLine.trailing)
                        .padding(.top, 12)
                        .padding(.bottom, 4)
                    if let message = store.message {
                        ResearchNote(text: message, tone: SR.error).padding(.horizontal, SRLine.trailing).padding(.top, 8)
                    }
                    SRLineHeading(text: "How far to go")
                    ForEach(board.ways) { wayStop($0) }
                    more
                }
                .padding(.bottom, 24)
                .srLine(ResearchInk.ramp)
            }
            .scrollDismissesKeyboard(.interactively)
            .srGround(.quiet)
            .navigationTitle("Ask")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .safeAreaInset(edge: .bottom) {
                ResearchFoot(title: "Start", icon: "arrow.right", busy: store.starting, disabled: missing != nil, identifier: "research-start") { start() }
                    .accessibilityHint(missing ?? "")
            }
            .onAppear {
                store.hush()
                typing = true
            }
        }
    }

    private func wayStop(_ one: ResearchWay) -> some View {
        let on = one.id == chosen?.id
        return Button {
            SRHaptic.select()
            typing = false
            withAnimation(.easeInOut(duration: 0.2)) { way = one.id }
        } label: {
            SRStopRow(stop: SRStop(mark: on ? .symbol("checkmark", ResearchInk.hue) : .ring(ResearchInk.hue.onPage), title: one.label,
                                   detail: [one.gets, one.takes].filter { !$0.isEmpty }.map(ResearchLine.ended).joined(separator: " "), detailLines: 3,
                                   later: one.id == "standing"))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("research-way-\(one.id)")
    }

    /// Only what belongs to the way chosen.
    @ViewBuilder
    private var more: some View {
        if chosen?.long == true, !board.kinds.isEmpty {
            strip("What kind of question", board.kinds, kind, "research-kind") { kind = $0 }
            if let blurb = board.kinds.first(where: { $0.id == kind })?.blurb { ResearchNote(text: blurb).padding(.horizontal, SRLine.trailing) }
        }
        if chosen?.id == "instant", !board.grounding.isEmpty {
            strip("Look anything up", board.grounding, grounding, "research-grounding") { grounding = $0 }
        }
        if chosen?.id == "standing" {
            heading("How often")
            SRChipStrip(chips: [SRChip(id: "24", title: "Every day"), SRChip(id: "168", title: "Every week")], selected: String(everyHours),
                        identifier: "research-every") { everyHours = Int($0.id) ?? 24 }
            VStack(alignment: .leading, spacing: 8) {
                Toggle("Stop on a date", isOn: $ends).tint(SR.accent)
                if ends { DatePicker("Until", selection: $until, in: Date()..., displayedComponents: .date) }
            }
            .font(SR.Text.body())
            .foregroundStyle(SR.ink)
            .padding(.horizontal, SRLine.trailing)
            .padding(.top, 8)
        }
        if addingLinks {
            heading("Pages to read first")
            TextField("Web addresses, one to a line", text: $links, axis: .vertical)
                .lineLimit(1...6)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .researchBox()
                .padding(.horizontal, SRLine.trailing)
                .accessibilityIdentifier("research-links")
            if let bad = ResearchWords.badLink(links) {
                ResearchNote(text: "\(bad) is not a web address.", tone: SR.error).padding(.horizontal, SRLine.trailing).padding(.top, 6)
            }
        } else {
            Button { withAnimation { addingLinks = true } } label: { SRAnswer(title: "Add pages to read", icon: "link") }
                .buttonStyle(.plain)
                .padding(.horizontal, SRLine.trailing)
                .padding(.top, 18)
        }
    }

    private func heading(_ text: String) -> some View {
        Text(text)
            .font(SR.Text.label(13))
            .foregroundStyle(SR.inkMuted)
            .padding(.horizontal, SRLine.trailing)
            .padding(.top, 18)
            .padding(.bottom, 4)
            .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder
    private func strip(_ name: String, _ all: [ResearchChoice], _ selected: String, _ identifier: String, choose: @escaping (String) -> Void) -> some View {
        heading(name)
        SRChipStrip(chips: all.map { SRChip(id: $0.id, title: $0.label) }, selected: selected, identifier: identifier) { choose($0.id) }
            .padding(.bottom, 4)
    }

    private func start() {
        guard let chosen else { return }
        typing = false
        let ask = ResearchAsk.made(question: question, way: chosen, kind: kind, links: links, everyHours: everyHours,
                                   until: ends ? until : nil, grounding: grounding)
        Task {
            guard let id = await store.start(ask) else { return }
            SRHaptic.ok()
            dismiss()
            started(id)
        }
    }
}

import SwiftUI

/// Actions (John, 2026-12-25: "a new screen to exist called actions, off the
/// main page"): one line through everything jkai is holding for, everything that
/// has stopped until he looks, what goes together across his life, and what there
/// is for when he likes. Each opens where it is and is answered there.
///
/// The site writes the words and says which answers it takes
/// (`WaitingList`); a turn that has stopped is drawn as the chat's own card. A
/// yes that sends, spends or cannot be undone asks for Face ID. A no never does.
struct WaitingScreen: View {
    let target: String?
    @ObservedObject private var store = WaitingStore.shared
    @ObservedObject private var daydream = DaydreamStore.shared
    @EnvironmentObject private var router: Router
    @Environment(\.scenePhase) private var scenePhase
    /// One at a time: the page stays a list.
    @State private var open: String?
    /// One has been opened, by the page or by him. After that they are all his
    /// to open: nothing that arrives later may close what he is reading.
    @State private var chosen = false
    /// What he has typed, by item, so a look at another does not lose it.
    @State private var drafts: [String: String] = [:]
    /// The one a tapped alert was about is no longer waiting.
    @State private var gone = false
    /// The private form is up. The page's and not the row's: a list that comes
    /// back without it must not take away what he is typing.
    @State private var filling: Filling?
    /// Which page this is, to the store: there can be one on another tab.
    @State private var page = UUID()

    private struct Filling: Identifiable {
        let item: WaitingItem
        let form: KeyAsk
        var id: String { item.id }
    }

    /// Whether what asked for this is still waiting. A connection that has come
    /// back by itself is left to the site, which says so when the form is saved.
    /// So is a list that could not be read: not knowing is no reason to take
    /// away what he has typed.
    private func wanted(_ one: Filling) -> Bool {
        !one.form.isRequest || store.holds(one.item.id) != false
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    SRLead(sentence: WaitingWords.sentence(store.list, answered: store.answered, failed: store.message != nil), identifier: "waiting-sentence")
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, SRLine.trailing)
                        .padding(.top, 12)
                        .padding(.bottom, 4)
                    if gone { aside("The one you tapped isn’t waiting any more.") }
                    if let list = store.list {
                        ForEach(WaitingItem.Part.allCases, id: \.self) { part in
                            if part == .later { section(WaitingWords.together, list.joined) }
                            section(WaitingWords.heading(part), list.items.filter { $0.part == part && $0.kind != .joined })
                        }
                        if store.hasMoreIdeas { moreIdeas(list) }
                        if let missing = WaitingWords.missing(list.missing) { aside(missing) }
                    } else if store.message == nil {
                        ProgressView().tint(SR.accent)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 40)
                    }
                    if let message = store.message { aside(message) }
                }
                .srLine([SR.accent, SR.Hue.daydream.onPage, SR.Hue.trips.onPage])
                .animation(.snappy, value: store.answered)
                .padding(.bottom, 32)
            }
            .accessibilityIdentifier("waiting-screen")
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: store.list) { _, _ in arrive(proxy) }
            .onChange(of: scenePhase) { _, phase in
                guard phase == .active else { return }
                arrive(proxy)
            }
            // Approve, pressed on a notification while this page was up: its
            // card may be newer than the list.
            .onChange(of: router.approvals) { _, _ in
                arrive(proxy)
                Task { await store.load(again: true) }
            }
            .onChange(of: router.keyTapped) { _, tapped in
                guard tapped != nil else { return }
                arrive(proxy)
                Task { await store.load(again: true) }
            }
            .onAppear {
                store.opened(page)
                arrive(proxy)
            }
        }
        .srGround(.quiet)
        .navigationTitle(WaitingWords.page)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .principal) { SRBarMark() } }
        .task {
            await store.load(again: true)
            if let target, store.holds(target) == false { gone = true }
            // The notes it draws are the Daydream page's own.
            if store.list?.items.contains(where: { $0.note != nil }) == true { await daydream.load() }
        }
        .srRefreshable {
            gone = false
            await store.refresh()
        }
        .onDisappear { store.closed(page) }
        .sheet(item: $filling) { one in
            KeyForm(ask: one.form, wanted: wanted(one)) { store.filled(one.item, $0) }
        }
        .commissionSheet()
    }

    // MARK: - The line

    @ViewBuilder
    private func section(_ heading: String, _ items: [WaitingItem]) -> some View {
        if !items.isEmpty {
            SRLineHeading(text: heading)
            ForEach(items) { item in
                row(item).id(item.id)
                if isOpen(item) {
                    SRLineRow(mark: nil) {
                        WaitingBody(item: item, draft: draft(item.id), note: note(item), fill: { filling = Filling(item: item, form: $0) },
                                    answered: { answer($0, to: item) })
                    }
                    .padding(.bottom, 14)
                    .transition(.opacity)
                }
            }
        }
    }

    private func row(_ item: WaitingItem) -> some View {
        let said = store.said[item.id], open = isOpen(item)
        let age = item.part == .now && said == nil ? WaitingWords.age(item.at.flatMap(parseTimestamp), now: Date()) : nil
        return Button { tap(item) } label: {
            SRStopRow(stop: SRStop(
                mark: said == nil ? .symbol(item.kind.symbol, item.kind.hue) : .ring(SR.good),
                title: WaitingWords.title(item, open: open), detail: said ?? item.line(open: open), figure: age, figureColour: SR.error,
                titleLines: open ? 6 : 2, detailLines: said != nil || open ? 6 : item.kind == .joined ? 3 : 2, later: item.part == .later && item.kind != .joined
            ))
        }
        .buttonStyle(.plain)
        // Not `disabled`, which would dim the words saying what happened.
        .allowsHitTesting(said == nil)
        .accessibilityElement(children: .combine)
        .accessibilityHint(said != nil ? "" : !item.opens ? "Opens it" : open ? "Closes it" : "Shows it, with the answers it takes")
        .accessibilityIdentifier("waiting-\(item.id)")
    }

    /// Another half dozen, under the last of them.
    private func moreIdeas(_ list: WaitingList) -> some View {
        Button {
            SRHaptic.tap()
            Task { await store.moreIdeas() }
        } label: {
            SRStopRow(stop: SRStop(mark: .ring(WaitingItem.Kind.idea.hue.onPage), title: store.findingIdeas ? "Finding more…" : "More ideas",
                                   detail: "\(list.moreIdeas) more, best first", later: true))
        }
        .buttonStyle(.plain)
        .disabled(store.findingIdeas)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("waiting-more-ideas")
    }

    /// A line beside the line: what the page could not do or find.
    private func aside(_ text: String) -> some View {
        Text(text)
            .font(SR.Text.secondary(14))
            .foregroundStyle(SR.inkMuted)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.leading, SRLine.words)
            .padding(.trailing, SRLine.trailing)
            .padding(.top, 14)
    }

    // MARK: - Opening

    private func isOpen(_ item: WaitingItem) -> Bool { open == item.id && store.said[item.id] == nil }

    private func draft(_ id: String) -> Binding<String> {
        Binding(get: { drafts[id] ?? "" }, set: { drafts[id] = $0 })
    }

    private func note(_ item: WaitingItem) -> DaydreamNote? {
        item.note.flatMap { id in daydream.notes.first { $0.id == id } }
    }

    private func tap(_ item: WaitingItem) {
        SRHaptic.tap()
        guard item.opens else {
            WaitingLinks(item: item).first?.follow(router)
            return
        }
        chosen = true
        withAnimation(.snappy) { open = open == item.id ? nil : item.id }
    }

    /// The list has come, or the app has come back: open the one there is a
    /// reason to, and finish what a notification was pressed for.
    private func arrive(_ proxy: ScrollViewProxy) {
        guard let list = store.list else { return }
        if !chosen, let first = target.flatMap({ id in list.items.first { $0.id == id }?.id }) ?? WaitingWords.firstOpen(list) {
            chosen = true
            open = first
            if first == target { proxy.scrollTo(first, anchor: .top) }
        }
        // "jkai needs a key", from a turn with no thread to open it in.
        for item in list.items {
            guard case .key(let ask)? = item.card, let tapped = router.keyTapped, tapped.requestId == ask.requestId else { continue }
            router.keyTapped = nil
            open = item.id
            proxy.scrollTo(item.id, anchor: .top)
            filling = Filling(item: item, form: ask)
        }
        // iOS refuses the prompt from behind another app.
        guard scenePhase == .active else { return }
        for item in list.items {
            guard case .approval(let card)? = item.card, router.approvals.take(card.confirmId) else { continue }
            open = item.id
            proxy.scrollTo(item.id, anchor: .top)
            Task { await store.approve(item, card, true) }
            return
        }
    }

    // MARK: - Answering

    /// The site first, then the chat: what it asks jkai is only true once the
    /// site has taken the answer.
    private func answer(_ answer: WaitingAnswer, to item: WaitingItem) {
        Task {
            if answer.op != WaitingAnswer.ask {
                guard await store.answer(item, answer, text: answer.text == nil ? nil : drafts[item.id]) else { return }
                drafts[item.id] = nil
            }
            guard let words = answer.ask else { return }
            if let thread = item.thread { router.ask(words, in: thread) } else { router.ask(words) }
        }
    }
}

// MARK: - What each one looks like

extension WaitingItem.Kind {
    var symbol: String {
        switch self {
        case .approval: return "hand.raised.fill"
        case .plan: return "list.bullet.clipboard.fill"
        case .question: return "questionmark"
        case .key: return "key.fill"
        case .cut: return "bolt.slash.fill"
        case .connection: return "cable.connector"
        case .flow: return "point.3.connected.trianglepath.dotted"
        case .build: return "hammer.fill"
        case .fix: return "stethoscope"
        case .note: return "sparkles"
        case .idea: return "lightbulb.fill"
        case .joined: return "link"
        case .other: return "tray.full.fill"
        }
    }

    var hue: SR.Hue {
        switch self {
        case .approval, .plan, .question, .cut, .other: return .chat
        case .key, .connection: return .alerts
        case .flow, .fix: return .flows
        case .build: return .tasks
        case .note, .joined: return .daydream
        case .idea: return .backlog
        }
    }
}

// MARK: - One, open

/// What there is to read before answering, and the answers. A stopped turn is
/// the chat's own card; a Daydream note is Daydream's; everything else is the
/// site's rows, a box when an answer needs words, and a button for each answer.
struct WaitingBody: View {
    let item: WaitingItem
    @Binding var draft: String
    let note: DaydreamNote?
    /// Opens the private form.
    let fill: (KeyAsk) -> Void
    let answered: (WaitingAnswer) -> Void
    @ObservedObject private var store = WaitingStore.shared
    @EnvironmentObject private var router: Router

    private var busy: String? { store.busy[item.id] }
    private var aside: WaitingStore.Aside? { store.asides[item.id] }
    /// The approval card has a place of its own for what went wrong.
    private var cardSaysIt: Bool { if case .approval? = item.card { return true } else { return false } }
    private var needsWords: Bool { draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let card = item.card {
                self.card(card)
            } else if let note {
                DaydreamNoteCard(note: note)
            } else {
                if !item.rows.isEmpty { ApprovalRows(rows: item.rows) }
                if let asks = item.answers.first(where: { $0.text != nil }) { box(asks.text ?? "") }
                if let form = item.form { enter(form) }
                if !item.answers.isEmpty { buttons }
                if item.writing || item.answers.contains(where: { $0.op == busy && $0.busy != nil }) { working }
            }
            if let aside, !cardSaysIt {
                Text(aside.text)
                    .font(SR.Text.secondary(14))
                    .foregroundStyle(aside.bad ? SR.error : SR.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("waiting-aside")
            }
            links
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: A stopped turn

    @ViewBuilder
    private func card(_ card: WaitingItem.Card) -> some View {
        switch card {
        case .approval(let gate):
            ApprovalCard(gate: gate, answering: busy != nil, trouble: aside?.text) { yes in Task { await store.approve(item, gate, yes) } }
        case .plan(let plan):
            PlanCard(plan: plan, answering: busy != nil) { decision, adjustment in
                Task { await store.decide(item, plan, decision, adjustment: adjustment) }
            }
        case .clarify(let gate):
            ClarifyCard(gate: gate, answering: busy != nil) { answers in Task { await store.tell(item, gate, answers) } }
        case .key(let ask):
            KeyAskCard(ask: ask, answering: busy != nil) { fill(ask) } reject: { Task { await store.refuse(item, ask) } }
        }
    }

    // MARK: Anything else

    private func box(_ prompt: String) -> some View {
        TextField(prompt, text: $draft, axis: .vertical)
            .font(SR.Text.body())
            .lineLimit(1...6)
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .srGlass(.paper, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .disabled(busy != nil)
            .accessibilityIdentifier("waiting-text")
    }

    /// Where a new password goes in. Never typed on this page, which jkai can
    /// be asked about.
    private func enter(_ form: KeyAsk) -> some View {
        Button {
            SRHaptic.tap()
            fill(form)
        } label: {
            SRAnswer(title: "Enter it here", icon: "key.fill", ink: SR.paper, fill: SR.accent)
        }
        .buttonStyle(SRPressStyle())
        .accessibilityHint("Opens a private form")
        .accessibilityIdentifier("waiting-form")
    }

    private var buttons: some View {
        SRFlowLayout(spacing: 10) { ForEach(item.answers) { button($0) } }
    }

    private func button(_ answer: WaitingAnswer) -> some View {
        let blocked = answer.text != nil && needsWords
        return Button {
            if answer.tone == .no { SRHaptic.select() } else { SRHaptic.tap() }
            answered(answer)
        } label: {
            SRAnswer(title: answer.label, icon: answer.faceId == true ? "faceid" : nil,
                     ink: answer.tone == .yes ? SR.paper : answer.tone == .no ? SR.error : SR.ink,
                     fill: answer.tone == .yes ? SR.accent : SR.surface, busy: busy == answer.op)
        }
        .buttonStyle(SRPressStyle())
        .disabled(busy != nil || blocked)
        .opacity(blocked || (busy != nil && busy != answer.op) ? 0.45 : 1)
        .accessibilityHint(answer.faceId == true ? "Asks for Face ID" : "")
        .accessibilityIdentifier("waiting-answer-\(answer.op)")
    }

    /// "jkai is writing the plan": it can be the best part of a minute.
    private var working: some View {
        HStack(spacing: 8) {
            if item.writing { ProgressView().controlSize(.small).tint(SR.accent) }
            Text(item.answers.first { $0.op == busy }?.busy.map { "\($0)…" } ?? "This page will have it when it’s done.")
                .font(SR.Text.secondary(14))
                .foregroundStyle(SR.inkMuted)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Elsewhere

    /// Its own page. The only thing there is to do for one with no answers, so
    /// there it is a button; otherwise a quiet word underneath.
    @ViewBuilder
    private var links: some View {
        let all = WaitingLinks(item: item)
        let only = item.answers.isEmpty && item.card == nil && item.form == nil && note == nil
        if !all.isEmpty {
            VStack(alignment: .leading, spacing: only ? 8 : 0) {
                ForEach(all.links) { link in
                    Button {
                        SRHaptic.tap()
                        link.follow(router)
                    } label: {
                        if only {
                            SRAnswer(title: link.label)
                        } else {
                            Text(link.label)
                                .font(SR.Text.label(13))
                                .foregroundStyle(SR.accentInk)
                                .frame(minHeight: SR.tapTarget, alignment: .leading)
                                .contentShape(Rectangle())
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("waiting-link-\(link.id)")
                }
            }
        }
    }
}

/// The pages that are about an item: its chat, its workflow, Daydream, and
/// anything the site names that is not in the app.
@MainActor
struct WaitingLinks {
    enum Place {
        case thread(String), flow(String, title: String), daydream, web(URL)
    }

    struct Link: Identifiable {
        let id: String
        let label: String
        let place: Place

        @MainActor
        func follow(_ router: Router) {
            switch place {
            case .thread(let id): router.openThread(id)
            case .flow(let slug, let title): router.openFlow(FlowRef(slug: slug, title: title))
            case .daydream: router.openDaydream()
            case .web(let url): UIApplication.shared.open(url)
            }
        }
    }

    let links: [Link]
    var first: Link? { links.first }
    var isEmpty: Bool { links.isEmpty }

    init(item: WaitingItem) {
        var all: [Link] = []
        if let web = item.link, let url = DeskLinks.resolve(web.url, origin: SiteClient.shared.origin) {
            all.append(Link(id: "web", label: web.label, place: .web(url)))
        }
        if let thread = item.thread { all.append(Link(id: "chat", label: "Open the chat", place: .thread(thread))) }
        if let flow = item.flow { all.append(Link(id: "flow", label: "Open the workflow", place: .flow(flow, title: item.title))) }
        if item.note != nil { all.append(Link(id: "daydream", label: "Open Daydream", place: .daydream)) }
        links = all
    }
}

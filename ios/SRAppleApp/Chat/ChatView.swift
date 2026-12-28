import SwiftUI
import PhotosUI

/// The Chat page: jkai on one side, the family's messages on the other, each
/// drawn as Home is (John, 2026-12-22: "an overhaul of the chat interface in a
/// way that adds value").
///
/// - jkai: a sentence about what is waiting for you, then one line — somewhere
///   to write, the questions today makes worth asking, and the day's threads,
///   with the ones running, waiting on you or newly answered marked on it.
///   Pinned and earlier threads are a tap away at its foot. A question from
///   the line opens a thread already asking it.
/// - Family (for everyone with the family boards): the same, with the family's
///   newest messages, the bat phone and the one-tap lines as its stops. The
///   side's label carries the unread count, so new family lines are not missed
///   from jkai's.
///
/// Why two sides: 2026-10-27, "jkai should have quick help buttons and
/// messaging separately". What each says is `ChatLine`'s; a search is of
/// jkai's whole archive and answers as stops too.
struct ThreadListScreen: View {
    @StateObject private var store = ThreadListStore()
    @EnvironmentObject private var router: Router
    @ObservedObject private var access = AccessStore.shared
    @ObservedObject private var family = FamilyMessagesStore.shared
    /// The rows' marks: a turn running, waiting on you, something new.
    @ObservedObject private var live = JkaiLive.shared
    @Environment(\.scenePhase) private var scenePhase
    @State private var renaming: Conversation?
    @State private var renameDraft = ""
    @State private var deleting: Conversation?
    /// Folds that are open. Not kept: the page opens on today every time.
    @State private var unfolded: Set<Fold> = []
    /// jkai's side or the family's. Not kept either: Chat opens on jkai.
    @State private var side: ChatSide = .jkai
    /// The question whose thread is being made.
    @State private var starting: String?
    /// The day has been read, or has had long enough: until then its
    /// questions keep their places rather than arriving under a thumb.
    @State private var settled = false

    // Read through `ChatDay.facts`; observed so the page redraws with them.
    @ObservedObject private var today = TodayStore.shared
    @ObservedObject private var tasks = FamilyTasksStore.shared
    @ObservedObject private var forecast = FamilyForecastStore.shared
    @ObservedObject private var corrections = JourneyCorrections.shared
    @ObservedObject private var trips = TripStore.shared
    @ObservedObject private var daydream = DaydreamStore.shared
    @ObservedObject private var flows = FlowAttentionStore.shared
    @ObservedObject private var needs = WaitingStore.shared
    @EnvironmentObject private var games: GamesStore

    /// Threads that are not on today's line.
    private enum Fold: String { case pinned, earlier }

    private var searching: Bool { !store.query.isEmpty }
    private var showsFamily: Bool { access.familyBoards && side == .family && !searching }

    var body: some View {
        List {
            if access.familyBoards && !searching {
                ChatSidePicker(side: $side, unread: family.unreadCount)
                    .padding(.horizontal, SR.gutter)
                    .padding(.vertical, 8)
                    .srInkRow(poster: 0)
            }
            if showsFamily {
                ChatFamilySide()
            } else {
                jkaiSide
            }
        }
        // Edge to edge: the line runs down the page's own margin, not a card's.
        .listStyle(.plain)
        // A row is as tall as what is in it, or the line would have gaps.
        .environment(\.defaultMinListRowHeight, 1)
        .srGround(.quiet, page: .chat)
        .navigationTitle("Chat")
        // Inline, not large. A large title renders BLANK on this OS with this
        // appearance proxy — the bar lays out at full height and paints no text.
        // Verified in CI screenshots; inline titles in the same build draw in
        // Inter Display correctly. A compact bar also gives a list more of the
        // screen, which on a phone is the thing actually being asked for.
        .navigationBarTitleDisplayMode(.inline)
        // Default placement: on iOS 26 that is the glass field the system puts
        // where the thumb is, rather than a drawer under the bar. A search is
        // of jkai's archive, so it brings that side forward.
        .searchable(text: $store.query, prompt: "Search jkai threads")
        .onChange(of: store.query) { _, query in
            store.search()
            if !query.isEmpty { side = .jkai }
        }
        .srRefreshable {
            if showsFamily {
                await family.load()
            } else {
                await store.load()
                await loadDay(fresh: true)
            }
        }
        .srTabBar()
        .task { if store.conversations.isEmpty { await store.load() } }
        .task { if access.familyBoards && !family.loaded { await family.load() } }
        // Home keeps the day fresh while it is in front; this is for Chat being
        // opened first, or come back to.
        .task(id: scenePhase == .background) { if scenePhase != .background { await loadDay() } }
        .task {
            try? await Task.sleep(for: .seconds(2.5))
            settled = true
        }
        // `.id(...)` is load-bearing: `ChatScreen` builds its `StateObject` in
        // `init`, and a `StateObject` is created once per VIEW IDENTITY. Pushing
        // a second thread onto the same destination without this keeps the
        // first thread's store — the screen would show the wrong transcript.
        // The old code was a sheet, where identity changed for free.
        .navigationDestination(for: Conversation.self) { thread in AIConsentGate { ChatScreen(conversation: thread).id(thread.id) } }
        .navigationDestination(for: ThreadReference.self) { thread in AIConsentGate { ChatScreen(conversation: .placeholder(id: thread.id)).id(thread.id) } }
        .navigationDestination(for: JkaiQuickStart.self) { start in AIConsentGate { ChatScreen(conversation: start.conversation, opening: start.prompt).id(start.conversation.id) } }
        // A question handed in by Siri, a Shortcut or the Home Screen's "Ask
        // jkai". It opens a NEW thread rather than the last one: a dictated
        // question has no context, and dropping it into whatever was last on
        // screen is how it ends up answered against the wrong conversation.
        .task(id: router.pendingQuestion) {
            guard router.pendingQuestion != nil, router.chat.isEmpty else { return }
            if let fresh = await store.create() { router.chat.append(fresh) }
        }
        // Files shared in from another app get a new thread for the same
        // reason: they arrive with no context, and the last thread on screen is
        // not where "what is this?" should be asked.
        .task(id: router.pendingFiles) {
            guard !router.pendingFiles.isEmpty, router.chat.isEmpty else { return }
            if let fresh = await store.create() { router.chat.append(fresh) }
        }
        .alert("Rename thread", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Title", text: $renameDraft)
            Button("Cancel", role: .cancel) { renaming = nil }
            Button("Save") {
                if let target = renaming { Task { await store.rename(target, to: renameDraft) } }
                renaming = nil
            }
        }
        .confirmationDialog(
            "Delete this thread?",
            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                if let target = deleting { Task { await store.delete(target) } }
                deleting = nil
            }
            Button("Cancel", role: .cancel) { deleting = nil }
        } message: {
            Text("The whole conversation goes, on the website too. This cannot be undone.")
        }
        .overlay(alignment: .bottom) {
            if let message = store.message, !showsFamily { SRBanner(text: message).padding(.bottom, 4) }
        }
    }

    private func loadDay(fresh: Bool = false) async {
        defer { settled = true }
        let lately = HomeFacts.read.map { Date().timeIntervalSince($0) < 300 } ?? false
        guard fresh || !lately else { return }
        await TodayStore.shared.load(fresh: fresh)
        await HomeFacts.loadBoards()
    }

    // MARK: - jkai's line

    /// Everything on it, top to bottom.
    private enum Row: Identifiable {
        case waiting(HomeBriefing.Waiting)
        case write
        case ask(ChatAsk)
        case heading(String, earlier: Bool)
        case thread(Conversation, earlier: Bool)
        case fold(Fold, count: String)
        /// Nothing where threads would be, and why.
        case nothing(String, String?)
        case loading

        var id: String {
            switch self {
            case .waiting: return "waiting"
            case .write: return "write"
            case .ask(let ask): return "ask-\(ask.id)"
            case .heading(let title, _): return "heading-\(title)"
            case .thread(let conversation, _): return conversation.id
            case .fold(let fold, _): return "fold-\(fold.rawValue)"
            case .nothing: return "nothing"
            case .loading: return "loading"
            }
        }

        /// Not today's: the line runs on to it dotted.
        var earlier: Bool {
            switch self {
            case .heading(_, let earlier), .thread(_, let earlier): return earlier
            case .fold: return true
            default: return false
            }
        }

        /// Which of the page's sections it is in: what you might ask, today's
        /// threads, and the rest.
        var section: Int {
            switch self {
            case .waiting, .write, .ask: return 0
            case .heading(_, let earlier), .thread(_, let earlier): return earlier ? 2 : 1
            case .nothing, .loading: return 1
            case .fold: return 2
            }
        }
    }

    @ViewBuilder
    private var jkaiSide: some View {
        let facts = ChatDay.facts(games: games)
        let rows = searching ? found : line(facts)
        let spans = LineSpan.run(later: rows.map(\.earlier))
        if !searching {
            SRLead(sentence: ChatLine.sentence(facts, name: ChatDay.name, live: marked), identifier: "chat-sentence")
                .padding(.horizontal, 24)
                .padding(.top, 8)
                .padding(.bottom, 16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .srInkRow(poster: 0)
        }
        ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
            draw(row, span: spans[index]).srInkRow(poster: row.section)
        }
        if store.loading && !store.conversations.isEmpty {
            ProgressView().tint(SR.accent)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .srInkRow(poster: 2)
        }
    }

    private func line(_ facts: HomeBriefing.Facts) -> [Row] {
        // Until the day has been read, the ones that are always worth asking.
        let asks = settled || HomeFacts.read != nil ? ChatLine.asks(facts) : Array(ChatLine.always(facts).prefix(ChatLine.askLimit))
        // What jkai needs from you is before what you might ask of it.
        var rows: [Row] = needs.summary.map { [.waiting($0)] } ?? []
        rows += [.write] + asks.map(Row.ask)
        guard !store.conversations.isEmpty else {
            rows.append(store.loading ? .loading : .nothing("No threads yet", "What you ask appears here, with whatever came in over WhatsApp"))
            return rows
        }
        let now = Date()
        let moved = store.conversations.filter { $0.isListable(now: now) }.sorted {
            ($0.movedAt ?? .distantPast) > ($1.movedAt ?? .distantPast)
        }
        let day = ChatLine.ordered(moved.filter { ChatLine.onTheLine($0.movedAt, state: state($0), now: now) }, state: state)
        rows.append(.heading("Today’s threads", earlier: false))
        rows += day.isEmpty ? [.nothing("Nothing yet today", nil)] : day.map { .thread($0, earlier: false) }

        let shown = Set(day.map(\.id))
        let pinned = store.pinned.filter { !shown.contains($0.id) }
        if !pinned.isEmpty {
            rows.append(.fold(.pinned, count: "\(pinned.count)"))
            if unfolded.contains(.pinned) { rows += pinned.map { .thread($0, earlier: true) } }
        }
        let groups = ThreadSections.group(store.unpinned.filter { !shown.contains($0.id) }, now: now)
        if !groups.isEmpty {
            rows.append(.fold(.earlier, count: "\(groups.reduce(0) { $0 + $1.threads.count })\(store.hasMore ? "+" : "")"))
            if unfolded.contains(.earlier) {
                for group in groups {
                    rows.append(.heading(group.title, earlier: true))
                    rows += group.threads.map { .thread($0, earlier: true) }
                }
            }
        }
        return rows
    }

    /// A search answers in relevance order, which dates would scramble: one
    /// run, pinned or not.
    private var found: [Row] {
        guard !store.conversations.isEmpty else {
            return [store.loading ? .loading : .nothing("Nothing matches that", "Try a word from the conversation itself")]
        }
        return [.heading("Results", earlier: false)] + store.conversations.map { .thread($0, earlier: false) }
    }

    @ViewBuilder
    private func draw(_ row: Row, span: LineSpan) -> some View {
        switch row {
        case .waiting(let what):
            Button {
                SRHaptic.tap()
                router.push(WaitingRef(), on: .chat)
            } label: {
                SRStopRow(stop: SRStop(mark: .symbol("hand.raised.fill", .move), title: what.title, detail: what.detail,
                                       figure: what.figure ?? (what.holding ? "Now" : nil), figureColour: what.holding ? SR.error : SR.ink,
                                       titleLines: 2, detailLines: 2), span: span, ramp: ChatInk.page)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityHint("Opens everything that needs an answer from you")
            .accessibilityIdentifier("chat-waiting")
        case .write:
            Button(action: startThread) {
                ChatOpenRow(title: "Ask jkai anything", icon: "sparkle", hue: .chat, span: span, ramp: ChatInk.page)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("New thread")
            .accessibilityHint("Starts a new jkai thread")
            .accessibilityIdentifier("thread-new")
        case .ask(let ask):
            question(ask, span: span)
        case .heading(let title, _):
            SRLineHeading(text: title, span: span, ramp: ChatInk.page)
        case .thread(let conversation, _):
            thread(conversation, span: span)
        case .fold(let fold, let count):
            folded(fold, count: count, span: span)
        case .nothing(let title, let detail):
            SRStopRow(stop: SRStop(mark: .ring(SR.inkGhost), title: title, detail: detail, detailLines: 3), span: span, ramp: ChatInk.page)
                .accessibilityElement(children: .combine)
        case .loading:
            SRLineRow(mark: .ring(SR.inkGhost), span: span, ramp: ChatInk.page) {
                ProgressView().tint(SR.accent)
                Spacer(minLength: 0)
            }
        }
    }

    /// One tap asks it, in a thread of its own: the question is on screen, in
    /// the words that are sent, so there is nothing to check first.
    private func question(_ ask: ChatAsk, span: LineSpan) -> some View {
        let known = settled || HomeFacts.read != nil
        return Button {
            start(ask)
        } label: {
            SRStopRow(stop: ask.stop(asking: starting == ask.id), span: span, ramp: ChatInk.page)
                .redacted(reason: known ? [] : .placeholder)
        }
        .buttonStyle(.plain)
        .disabled(starting != nil || !known)
        .accessibilityLabel([ask.label, ask.why].compactMap { $0 }.joined(separator: ". "))
        .accessibilityHint("Starts a new jkai thread asking this")
        .accessibilityIdentifier("thread-help-\(ask.id)")
    }

    private func folded(_ fold: Fold, count: String, span: LineSpan) -> some View {
        let open = unfolded.contains(fold)
        let title = fold == .pinned ? "Pinned" : "Earlier"
        return Button {
            SRHaptic.select()
            withAnimation(.snappy) { if open { unfolded.remove(fold) } else { unfolded.insert(fold) } }
        } label: {
            ChatFoldRow(title: title, count: count, open: open, span: span, ramp: ChatInk.page)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title) threads, \(count)")
        .accessibilityHint(open ? "Folds them away" : "Shows them")
        .accessibilityIdentifier("thread-\(fold.rawValue)")
    }

    /// A button that pushes, not a `NavigationLink`: in a row of a list that
    /// draws a chevron beside the time.
    private func thread(_ conversation: Conversation, span: LineSpan) -> some View {
        let state = state(conversation)
        return Button {
            SRHaptic.tap()
            router.chat.append(conversation)
        } label: {
            SRStopRow(stop: conversation.stop(state: state), span: span, ramp: ChatInk.page)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(conversation.spoken(state: state))
        .accessibilityIdentifier("thread-\(conversation.id)")
        // Infinite scroll rather than an "Older threads" button: a button at
        // the end of a list is a control you have to find; the list simply
        // continuing is what every other iPhone list does.
        .onAppear {
            if conversation.id == store.unpinned.last?.id { Task { await store.loadMore() } }
        }
        // Leading swipe is the reversible one. Nothing destructive lives on a
        // swipe: a thread deleted by a thumb on the train is gone from the
        // website too, so that costs a long press and a confirmation.
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button {
                SRHaptic.select()
                Task { await store.togglePin(conversation) }
            } label: {
                Label(conversation.pinned ? "Unpin" : "Pin", systemImage: conversation.pinned ? "pin.slash" : "pin")
            }
            .tint(SR.accent)
        }
        .contextMenu {
            Button {
                renameDraft = conversation.displayTitle
                renaming = conversation
            } label: { Label("Rename", systemImage: "pencil") }
            Button {
                Task { await store.togglePin(conversation) }
            } label: { Label(conversation.pinned ? "Unpin" : "Pin", systemImage: "pin") }
            // This thread on the desk, not the desk's front page.
            Link(destination: SiteClient.shared.webURL(ChatLink.webPath(conversation.id))) {
                Label("Open jkai on the web", systemImage: "safari")
            }
            Divider()
            Button(role: .destructive) { deleting = conversation } label: {
                Label("Delete", systemImage: "trash")
            }
        }
    }

    // MARK: - What a thread is doing

    private func state(_ conversation: Conversation) -> ChatLine.State? { live.mark(for: conversation.id)?.state }

    /// The threads with something to say for themselves, for the sentence.
    private var marked: ChatLine.Live {
        var out = ChatLine.Live()
        for conversation in store.conversations {
            let title = Conversation.clip(conversation.displayTitle, max: 40)
            switch state(conversation) {
            case .waiting: out.waiting.append(title)
            case .reply: out.replies.append(title)
            case .running: out.running.append(title)
            case nil: break
            }
        }
        return out
    }

    // MARK: - Starting one

    /// Declared `-> Void` on purpose, and not written inline.
    ///
    /// A closure whose whole body is `Task { … }` INFERS its return type as
    /// `Task<(), Never>`, and coercing that into the `() -> Void` of an action
    /// tuple crashed swift-frontend outright — a stack dump, not a diagnostic,
    /// so the build failed with no file or line in the message. A function
    /// with a written return type never enters that inference.
    ///
    /// `swiftc -parse` cannot see this. It is a type-checker crash, and
    /// parsing resolves no types at all — which is the honest limit of the
    /// pre-flight check and the reason the macOS job is the real gate.
    private func startThread() {
        SRHaptic.tap()
        Task {
            if let fresh = await store.create() { router.chat.append(fresh) }
        }
    }

    /// A new thread that opens already asking.
    private func start(_ ask: ChatAsk) {
        guard starting == nil else { return }
        SRHaptic.tap()
        starting = ask.id
        Task {
            if let fresh = await store.create() {
                router.chat.append(JkaiQuickStart(conversation: fresh, prompt: ask.prompt))
            }
            starting = nil
        }
    }
}

/// The two sides of the Chat page.
enum ChatSide: String, Hashable {
    case jkai, family
}

/// jkai | Family, at the top of the Chat page: a segmented control drawn by
/// hand so the Family side can carry its unread count, and so each side has
/// an identifier the UI tests can tap.
struct ChatSidePicker: View {
    @Binding var side: ChatSide
    let unread: Int

    var body: some View {
        HStack(spacing: 4) {
            segment(.jkai, title: "jkai", icon: "sparkle", badge: 0)
            segment(.family, title: "Family", icon: "person.2.wave.2", badge: unread)
        }
        .padding(4)
        .srGlass(.paper, in: Capsule())
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("threads-sides")
    }

    private func segment(_ value: ChatSide, title: String, icon: String, badge: Int) -> some View {
        let selected = side == value
        return Button {
            SRHaptic.select()
            withAnimation(.snappy) { side = value }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .semibold))
                    .accessibilityHidden(true)
                Text(title)
                    .font(SR.Text.bodyMedium(15))
                    .lineLimit(1)
                if badge > 0 {
                    Text("\(badge)")
                        .font(SR.Text.label(11))
                        .foregroundStyle(selected ? SR.accentDeep : SR.paper)
                        .padding(.horizontal, 6)
                        .frame(minWidth: 20, minHeight: 20)
                        .background(Capsule().fill(selected ? SR.paper : SR.accentDeep))
                }
            }
            .foregroundStyle(selected ? SR.paper : SR.ink)
            .frame(maxWidth: .infinity, minHeight: 40)
            .background(Capsule().fill(selected ? SR.accentDeep : Color.clear))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(badge > 0 ? "\(title), \(badge) new" : title)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("threads-side-\(value.rawValue)")
    }
}

/// What a question on the line pushes: the thread it made, and what it asks.
struct JkaiQuickStart: Hashable {
    let conversation: Conversation
    let prompt: String
}

/// One conversation.
///
/// Pushed, not presented as a sheet. A sheet cannot be swiped back from its
/// left edge, so the only way out was a bar button — and a modal over a tab bar
/// is what an iPhone uses for a task you finish and dismiss, not for a place you
/// go. Reading a thread is a place.
struct ChatScreen: View {
    let conversation: Conversation
    /// A question to ask as soon as the thread is open: a quick help from the
    /// Chat page (`JkaiQuickHelp`). Asked once, and only into an empty thread.
    let opening: String?
    @State private var openingAsked = false
    @StateObject private var store: ChatStore
    @EnvironmentObject private var router: Router
    @State private var draft = ""
    /// What a seeded draft is about ("Ask jkai" on a capture, note, trip day
    /// or health day): sent with the next message from the composer, once.
    @State private var draftRefs: [TurnRef] = []
    @State private var atBottom = true
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var choosingPhotos = false
    @State private var choosingFiles = false
    @State private var takingPhoto = false
    @State private var showingModel = false
    /// A member's thread runs on what the site chose (the model route answers
    /// `locked`), takes no voice notes (the upload lane refuses audio) and
    /// attaches images, PDFs, documents and text only. The owner's is as it was.
    @ObservedObject private var access = AccessStore.shared
    @StateObject private var recorder = VoiceRecorder()
    /// Whether a thumb is still on the mic. Plain state, read by the async
    /// start: a release that lands before the recorder is up must still stop it.
    @State private var holdingMic = false
    @State private var composerFocused = false
    /// Sends so far: how the box knows its words have gone (`ComposerField`).
    @State private var sends = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject private var speech = SpeechOut.shared
    /// The server's Today, whose asks seed an empty thread when it has one.
    @ObservedObject private var serverToday = ServerToday.shared
    @ObservedObject private var live = JkaiLive.shared
    /// For the day an empty thread's questions are about.
    @EnvironmentObject private var games: GamesStore
    /// The desk drawer, and the turn it opened on (nil: the one being read).
    @State private var deskOpen = false
    @State private var deskFocus: String?
    @State private var deskVisibility = DeskVisibility()
    /// The private form, while it is up.
    @State private var keyForm: KeyAsk?

    init(conversation: Conversation, opening: String? = nil) {
        self.conversation = conversation
        self.opening = opening
        _store = StateObject(wrappedValue: ChatStore(conversationId: conversation.id))
    }

    private var bottomAnchor: String { "sr-transcript-foot" }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if store.hasOlder {
                        Button {
                            Task { await store.loadOlder() }
                        } label: {
                            Text(store.loading ? "Loading…" : "Earlier turns")
                                .font(SR.Text.title(14))
                                .foregroundStyle(SR.accent)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                        }
                        .buttonStyle(.plain)
                        .disabled(store.loading)
                    }

                    transcript

                    if showsStarters {
                        ChatStarters(asks: ChatStarters.asks(server: serverToday.asks, day: ChatLine.asks(ChatDay.facts(games: games)))) { ask in
                            atBottom = true
                            Task { await store.send(ask.prompt) }
                        }
                    }

                    // A zero-height anchor at the foot, so "scroll to the
                    // bottom" means the bottom of the transcript and not the
                    // top of the last bubble. Scrolling to `messages.last`
                    // parks a long answer's first line at the bottom of the
                    // screen with the rest of it below the fold, which reads as
                    // the app having stopped.
                    Color.clear.frame(height: 1).id(bottomAnchor)
                }
                .padding(.top, 8)
                .padding(.bottom, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .srGround(.quiet)
            .scrollDismissesKeyboard(.interactively)
            .srKeyForm($keyForm, store: store)
            // A swipe in from the RIGHT edge opens the desk. The left edge is
            // the system's swipe-back and stays that way.
            .overlay(alignment: .trailing) {
                Color.clear
                    .frame(width: 14)
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 10).onEnded { value in
                        if value.translation.width < -30 && abs(value.translation.width) > abs(value.translation.height) {
                            openDesk(at: nil)
                        }
                    })
                    .accessibilityHidden(true)
            }
            // Dragging up means "I am reading something", and an answer that
            // keeps arriving must not snatch the view back. `atBottom` goes
            // false on any drag and true again when the reader sends, taps the
            // jump pill, or opens the thread.
            .simultaneousGesture(DragGesture().onChanged { value in
                if value.translation.height > 6 { atBottom = false }
            })
            // The stream appends CHARACTERS to the last bubble, not messages to
            // the array, so following `messages.count` follows nothing once the
            // answer has started. `streamTick` moves on every frame.
            .onChange(of: store.streamTick) { _, _ in follow(proxy) }
            .onChange(of: store.messages.count) { _, _ in follow(proxy, animated: true) }
            .onChange(of: composerFocused) { _, focused in if focused { follow(proxy, animated: true) } }
            // A question with buttons gets the room the keyboard had, unless
            // somebody is typing. One longer than the screen starts at its top,
            // because it is read before it is answered; one that fits is shown
            // whole, as the foot of the thread is as far as this can scroll.
            .task(id: Asked(kind: asking, card: store.cardId)) {
                guard let asking else { return }
                if draft.isEmpty { composerFocused = false }
                try? await Task.sleep(for: .milliseconds(400))
                guard !Task.isCancelled, atBottom else { return }
                // A key's card is short, and the private form closes over it.
                // On iOS 26.4 that left the thread laying itself out for ever,
                // one time in three, if this had scrolled to the card itself.
                if asking == .key { return follow(proxy, animated: true) }
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) { proxy.scrollTo(asking, anchor: .top) }
            }
            .task {
                if let question = router.pendingQuestion {
                    // Seeded, not sent. See AskJkaiIntent for why.
                    draft = question
                    draftRefs = router.pendingRefs
                    router.pendingQuestion = nil
                    router.pendingRefs = []
                    composerFocused = true
                }
                // Files handed in from another app's Share sheet ("Open in").
                if !router.pendingFiles.isEmpty {
                    let urls = router.pendingFiles
                    router.pendingFiles = []
                    for url in urls { attachFile(url) }
                }
                store.pressed = router.approvals.pressed()
                await store.load()
                // A turn running on this thread — started here before the app
                // went away, or on the web, or on another phone: join it. (If
                // the server has let it go, the reload above already shows
                // what it saved.)
                await store.rejoin()
                proxy.scrollTo(bottomAnchor, anchor: .bottom)
                // Unstructured, like a starter prompt's send: leaving the
                // screen must not cancel the question on its way.
                if let opening, !openingAsked, store.messages.isEmpty {
                    openingAsked = true
                    atBottom = true
                    Task { await store.send(opening, pressed: true) }
                }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { composer }
        .overlay(alignment: .bottom) {
            if !atBottom && store.sending {
                Button {
                    SRHaptic.tap()
                    atBottom = true
                } label: {
                    Label("Latest", systemImage: "arrow.down")
                        .font(SR.Text.label())
                        .tracking(1.1)
                        .foregroundStyle(SR.ink)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .srGlass(.paper, in: Capsule(), interactive: true)
                }
                .buttonStyle(.plain)
                .padding(.bottom, 84)
                .transition(.opacity)
            }
        }
        .overlay {
            DeskDrawer(isOpen: $deskOpen) {
                DeskView(turns: deskTurns, focus: deskFocus, live: store.liveMessageId) { closeDesk() }
                    .environment(\.deskActions, DeskActions(
                        ask: { text in askFromDesk(text) },
                        open: { href in
                            if let url = DeskLinks.resolve(href, origin: SiteClient.shared.origin) { openURL(url) }
                        },
                        // The owner's phone only; a 403 takes it away.
                        redTeam: AccessStore.ownerSite && !live.redTeamRefused
                            ? { id in await store.redTeam(messageId: id) } : nil
                    ))
            }
        }
        .navigationTitle(store.title ?? conversation.displayTitle)
        .navigationBarTitleDisplayMode(.inline)
        // A thread is the composer's screen. The tab bar under it was a second
        // floating bar competing for the thumb.
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    SRHaptic.tap()
                    if deskOpen { closeDesk() } else { openDesk(at: nil) }
                } label: {
                    Image(systemName: "sidebar.right")
                }
                .accessibilityLabel("Desk")
                .accessibilityIdentifier("chat-desk")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    if access.current.owner {
                        Button {
                            showingModel = true
                        } label: { Label("Model & thinking", systemImage: "cpu") }
                    }
                    Link(destination: SiteClient.shared.webURL(ChatLink.webPath(conversation.id))) {
                        Label("Open jkai on the web", systemImage: "safari")
                    }
                    Button {
                        Task { await store.load() }
                    } label: { Label("Reload", systemImage: "arrow.clockwise") }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .accessibilityLabel("Thread actions")
            }
        }
        .sheet(isPresented: $showingModel) {
            ThreadModelSheet(conversationId: conversation.id)
        }
        // Handoff: the same thread, open on the desk. `isEligibleForHandoff`
        // is what puts it on the Mac's dock, and the web URL is what the Mac
        // opens — there is no Mac app to hand off to. `/jkai?c=<id>` is THIS
        // thread; plain `/jkai` opened the desk on whatever it showed last.
        .userActivity("com.strangeramblings.com.appleapp.thread") { activity in
            activity.title = store.title ?? conversation.displayTitle
            activity.webpageURL = SiteClient.shared.webURL(ChatLink.webPath(conversation.id))
            activity.userInfo = ["conversationId": conversation.id]
            activity.isEligibleForHandoff = true
            activity.isEligibleForSearch = true
        }
        // Dropping the stream on disappear is SHEET-shaped thinking. In a
        // navigation stack this also fires when the reader switches tabs, so a
        // turn in flight lost its connection the moment you glanced at Today.
        // The turn itself keeps running server-side — that part was always
        // true — but the transcript stopped filling in and only a reload
        // recovered it. So: drop the socket to save the battery, and pick the
        // same job up from its last sequence number on the way back.
        .onDisappear {
            store.stop()
            store.stopPresence()
            JkaiLive.shared.closed(store)
            speech.stop()
        }
        .onAppear {
            store.resume()
            JkaiLive.shared.opened(store)
            if scenePhase == .active { store.startPresence() }
        }
        // Back from the background: the socket did not survive the trip, and
        // the reconnect picks up from the last frame handled — and a turn
        // started elsewhere meanwhile is joined. Presence stops the moment the
        // app leaves, so the server knows the phone is pocketed.
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active:
                store.pressed = router.approvals.pressed()
                store.resume()
                store.startPresence()
                Task { await store.rejoin() }
                answerIfPressed()
            case .background:
                store.stopPresence()
            default:
                break
            }
        }
        // Approve, pressed on this thread's notification: whichever comes last,
        // the card or the press.
        .onChange(of: store.approval) { _, _ in answerIfPressed() }
        .onChange(of: router.approvals) { _, _ in answerIfPressed() }
        // An empty thread's questions come from the server's Today when it has
        // one, and from the day the app knows.
        .task(id: showsStarters) {
            guard showsStarters else { return }
            await serverToday.load()
            if HomeFacts.read == nil { await HomeFacts.loadBoards() }
        }
    }

    // MARK: - The transcript

    /// The conversation on its rail (`ChatLine.rail`), then whatever hangs off
    /// its last turn: one running on another device, or a card that needs you.
    @ViewBuilder
    private var transcript: some View {
        let messages = store.messages, liveId = store.liveMessageId
        let cards = waiting
        let turns = messages.map { $0.turn(live: $0.id == liveId) }
        let rail = ChatLine.rail(turns, after: cards.count)
        let headed = ChatLine.headed(turns, today: Calendar.current.startOfDay(for: Date()))
        let newest = newestAnswer
        let pages = ChatDay.pages

        ForEach(Array(messages.enumerated()), id: \.element.id) { index, message in
            let previous = index > 0 ? messages[index - 1] : nil
            let spans = rail.turns[index]
            VStack(alignment: .leading, spacing: 0) {
                // Something new starts here: a gap, and its day when that is
                // not the one above.
                if headed[index], let day = turns[index].day {
                    dayHeading(FamilyMessageTools.dayTitle(day, now: Date()))
                } else if index > 0, spans.first?.above == LineSpan.Length.none {
                    Color.clear.frame(height: 14)
                }
                ChatBubble(
                    message: message,
                    spans: spans,
                    activity: message.id == liveId ? store.activity : nil,
                    unasked: previous.map { !$0.isUser } ?? true,
                    next: message.id == liveId ? [] : message.next(newest: message.id == newest, pages: pages),
                    act: { act($0, at: message.id) },
                    speaking: speech.speakingId == message.id
                )
            }
            .id(message.id)
            .onAppear { deskVisibility.onScreen.insert(message.id) }
            .onDisappear { deskVisibility.onScreen.remove(message.id) }
        }

        ForEach(Array(cards.enumerated()), id: \.element) { index, card in
            ChatRailRow(mark: card == .elsewhere || card == .working ? .working : .waiting, span: rail.after[index]) { draw(card) }
                .id(card)
        }
    }

    /// What hangs off the last turn.
    private enum Waiting: Hashable { case working, elsewhere, blocked, plan, clarify, approval, key }

    /// The question on the page. A second approval after the first is another
    /// question, though its card stands in the same place.
    private struct Asked: Equatable {
        let kind: Waiting?
        let card: String?
    }

    private var waiting: [Waiting] {
        var out: [Waiting] = []
        // Normally the live answer's own first row; on its own only when the
        // answer it belongs to is not on screen yet.
        if !store.activity.isEmpty && store.liveMessageId == nil { out.append(.working) }
        if store.elsewhere != nil { out.append(.elsewhere) }
        if store.blocked != nil { out.append(.blocked) }
        if store.plan != nil { out.append(.plan) }
        if store.clarify != nil { out.append(.clarify) }
        if store.approval != nil { out.append(.approval) }
        if store.keyAsk != nil { out.append(.key) }
        return out
    }

    /// The one with buttons to press, if one is up.
    private var asking: Waiting? { waiting.last { $0 == .plan || $0 == .clarify || $0 == .approval || $0 == .key } }

    @ViewBuilder
    private func draw(_ card: Waiting) -> some View {
        switch card {
        case .working:
            TurnActivityPanel(activity: store.activity)
        case .elsewhere:
            if let elsewhere = store.elsewhere { ElsewhereTurnLine(turn: elsewhere) }
        case .blocked:
            if let blocked = store.blocked { BlockedTurnCard(blocked: blocked, conversationId: conversation.id) }
        case .plan:
            if let plan = store.plan {
                PlanCard(plan: plan, answering: store.answering) { decision, adjustment in
                    atBottom = true
                    Task { await store.answerPlan(decision, adjustment: adjustment) }
                }
                // One question can take another's place in a single step, and
                // what was typed for the first is not an answer to the second.
                .id(plan.planId)
            }
        case .clarify:
            if let clarify = store.clarify {
                ClarifyCard(gate: clarify, answering: store.answering) { answers in
                    atBottom = true
                    Task { await store.answerClarify(answers) }
                }
                .id(clarify.clarifyId)
            }
        case .approval:
            if let approval = store.approval {
                ApprovalCard(gate: approval, answering: store.answering) { yes in
                    atBottom = true
                    Task { await store.answerApproval(yes) }
                }
                .id(approval.confirmId)
            }
        case .key:
            if let ask = store.keyAsk {
                KeyAskCard(ask: ask, answering: store.answering) {
                    keyForm = ask
                } reject: {
                    atBottom = true
                    Task { await store.rejectKey() }
                }
                .id(ask)
            }
        }
    }

    /// Approve was pressed on this card's notification: ask for Face ID now
    /// that the card is up. Not before the app is — iOS refuses the prompt.
    private func answerIfPressed() {
        guard scenePhase == .active else { return }
        if let approval = store.approval, router.approvals.take(approval.confirmId) {
            atBottom = true
            Task { await store.answerApproval(true) }
        } else if let card = router.approvals.pressed() {
            // The turn is waiting on several, and another one is up.
            Task { await store.bringUp(card) }
        }
    }

    /// The answer a follow-up would be about: the last thing in the thread,
    /// with nothing running and nothing else waiting on you.
    private var newestAnswer: String? {
        guard !store.sending, waiting.isEmpty, let last = store.messages.last, !last.isUser else { return nil }
        return last.id
    }

    /// "Yesterday", "Mon 30 Nov": the first piece of a day says which it was.
    private func dayHeading(_ day: String) -> some View {
        Text(day)
            .font(SR.Text.label(13))
            .foregroundStyle(SR.inkMuted)
            .padding(.leading, ChatRailRow<EmptyView>.words)
            .padding(.top, 20)
            .padding(.bottom, 4)
            .accessibilityAddTraits(.isHeader)
    }

    /// A tap under an answer. What it says is what is sent; anything longer
    /// than its label goes in the box to be read first.
    private func act(_ tap: ChatNext, at id: String) {
        switch tap.act {
        case .send(let text):
            guard !store.sending else { return }
            atBottom = true
            Task { await store.send(text, pressed: true) }
        case .compose(let text):
            askFromDesk(text)
        case .page(let page):
            ChatDay.open(page, router)
        case .link(let href):
            if let url = DeskLinks.resolve(href, origin: SiteClient.shared.origin) { openURL(url) }
        case .desk:
            openDesk(at: id)
        }
    }

    // MARK: - The desk

    /// The thread as the desk sees it.
    private var deskTurns: [DeskTurn] {
        store.messages.map { DeskTurn(id: $0.id, isAssistant: !$0.isUser, page: $0.panel) }
    }

    /// Open the drawer at `id`, or — from the toolbar or the edge — at the
    /// answer being read: the newest one on screen when following the foot of
    /// the thread, the topmost one when scrolled back into it.
    private func openDesk(at id: String?) {
        composerFocused = false
        deskFocus = id ?? readingTurn
        withAnimation(reduceMotion ? .easeOut(duration: 0.15) : .snappy(duration: 0.3)) { deskOpen = true }
    }

    private var readingTurn: String? {
        let visible = store.messages.filter { !$0.isUser && deskVisibility.onScreen.contains($0.id) }
        return atBottom ? visible.last?.id : visible.first?.id
    }

    private func closeDesk() {
        withAnimation(reduceMotion ? .easeOut(duration: 0.15) : .snappy(duration: 0.28)) { deskOpen = false }
    }

    /// A desk button's prompt goes into the composer, NOT to the model: the
    /// reader sees it, can change it, and sends it themselves.
    private func askFromDesk(_ text: String) {
        draft = text
        closeDesk()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { composerFocused = true }
    }

    private func follow(_ proxy: ScrollViewProxy, animated: Bool = false) {
        guard atBottom else { return }
        // A transcript that animates itself downward thirty times a second is
        // motion, and a reader who has asked for less of it has asked about
        // exactly this. The view still follows; it just arrives.
        if animated && !reduceMotion {
            withAnimation(.easeOut(duration: 0.18)) { proxy.scrollTo(bottomAnchor, anchor: .bottom) }
        } else {
            proxy.scrollTo(bottomAnchor, anchor: .bottom)
        }
    }

    /// The composer, pinned above the keyboard by the safe area rather than
    /// stacked under the scroll view.
    ///
    /// In a `VStack` the composer is laid out once and the keyboard pushes the
    /// whole screen, which on a short phone pushes the navigation bar off the
    /// top. `safeAreaInset` is the arrangement iOS itself uses: the scroll view
    /// keeps its full height and simply insets its content, so the last turn
    /// stays visible with the keyboard up.
    private var composer: some View {
        pickers(VStack(spacing: 8) {
            // The banner sits INSIDE the composer's stack rather than as an
            // overlay pushed up by a guessed 70 points. The composer grows with
            // the draft — one to six lines — and with the reader's text size, so
            // any fixed offset is wrong for most of its range.
            if let message = store.message {
                SRBanner(text: message, tone: SR.error)
            }
            // A send that did not get through. The same request again, so
            // one that DID reach the site is answered rather than repeated.
            if store.failedSend != nil && !store.sending {
                Button {
                    SRHaptic.tap()
                    atBottom = true
                    Task { await store.retryFailedSend() }
                } label: {
                    SRButtonLabel(title: "Try again", icon: "arrow.clockwise")
                }
                .srButton()
                .accessibilityIdentifier("chat-retry-send")
            }
            if !store.pending.isEmpty {
                PendingAttachmentStrip(items: store.pending) { store.removePending($0) }
            }
            // A floating glass capsule, the shape iOS 26 gives every composer:
            // the transcript runs on underneath it, and nothing hard-edged
            // separates the two.
            SRGlassGroup(spacing: 10) {
                HStack(alignment: .bottom, spacing: 10) {
                    attachMenu

                    if recorder.recording {
                        recordingPill
                    } else if store.transcribing {
                        transcribingPill
                    } else {
                        ComposerField(text: $draft, focused: $composerFocused, label: composerHint, sends: sends)
                            .frame(minHeight: 48)
                            .overlay(alignment: .topLeading) {
                                if draft.isEmpty {
                                    Text(composerHint)
                                        .font(SR.Text.body())
                                        .foregroundStyle(SR.inkMuted)
                                        .lineLimit(1)
                                        .padding(.horizontal, 18)
                                        .padding(.vertical, 13)
                                        .allowsHitTesting(false)
                                        .accessibilityHidden(true)
                                }
                            }
                            .srGlass(.paper, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                    }

                    if showsMic { micButton } else { sendButton }
                }
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 8)
        })
    }

    private var composerHint: String {
        if openQuestion != nil { return "Or type your answer" }
        return store.pending.isEmpty ? "Message jkai" : "Say something about it"
    }

    /// A single question on the page: what is typed answers it. With several,
    /// or a file beside the words, nobody could say which one it was for.
    private var openQuestion: ClarifyGate? {
        guard let gate = store.clarify, gate.questions.count == 1, store.pending.isEmpty, !store.sending else { return nil }
        return gate
    }

    /// Send, or Stop while a turn runs.
    private var sendButton: some View {
        Button {
            if store.sending {
                SRHaptic.tap()
                Task { await store.cancel() }
            } else {
                let text = draft
                let refs = draftRefs
                draft = ""
                sends += 1
                atBottom = true
                SRHaptic.tap()
                if let question = openQuestion {
                    // jkai is waiting on one thing, and this is the answer.
                    Task {
                        await store.answerClarify([question.questions[0].id: text])
                        if store.clarify == question, draft.isEmpty { draft = text }
                    }
                } else {
                    draftRefs = []
                    Task { await store.send(text, refs: refs) }
                }
            }
        } label: {
            Image(systemName: store.sending ? "stop.fill" : "arrow.up")
                .font(.system(size: store.sending ? 14 : 17, weight: .bold))
                .foregroundStyle(sendable || store.sending ? SR.paper : SR.inkMuted)
                .frame(width: 48, height: 48)
                .srGlass(sendable || store.sending ? .accent : .paper, in: Circle(), interactive: true)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!sendable && !store.sending)
        .accessibilityLabel(store.sending ? "Stop" : "Send")
        .accessibilityIdentifier("chat-send")
    }

    /// A thread with nothing in it yet, and nothing on its way.
    private var showsStarters: Bool {
        store.messages.isEmpty && !store.loading && !store.sending
            && store.blocked == nil && store.plan == nil && store.clarify == nil && store.approval == nil && store.keyAsk == nil
    }

    // MARK: - Voice

    /// The mic takes the send button's place while there is nothing to send —
    /// Messages' arrangement, so one circle does one job at a time.
    ///
    /// Owner only: a member's upload lane takes no audio, so a voice note is
    /// never offered rather than recorded and refused.
    private var showsMic: Bool {
        access.current.owner
            && draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && store.pending.isEmpty && !store.sending
    }

    private var micButton: some View {
        Image(systemName: recorder.recording ? "waveform" : "mic.fill")
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(recorder.recording ? SR.paper : SR.ink)
            .frame(width: 48, height: 48)
            .srGlass(recorder.recording ? .accent : .paper, in: Circle(), interactive: true)
            .contentShape(Circle())
            // Pressing starts, lifting sends. `onPressingChanged` fires on touch
            // down, which is when a hold-to-talk control has to start listening.
            .onLongPressGesture(minimumDuration: 0.3, maximumDistance: 80, perform: {}, onPressingChanged: { pressing in
                pressing ? beginRecording() : endRecording()
            })
            .accessibilityLabel("Hold to record a voice note")
            .accessibilityIdentifier("chat-mic")
    }

    private var recordingPill: some View {
        HStack(spacing: 10) {
            Circle().fill(SR.error).frame(width: 8, height: 8)
            Text(Duration.seconds(recorder.elapsed).formatted(.time(pattern: .minuteSecond)))
                .font(SR.Text.mono(14))
                .foregroundStyle(SR.ink)
            Text("Release to send")
                .font(SR.Text.secondary())
                .foregroundStyle(SR.inkMuted)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 18)
        .frame(maxWidth: .infinity, minHeight: 48)
        .srGlass(.paper, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    /// Between letting go of the mic and the turn going out: the phone is
    /// reading the recording. Usually about a second.
    private var transcribingPill: some View {
        HStack(spacing: 10) {
            ProgressView().tint(SR.accent)
            Text("Transcribing…")
                .font(SR.Text.secondary())
                .foregroundStyle(SR.inkMuted)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 18)
        .frame(maxWidth: .infinity, minHeight: 48)
        .srGlass(.paper, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("chat-transcribing")
    }

    private func beginRecording() {
        holdingMic = true
        SRHaptic.tap()
        Task {
            do {
                try await recorder.start()
                // Lifted while the recorder was still starting.
                if !holdingMic { recorder.cancel() }
            } catch VoiceRecorder.Failure.denied {
                store.message = "Microphone access is off for this app. Settings → SR → Microphone."
            } catch {
                store.message = "The microphone could not start."
            }
        }
    }

    private func endRecording() {
        holdingMic = false
        guard recorder.recording else { return }
        if let data = recorder.stop() {
            SRHaptic.ok()
            atBottom = true
            Task { await store.sendVoiceNote(data) }
        } else {
            store.message = "Hold the mic to record a voice note."
        }
    }

    /// The photo, file and camera pickers the attach menu opens. Split out of
    /// `composer` so neither is a single expression big enough to stall the
    /// type checker.
    private func pickers<Content: View>(_ content: Content) -> some View {
        content
        .photosPicker(
            isPresented: $choosingPhotos,
            selection: $photoItems,
            maxSelectionCount: max(1, ChatStore.maxAttachments - store.pending.count),
            matching: .images
        )
        .onChange(of: photoItems) { _, items in
            guard !items.isEmpty else { return }
            // Emptied first so picking the same photo twice still changes it.
            photoItems = []
            Task {
                for item in items {
                    if let data = try? await item.loadTransferable(type: Data.self) {
                        await store.attachPhoto(data: data)
                    } else {
                        store.message = "That photo could not be read."
                    }
                }
            }
        }
        .fileImporter(
            isPresented: $choosingFiles,
            allowedContentTypes: ChatUpload.documentTypes,
            allowsMultipleSelection: true
        ) { result in
            guard case .success(let urls) = result else { return }
            for url in urls { attachFile(url) }
        }
        .fullScreenCover(isPresented: $takingPhoto) {
            CameraPicker { store.attachPhoto($0) }
                .ignoresSafeArea()
        }
    }

    /// Photo, camera, file — one button, the way Messages does it.
    ///
    /// A menu rather than three icons: the composer is a capsule a thumb has to
    /// hit, and three more targets beside the field would halve it.
    private var attachMenu: some View {
        Menu {
            Button { choosingPhotos = true } label: {
                Label("Photo Library", systemImage: "photo.on.rectangle")
            }
            if CameraPicker.isAvailable {
                Button { takingPhoto = true } label: {
                    Label("Take Photo", systemImage: "camera")
                }
            }
            Button { choosingFiles = true } label: {
                Label("Choose File", systemImage: "doc")
            }
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(SR.ink)
                .frame(width: 48, height: 48)
                .srGlass(.paper, in: Circle(), interactive: true)
                .contentShape(Circle())
        }
        .disabled(store.sending || !store.canAttachMore)
        .accessibilityLabel("Attach")
        .accessibilityIdentifier("chat-attach")
    }

    /// A file from the Files picker. Photos go through the photo path so they
    /// are resized and re-encoded like any other.
    private func attachFile(_ url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer {
            if scoped { url.stopAccessingSecurityScopedResource() }
            // A file shared in from another app is a COPY the system dropped in
            // Documents/Inbox. Once read it is in the upload; leaving it would
            // grow a folder nobody can see.
            if url.path.contains("/Inbox/") { try? FileManager.default.removeItem(at: url) }
        }
        guard let data = try? Data(contentsOf: url) else {
            store.message = "\(url.lastPathComponent) could not be read."
            return
        }
        let mime = ChatUpload.mimeType(for: url)
        // The Files picker already offers only allowed types; a file shared in
        // from another app has not been through it.
        guard ChatUpload.allowed(mime: mime, owner: access.current.owner) else {
            store.message = "\(url.lastPathComponent) can't be sent from this iPhone."
            return
        }
        if mime.hasPrefix("image/") {
            Task { await store.attachPhoto(data: data) }
        } else {
            store.attach(data, filename: url.lastPathComponent, mimeType: mime)
        }
    }

    private var sendable: Bool {
        !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !store.uploading
    }
}

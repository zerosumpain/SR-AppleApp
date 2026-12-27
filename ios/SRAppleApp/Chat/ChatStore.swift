import Foundation
import Combine
import UIKit

/// The thread ledger.
@MainActor
final class ThreadListStore: ObservableObject {
    @Published private(set) var conversations: [Conversation] = []
    @Published private(set) var loading = false
    @Published private(set) var hasMore = false
    @Published var query = ""
    @Published var message: String?

    private var cursor: ConversationPage.Cursor?
    private let client = SiteClient.shared
    /// Plain `let`/`var`, never `@State`/`@Published`: a search task handle that
    /// the function starting it also reads is the read-own-write shape that
    /// loops.
    private var searchTask: Task<Void, Never>?

    func load(reset: Bool = true) async {
        guard !loading else { return }
        loading = true
        defer { loading = false }
        if reset { cursor = nil }
        do {
            var path = "api/native/chat/conversations?limit=40"
            let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
            if !term.isEmpty {
                path += "&q=\(term.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")"
            } else if let cursor, !reset {
                path += "&before=\(cursor.before)&beforeId=\(cursor.beforeId)&beforePinned=\(cursor.pinned ? 1 : 0)"
            }
            let page: ConversationPage = try await client.send(path)
            conversations = reset ? page.conversations : conversations + page.conversations
            cursor = page.cursor
            hasMore = page.hasMore && term.isEmpty
            message = nil
            // Titles into iPhone search. Only on a reset — a page of older
            // threads is not what somebody is searching their Home Screen for,
            // and re-indexing on every scroll would write the index all day.
            // Not while viewing as somebody: Spotlight on this phone is the
            // owner's, and their threads must not land in it.
            if reset && term.isEmpty && AccessStore.shared.viewingAs == nil && !SRDemo.isOn { ThreadIndex.update(conversations) }
            // Which of them have a turn running, for the rows' dots.
            if reset { await JkaiLive.shared.refreshActive() }
        } catch SiteError.expired {
            message = "This iPhone needs pairing again."
        } catch {
            message = error.localizedDescription
        }
    }

    /// Debounced, because the search reaches the whole archive.
    func search() {
        searchTask?.cancel()
        searchTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(320))
            guard !Task.isCancelled else { return }
            await self?.load()
        }
    }

    func loadMore() async {
        guard hasMore, cursor != nil, query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        await load(reset: false)
    }

    // MARK: - The two groups
    //
    // The endpoint already orders pinned first, so this is a split of one
    // ordered page rather than a second sort. It exists because a phone list
    // with a `Pinned` header above three rows and `Recent` above the rest is
    // read at a glance, and one undifferentiated run with a pin glyph in it is
    // not — the glyph is 10pt and it is the first thing lost to a sunny bus.
    var pinned: [Conversation] { conversations.filter(\.pinned) }
    var unpinned: [Conversation] { conversations.filter { !$0.pinned && $0.isListable() } }
    /// The unpinned threads by when they were last touched.
    var sections: [ThreadSections.Group] { ThreadSections.group(unpinned) }

    // MARK: - Mutations
    //
    // Every one of these writes the local row FIRST and reconciles after. A
    // pin that waits for a round trip on a train reads as a swipe that did not
    // take, and the user swipes again — which un-pins it.

    func create() async -> Conversation? {
        do {
            let fresh: Conversation = try await client.send(
                "api/native/chat/conversations",
                method: "POST",
                body: try JSONEncoder().encode(["title": "New thread"])
            )
            conversations.insert(fresh, at: pinned.count)
            SRHaptic.ok()
            return fresh
        } catch {
            message = error.localizedDescription
            SRHaptic.bad()
            return nil
        }
    }

    func togglePin(_ conversation: Conversation) async {
        guard let index = conversations.firstIndex(where: { $0.id == conversation.id }) else { return }
        let wanted = !conversations[index].pinned
        conversations[index].pinned = wanted
        // Re-sort locally so the row moves to the group its new state belongs
        // in. Without this the pinned row keeps its old position until the next
        // load and appears under `Recent` with a pin on it.
        conversations.sort { a, b in
            if a.pinned != b.pinned { return a.pinned }
            return (a.updatedAt ?? "") > (b.updatedAt ?? "")
        }
        await patch(conversation.id, ["pinned": wanted], revertingTo: !wanted, at: conversation.id)
    }

    func rename(_ conversation: Conversation, to title: String) async {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let previous = conversation.title
        if let index = conversations.firstIndex(where: { $0.id == conversation.id }) {
            conversations[index].title = trimmed
        }
        do {
            let _: EmptyReply = try await client.send(
                "api/native/chat/conversations/\(conversation.id)",
                method: "PATCH",
                body: try JSONEncoder().encode(["title": trimmed])
            )
        } catch {
            if let index = conversations.firstIndex(where: { $0.id == conversation.id }) {
                conversations[index].title = previous
            }
            message = error.localizedDescription
        }
    }

    func delete(_ conversation: Conversation) async {
        let snapshot = conversations
        conversations.removeAll { $0.id == conversation.id }
        do {
            let _: EmptyReply = try await client.send(
                "api/native/chat/conversations/\(conversation.id)",
                method: "DELETE"
            )
            SRHaptic.ok()
        } catch {
            conversations = snapshot
            message = error.localizedDescription
            SRHaptic.bad()
        }
    }

    private func patch(_ id: String, _ body: [String: Bool], revertingTo previous: Bool, at rowId: String) async {
        do {
            let _: EmptyReply = try await client.send(
                "api/native/chat/conversations/\(id)",
                method: "PATCH",
                body: try JSONEncoder().encode(body)
            )
        } catch {
            if let index = conversations.firstIndex(where: { $0.id == rowId }) {
                conversations[index].pinned = previous
            }
            message = error.localizedDescription
        }
    }
}

/// One thread, live.
@MainActor
final class ChatStore: ObservableObject {
    @Published private(set) var messages: [ChatMessage] = []
    @Published private(set) var title: String?
    @Published private(set) var loading = false
    @Published private(set) var hasOlder = false
    @Published private(set) var sending = false
    /// A voice note being read on the phone before it is sent.
    @Published private(set) var transcribing = false
    @Published private(set) var activity = TurnActivity()
    @Published private(set) var blocked: BlockedTurn?
    /// Something jkai wants to do, waiting on a yes (`ApprovalCard`).
    @Published private(set) var approval: ApprovalGate?
    /// A key jkai needs, typed into a private form (`KeyForm`), never here.
    @Published private(set) var keyAsk: KeyAsk?
    /// A plan or a question the phone CAN answer. See `ChatGates.swift`.
    @Published private(set) var plan: PlanGate?
    @Published private(set) var clarify: ClarifyGate?
    @Published private(set) var answering = false
    /// Files picked for the next turn. See `PendingAttachment`.
    @Published private(set) var pending: [PendingAttachment] = []
    @Published var message: String?
    /// Bumped on every frame that changes what is on screen.
    ///
    /// The transcript follows the stream by scrolling to its foot, and the only
    /// signal it had was `messages.count` — which stops moving the instant the
    /// assistant bubble exists. Every token after that appended to a bubble the
    /// view never scrolled to, so a long answer wrote itself off the bottom of
    /// the screen while the reader looked at the top of it. A counter is the
    /// cheapest thing that moves once per frame and cannot loop: nothing that
    /// reads it writes it.
    @Published private(set) var streamTick = 0
    /// A turn running in another session, which this phone cannot stream:
    /// shown as a quiet line until it ends. See `rejoin()`.
    @Published private(set) var elsewhere: ElsewhereTurn?

    let conversationId: String
    private let client = SiteClient.shared
    private var cursor: MessagePage.Cursor?

    /// Stream plumbing. All plain `var` — a task handle or a sequence number in
    /// `@Published` would re-enter the function that writes it.
    private var streamTask: Task<Void, Never>?
    private var jobId: String?
    /// The id of the bubble currently being streamed into.
    private var liveBubbleId: String?

    init(conversationId: String) {
        self.conversationId = conversationId
    }

    func load() async {
        // Not over a turn being streamed. The screen reloads every time it
        // reappears — a tab switch mid-answer — and replacing the transcript
        // then threw away the live bubble the reconnect was about to write
        // into. The turn's own `done` reloads once it has finished.
        guard liveBubbleId == nil else { return }
        guard !loading else {
            again = true
            return
        }
        loading = true
        defer { loaded() }
        let had = Set(messages.map(\.id)), said = message
        do {
            let page: MessagePage = try await client.send(
                "api/native/chat/conversations/\(conversationId)/messages?limit=60"
            )
            messages = page.messages + unsaved(since: had, on: page.messages)
            title = page.conversation.title
            hasOlder = page.hasOlder
            cursor = page.cursor
            // Not what has been said since, nor why a message did not go.
            if message == said, !notGone { message = nil }
            unread = false
        } catch SiteError.expired {
            message = "This iPhone needs pairing again."
        } catch {
            message = error.localizedDescription
            unread = true
        }
    }

    /// Asked for again whilst it was on its way: what comes may have been
    /// asked for too soon, so it is read once more.
    private var again = false

    private func loaded() {
        loading = false
        guard again else { return }
        again = false
        Task { await load() }
    }

    /// The thread could not be read when it was last asked for.
    private var unread = false

    /// What the thread is still without as the site sent it: anything put here
    /// since it was asked for, which the stream may be writing into; what a
    /// turn stopped at a card has said, saved only once it ends; and a message
    /// that never went.
    private func unsaved(since had: Set<String>, on page: [ChatMessage]) -> [ChatMessage] {
        // It went after all, and only the reply to it was lost: the thread has
        // it once more than it had been said by then.
        if notGone, let failed = failedSend, Self.said(failed.request.message, since: failed.triedAt, in: page) > failed.alike {
            messages.removeAll { $0.id == failed.bubbleId }
            failedSend = nil
            if message == failed.reason { message = nil }
        }
        let unsent = notGone ? failedSend?.bubbleId : nil
        var ours = messages.filter {
            !had.contains($0.id) || (jobId != nil && turnOf[$0.id] == jobId) || $0.id == unsent
        }
        // Sent while this was on its way, and in it already.
        if let first = ours.first, first.isUser, first.id != unsent, let last = page.last, last.isUser, last.content == first.content {
            ours.removeFirst()
        }
        adrift = Set(ours.map(\.id).filter { had.contains($0) && turnOf[$0] != nil })
        return ours
    }

    /// How often this has been said since then, as nearly as the phone's clock
    /// and the site's agree. What is asked every day was asked yesterday too.
    private static func said(_ words: String, since: Date, in rows: [ChatMessage]) -> Int {
        let from = since.addingTimeInterval(-PendingSend.skew)
        return rows.filter { row in
            guard row.isUser, row.content.trimmingCharacters(in: .whitespacesAndNewlines) == words else { return false }
            return row.createdAt.flatMap(parseTimestamp).map { $0 >= from } ?? true
        }.count
    }

    /// What a turn had said, put back under the thread as it was read again.
    /// If the thread has gone on to another turn, that is the wrong place, and
    /// the site never saved it.
    private var adrift: Set<String> = []

    /// The last message did not go, for certain. (With `pendingSince`, the
    /// site has it and has not said what became of it.)
    private var notGone: Bool { failedSend != nil && failedSend?.pendingSince == nil }

    /// The last of the thread itself, which a message that never went is not in.
    private var foot: ChatMessage? { messages.last { !notGone || $0.id != failedSend?.bubbleId } }

    func loadOlder() async {
        guard hasOlder, let cursor, !loading else { return }
        loading = true
        defer {
            loading = false
            // Reading the thread again now would take these off it.
            again = false
        }
        do {
            let page: MessagePage = try await client.send(
                "api/native/chat/conversations/\(conversationId)/messages?limit=60&before=\(cursor.before)&beforeId=\(cursor.beforeId)"
            )
            // Prepend: the page is older than everything on screen.
            messages = page.messages + messages
            hasOlder = page.hasOlder
            self.cursor = page.cursor
        } catch {
            message = error.localizedDescription
        }
    }

    // MARK: - Attachments

    /// The server's ceiling on one turn.
    static let maxAttachments = 10

    var canAttachMore: Bool { pending.count < Self.maxAttachments }

    /// A send waits for uploads rather than dropping them. Sending with a photo
    /// still on its way would ask jkai about a picture it never received.
    var uploading: Bool { pending.contains { $0.state == .uploading } }

    func attach(_ data: Data, filename: String, mimeType: String, preview: UIImage? = nil) {
        guard canAttachMore else {
            message = "Ten files is the most one message can carry."
            return
        }
        let item = PendingAttachment(filename: filename, mimeType: mimeType, preview: preview)
        pending.append(item)
        Task { await upload(item, data: data) }
    }

    func attachPhoto(_ image: UIImage) {
        guard let photo = ChatUpload.photo(image) else {
            message = "That photo could not be read."
            return
        }
        attachEncoded(photo)
    }

    /// A photo's file bytes, from the library or Files: read down to size and
    /// re-encoded off the main thread, which a 48-megapixel HEIC held for
    /// most of a second per photo.
    func attachPhoto(data: Data) async {
        let photo = await Task.detached(priority: .userInitiated) { () -> (data: Data, preview: UIImage)? in
            ChatUpload.downscaled(data).flatMap(ChatUpload.photo)
        }.value
        guard let photo else {
            message = "That photo could not be read."
            return
        }
        attachEncoded(photo)
    }

    private func attachEncoded(_ photo: (data: Data, preview: UIImage)) {
        // Named by when it was taken: every photo from the library is otherwise
        // "image.jpg", and they all land in the same /drive folder.
        let stamp = Self.photoStamp.string(from: Date())
        attach(photo.data, filename: "Photo \(stamp).jpg", mimeType: "image/jpeg", preview: photo.preview)
    }

    private static let photoStamp: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_GB_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HHmmss"
        return formatter
    }()

    func removePending(_ item: PendingAttachment) {
        pending.removeAll { $0.id == item.id }
    }

    private func upload(_ item: PendingAttachment, data: Data) async {
        let state: PendingAttachment.State
        do {
            let row: ChatAttachment = try await client.upload(
                "api/native/chat/attachments",
                file: data,
                filename: item.filename,
                mimeType: item.mimeType,
                fields: ["conversationId": conversationId]
            )
            if let preview = item.preview { AttachmentImages.shared.put(preview, for: row.id) }
            state = .ready(row)
        } catch {
            state = .failed(error.localizedDescription)
            message = error.localizedDescription
            SRHaptic.bad()
        }
        // Removed while it was uploading: nothing to update.
        guard let index = pending.firstIndex(where: { $0.id == item.id }) else { return }
        pending[index].state = state
    }

    // MARK: - Sending
    //
    // A send is a `TurnRequest`: built once, with its own `requestId`, and
    // POSTed as the same bytes however many times it takes. The server
    // (`onceChatRequest`) answers a repeat with the first answer, so a send
    // whose reply was lost on a train is retried into ONE turn — never two.

    /// A send that did not get through, kept so "Try again" sends the SAME
    /// request rather than a new one.
    struct FailedSend: Equatable {
        let request: TurnRequest
        let attachments: [ChatAttachment]
        /// The question's bubble, left on screen so the reader can see what
        /// did not go. The retry takes it away and draws the turn afresh.
        let bubbleId: String
        /// Set when the server answered `pending` (409): when the first
        /// attempt was made, for `PendingSend.decide`. Nil for other failures.
        var pendingSince: Date? = nil
        /// Fresh-id re-sends already made for this message.
        var freshRetries = 0
        /// When it was first tried, and how often it had been said just then.
        let triedAt: Date
        let alike: Int
        /// The turn that was waiting on a card as it was sent.
        let over: String?
        let reason: String
    }

    @Published private(set) var failedSend: FailedSend?

    /// `refs`: what an "Ask jkai" hand-over is about (a capture, a note, a
    /// trip day, a health day), sent once with this message.
    /// `pressed`: a tap on something that says what it does, which is a
    /// go-ahead; words somebody typed are a message like any other.
    func send(_ text: String, extra: [ChatAttachment] = [], refs: [TurnRef] = [], pressed: Bool = false) async {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !sending, !uploading else { return }
        // Every way in is behind `AIConsentGate`; this is the lock on the door.
        guard AIConsent.shared.allowed else { message = AIConsent.refusal; return }
        // Only what actually arrived. A failed chip stays behind in the strip
        // with its warning, rather than silently vanishing with the send.
        let attached = pending.compactMap(\.uploaded) + extra
        pending.removeAll { $0.uploaded != nil }
        let request = TurnRequest(
            message: trimmed,
            conversationId: conversationId,
            attachmentIds: attached.isEmpty ? nil : attached.map(\.id),
            // Where it was sent from, read once so a retry is the same bytes.
            envelope: .phone(refs: refs),
            pressed: pressed
        )
        await start(request, attachments: attached)
    }

    /// "Try again" on a send that did not get through: the same request, so
    /// a first attempt that DID reach the server is answered, not repeated.
    ///
    /// Except after a `pending` answer: the same id would only be answered
    /// `pending` again, forever. Then the thread decides (`PendingSend`).
    func retryFailedSend() async {
        guard let failed = failedSend, !sending else { return }
        guard let since = failed.pendingSince else {
            await start(failed.request, attachments: failed.attachments, after: failed)
            return
        }
        failedSend = nil
        messages.removeAll { $0.id == failed.bubbleId }
        await load()
        let rows = messages.map { PendingSend.Row(role: $0.role, content: $0.content, createdAt: $0.createdAt) }
        switch PendingSend.decide(request: failed.request, firstTriedAt: since,
                                  freshRetriesUsed: failed.freshRetries, thread: rows) {
        case .arrived:
            message = "That message arrived — it is in the thread above."
        case .resend(let fresh):
            await start(fresh, attachments: failed.attachments, after: failed,
                        pendingSince: since, freshRetries: failed.freshRetries + 1)
        case .giveUp(let reason):
            message = reason
            SRHaptic.bad()
        }
    }

    /// `after`: the attempt before this one, if it is being tried again.
    private func start(_ request: TurnRequest, attachments: [ChatAttachment], after first: FailedSend? = nil,
                       pendingSince: Date? = nil, freshRetries: Int = 0) async {
        let attemptedAt = Date()
        // Whatever turn was waiting here is over once this is taken. Coming
        // back to the app while it is still on its way must not pick up that
        // one again.
        let before = stopped
        letGo()
        jobId = nil
        behind = []
        attachedPartial = nil
        dropHeld()
        sending = true
        clearCards()
        moves += 1
        // One that did not go before this gives way to it.
        if let failedSend { messages.removeAll { $0.id == failedSend.bubbleId } }
        failedSend = nil
        message = nil
        activity = TurnActivity()
        let triedAt = first?.triedAt ?? attemptedAt
        let alike = first?.alike ?? Self.said(request.message, since: attemptedAt, in: messages)

        var userBubble = ChatMessage.pending(id: "local-user-\(UUID().uuidString)", role: "user", content: request.message)
        userBubble.attachments = attachments
        messages.append(userBubble)
        liveBubbleId = addBubble(for: nil)
        livePage = nil
        checklist = nil

        func failed(_ reason: String) -> FailedSend {
            FailedSend(request: request, attachments: attachments, bubbleId: userBubble.id,
                       triedAt: triedAt, alike: alike, over: before?.job, reason: reason)
        }

        let body: Data
        do {
            body = try request.body()
        } catch {
            finish(with: error.localizedDescription)
            putBack(before)
            return
        }
        switch await post(body) {
        case .started(let job):
            begin(job)
        case .refused(let reason):
            notSent(failed(reason))
            putBack(before)
        case .expired:
            finish(with: "This iPhone needs pairing again.")
            putBack(before)
        case .notSent(let reason):
            notSent(failed(reason))
            putBack(before)
        case .stillPending:
            // The server holds this send and has not finished accepting it —
            // it may have started a turn. Re-read the thread rather than guess;
            // "Try again" stays, and is safe, because it is the same request.
            // "Try again" then re-reads the thread and re-sends at most once
            // under a fresh id (`retryFailedSend`), never this id forever.
            let reason = "That message is still being accepted. Check the thread before sending it again."
            notSent(failed(reason))
            failedSend?.pendingSince = pendingSince ?? attemptedAt
            failedSend?.freshRetries = freshRetries
            let at = moves
            await load()
            // `load` clears the banner on success; put the reason back.
            guard moves == at else {
                // A turn has been joined meanwhile, and `attach` has let go of
                // the message if it may be its own.
                if failedSend != nil { message = reason }
                return
            }
            if freshRetries >= PendingSend.freshRetryCap {
                // Already re-sent once and still stuck: no more "Try again".
                failedSend = nil
                message = PendingSend.giveUpMessage
            } else {
                message = reason
            }
            putBack(before)
        }
    }

    /// A turn stopped at a card.
    private struct Stopped {
        let job: String
        let plan: PlanGate?, clarify: ClarifyGate?, approval: ApprovalGate?, keyAsk: KeyAsk?, blocked: BlockedTurn?
        let behind: [ActiveTurnProbe.OpenGate]
        let resume: TurnStreamResume
    }

    private var stopped: Stopped? {
        guard let jobId, cardShown else { return nil }
        return Stopped(job: jobId, plan: plan, clarify: clarify, approval: approval, keyAsk: keyAsk, blocked: blocked,
                       behind: behind, resume: streamResume)
    }

    /// The message was not taken, so the turn it was sent over is waiting
    /// still: its card goes back up. Then ask, in case it has been answered
    /// meanwhile, or the message got there and only the reply was lost.
    private func putBack(_ before: Stopped?) {
        guard let before else { return }
        jobId = before.job
        plan = before.plan
        clarify = before.clarify
        approval = before.approval
        keyAsk = before.keyAsk
        blocked = before.blocked
        behind = before.behind
        streamResume = before.resume
        moves += 1
        streamTick &+= 1
        Task { await rejoin() }
    }

    private enum PostOutcome: Equatable {
        case started(String)
        case refused(String)
        case expired
        case notSent(String)
        case stillPending
    }

    /// POST one send, retrying the network and a release-in-progress a couple
    /// of times, and a `pending` answer as the server asks.
    private func post(_ body: Data) async -> PostOutcome {
        var retries = 0
        var pendings = 0
        while true {
            do {
                let reply = try await client.postTurn(body)
                switch TurnStart.classify(status: reply.status, body: reply.body, retryAfter: reply.retryAfter) {
                case .started(let job):
                    return .started(job)
                case .refused(let reason):
                    return .refused(reason)
                case .pending(let wait):
                    pendings += 1
                    guard pendings < TurnStart.pendingTries else { return .stillPending }
                    try? await Task.sleep(for: .seconds(wait))
                case .unavailable(let reason):
                    guard retries < TurnStart.retryDelays.count else { return .notSent(reason) }
                    try? await Task.sleep(for: .seconds(TurnStart.retryDelays[retries]))
                    retries += 1
                }
            } catch SiteError.expired {
                return .expired
            } catch {
                guard Self.isNetwork(error) else { return .refused(error.localizedDescription) }
                guard retries < TurnStart.retryDelays.count else {
                    return .notSent("Not sent: \(error.localizedDescription)")
                }
                try? await Task.sleep(for: .seconds(TurnStart.retryDelays[retries]))
                retries += 1
            }
        }
    }

    /// The send did not get through. The question stays on screen with
    /// "Try again" in the banner; the empty answer under it goes.
    private func notSent(_ failed: FailedSend) {
        if let id = liveBubbleId { messages.removeAll { $0.id == id } }
        liveBubbleId = nil
        livePage = nil
        checklist = nil
        sending = false
        activity = TurnActivity()
        failedSend = failed
        message = failed.reason
        streamTick &+= 1
        SRHaptic.bad()
    }

    private static func isNetwork(_ error: Error) -> Bool {
        let ns = error as NSError
        return TurnStreamResume.isNetwork(domain: ns.domain, code: ns.code)
    }

    // MARK: - The stream
    //
    // One turn's frames, kept alive across a bad network. A drop reconnects
    // from the last frame handled (`Last-Event-ID`), so nothing is appended
    // twice; a job the server no longer holds re-reads the thread, which has
    // whatever it saved. What this cannot do is outlive the turn: the server
    // ends a turn at its own limits (ten minutes for an ordinary one), and
    // reconnecting after that finds the thread, not the turn.

    /// Turns that were running when the app last went away. Not in a demo:
    /// its jobs live in memory and are gone with the app.
    private let activeTurns = ActiveTurns()
    /// Turns whose own stream said they were over. What a failed one had said,
    /// and why it failed, are on this page and nowhere else.
    private var seenOut: Set<String> = []
    /// Turns the channel has said are over, in the order it said so.
    private var ended: [String] = []
    /// Where the stream got to, and how often in a row it has had to reconnect.
    private var streamResume = TurnStreamResume()
    /// Which turn said what is in a bubble made here. The site's own rows take
    /// their place when the thread is read again.
    private var turnOf: [String: String] = [:]
    /// This turn was picked up again after a relaunch and is being replayed
    /// from its start. See `GateHold`.
    private var rejoining = false
    /// Questions off the stream which are not up yet: their answers may be
    /// right behind them. See `GateHold`.
    private var heldGates: [ActiveTurnProbe.OpenGate] = []
    private var gateTimer: Task<Void, Never>?
    /// Goes up whenever the turn moves on here: a card up or gone, a turn
    /// begun, joined or over. What the server says to something asked before
    /// that is about the turn as it was.
    private var moves = 0
    /// The live turn's desk page, as reduced from its `panel` frames —
    /// including blocks the phone does not draw. The bubble carries the
    /// shown version (`PanelReducer.shown`).
    private var livePage: PanelPage?
    /// The turn's own list of steps, kept through a question it stops to ask.
    private var checklist: TurnChecklist?

    private func begin(_ job: String) {
        clearElsewhere()
        jobId = job
        streamResume = TurnStreamResume()
        rejoining = false
        behind = []
        dropHeld()
        moves += 1
        if let bubble = liveBubbleId { turnOf[bubble] = job }
        if !SRDemo.isOn { activeTurns.record(job, for: conversationId) }
        listen(to: job)
    }

    // MARK: - A turn running anywhere
    //
    // The server knows every turn on a thread, wherever it was started — the
    // web, another phone, this one before it was killed — and answers
    // `GET /chat/active?conversationId=` with it (`ActiveTurnProbe`). That
    // answer wins over the phone's own `ActiveTurns` hint, which is only
    // asked when the server cannot be (an older site, no network).

    /// Set while a turn attached from the server's answer is streaming: what
    /// the server had of its reply then, for if the stream loses the job.
    private var attachedPartial: String?
    /// A gate card is up and its stream is still held open, because the phone
    /// is beating presence (see the gates in `handle`).
    private var gateOnStream = false
    /// The card whose notification was pressed: put up before any other the
    /// turn is waiting on.
    var pressed: String?
    /// Questions the turn is also stopped at, which the phone's place in the
    /// stream is past: nothing will say them again, so each is put up from
    /// here once the one before it is answered. Oldest first.
    private var behind: [ActiveTurnProbe.OpenGate] = []

    /// Ask the server whether this thread has a turn running, and join it.
    ///
    /// After the thread loads, on returning to the foreground, and when the
    /// phone's channel says a turn started or a gate moved. Nothing happens
    /// over a send or a stream already in flight.
    ///
    /// `gone`: a turn that has just ended, or whose stream the site has not got.
    func rejoin(besides gone: String? = nil) async {
        // Not in a demo: its jobs live in memory and are gone with the app.
        guard !SRDemo.isOn, !sending, streamTask == nil else { return }
        let up = cardId, at = moves, over = ended.count
        let answer = await probeActive()
        if let answer {
            JkaiLive.shared.note(answer.features)
            if presenceTask != nil && lastBeat == nil { Task { await beat() } }
        }
        guard moves == at else { return }
        guard let probe = answer else {
            // Following a turn elsewhere: a missed ask is asked again.
            if elsewhere != nil {
                pollElsewhere()
                return
            }
            // An older site, or no network: the phone's own hint is all there is.
            rejoinIfRunning()
            return
        }
        // Over since it was asked about, or not there to be followed.
        if let job = probe.liveJob, job == gone || ended.dropFirst(over).contains(job) { return }
        // The site's record of a turn can be a moment behind its stream.
        if let job = probe.runningElsewhere?.jobId, seenOut.contains(job) { return }
        // (If a message seemed not to go, this may be its own turn. The thread
        // can tell.)
        if unread || (notGone && probe.liveJob != nil && probe.liveJob != jobId) {
            await load()
            guard moves == at else { return }
        }
        JkaiLive.shared.setRunning(conversationId, probe.isRunning)
        // The card that is up has been answered: from the lock screen, from
        // the list of what is waiting, or at the desk.
        if let up, let job = jobId, !answering, stillUp(job, up),
           answered(up) || TurnRejoin.isStale(up, probe, jobId: job), probe.liveJob == job {
            goOn(job, probe)
            return
        }
        let local = TurnRejoin.Local(
            busy: sending || streamTask != nil,
            jobId: jobId,
            gateShown: cardShown,
            hint: activeTurns.entry(for: conversationId)?.jobId,
            elsewhere: elsewhere != nil
        )
        let decision = TurnRejoin.decide(probe, local: local)
        if case .elsewhere = decision {} else { clearElsewhere() }
        switch decision {
        case .elsewhere(let status, let partial):
            // The other slot holds it: show it running, never stream it (that
            // slot's stream would 404 here), and ask until it ends.
            elsewhere = ElsewhereTurn(status: status, partialText: partial)
            pollElsewhere()
        case .nothing:
            // Sitting on a gate with the stream let go (the screen went away
            // for a moment): hold it again while presence says the phone is open.
            if local.gateShown, let job = jobId, keepsStreamAtGate, streamTask == nil {
                gateOnStream = true
                listen(to: job)
            }
            // It was replaced, and what took its place is over as well: the
            // thread has gone on without this phone.
            if let gone, let latest = probe.turn?.jobId, latest != gone { await load() }
        case .attach(let job, _, let partial):
            attach(job, open: probe.openGates.filter { !answered($0.card) }, turn: probe.turn, partialText: partial)
        case .carryOn(let job):
            continueTurn(job)
        case .reload:
            // Nothing is running: what the turn saved is in the thread — an
            // interrupted turn's partial reply included, as a row of its own.
            clearCards()
            moves += 1
            if let job = jobId ?? local.hint { activeTurns.clear(conversationId, jobId: job) }
            jobId = nil
            await load()
        }
    }

    /// Re-asking about a turn running elsewhere: only while the thread is on
    /// screen in the foreground (`startPresence` / `stopPresence`), and less
    /// often the longer it runs (`ElsewherePoll`).
    private var elsewherePoll = ElsewherePoll()
    private var elsewhereTask: Task<Void, Never>?
    private var onScreen = false

    private func pollElsewhere() {
        elsewhereTask?.cancel()
        elsewhereTask = nil
        guard onScreen, elsewhere != nil else { return }
        let wait = elsewherePoll.next()
        elsewhereTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(wait))
            guard !Task.isCancelled, let self else { return }
            self.elsewhereTask = nil
            await self.rejoin()
        }
    }

    private func clearElsewhere() {
        elsewhereTask?.cancel()
        elsewhereTask = nil
        elsewherePoll = ElsewherePoll()
        elsewhere = nil
    }

    private func probeActive() async -> ActiveTurnProbe? {
        let id = conversationId.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? conversationId
        guard let reply = try? await client.exchange("api/workflows/orchestrator/chat/active?conversationId=\(id)", method: "GET"),
              (200..<300).contains(reply.1.statusCode) else { return nil }
        return ActiveTurnProbe.read(reply.0)
    }

    /// Join a turn the server says is running.
    ///
    /// With a gate open and the server's place in the stream known, its card
    /// goes up at once over what the turn had said so far, and the stream
    /// (held only with presence) picks up after the gate. Otherwise a fresh
    /// bubble and a full replay from the first frame — safe, because the
    /// bubble is new — with any gate in it held until the replay settles
    /// (`GateHold`).
    private func attach(_ job: String, open: [ActiveTurnProbe.OpenGate], turn: ActiveTurnProbe.Turn?, partialText: String) {
        clearCards()
        moves += 1
        // What never went is still to be sent. What was in doubt is settled,
        // unless this is the turn it was sent over.
        if let failed = failedSend, notGone || failed.over == job {
            message = failed.reason
        } else {
            message = nil
            failedSend = nil
        }
        // A thread has one turn at a time, so any other it was following is over.
        if let hint = activeTurns.entry(for: conversationId)?.jobId, hint != job { activeTurns.clear(conversationId) }
        jobId = job
        livePage = nil
        checklist = nil
        gateOnStream = false
        behind = []
        dropHeld()
        // The server has all the turn has said, so what is here of it goes:
        // joined for a second time, it would be said twice.
        messages.removeAll { turnOf[$0.id] == job || adrift.contains($0.id) }
        adrift = []

        if let gate = TurnRejoin.first(open, pressed: pressed), let seq = turn?.resumePoint, turn?.jobId == job {
            // The stream is picked up after all of them.
            behind = open.filter { $0 != gate }
            if !partialText.isEmpty { addBubble(for: job, saying: partialText) }
            showGate(gate.frame)
            sending = false
            activity = TurnActivity()
            liveBubbleId = nil
            rejoining = false
            streamResume = TurnStreamResume(lastEventId: seq)
            streamTick &+= 1
            if keepsStreamAtGate {
                gateOnStream = true
                listen(to: job)
            }
            return
        }

        sending = true
        activity = TurnActivity()
        activity.status = "Picking the turn up…"
        liveBubbleId = addBubble(for: job)
        attachedPartial = partialText.isEmpty ? nil : partialText
        streamResume = TurnStreamResume()
        rejoining = true
        streamTick &+= 1
        listen(to: job)
    }

    /// The channel says a thread's turn ended. The stream that was following
    /// it already knows; otherwise re-read the thread for what it saved. For a
    /// turn that failed that is nothing, so its words and the reason stay.
    func serverTurnEnded(jobId job: String) async {
        ended.append(job)
        guard !seenOut.contains(job), !sending, streamTask == nil || gateOnStream else { return }
        clearElsewhere()
        if jobId == job {
            stop()
            gateOnStream = false
            clearCards()
            jobId = nil
            moves += 1
        }
        activeTurns.clear(conversationId, jobId: job)
        await load()
    }

    /// The channel says something new landed in this thread.
    func reloadFromServer() async {
        guard !sending else { return }
        await load()
    }

    /// The channel's analyst or red-team section for one answer: onto that
    /// answer's page, the way the web's desk puts it there (`JkaiDeskUpdate`).
    /// An answer not on screen under its server id — still a local bubble,
    /// or older than the page — is re-read instead, once the turn is over:
    /// the row holds the section already.
    func applyDesk(_ update: JkaiDeskUpdate) {
        guard let index = messages.firstIndex(where: { $0.id == update.messageId }) else {
            if !sending, !update.ops(on: nil).isEmpty { Task { await load() } }
            return
        }
        let next = update.applied(to: messages[index].panel)
        guard next != messages[index].panel else { return }
        messages[index].panel = next
    }

    /// Red-team one answer (owner only): `POST /api/jkai/conversations/<id>/red-team`.
    /// The site stores the section on the answer's row, so a re-read shows it.
    func redTeam(messageId: String) async -> DeskRedTeamOutcome {
        do {
            let body = try JSONEncoder().encode(["messageId": messageId])
            let (_, response) = try await client.exchange(
                "api/jkai/conversations/\(conversationId)/red-team", method: "POST", body: body, timeout: 120
            )
            switch response.statusCode {
            case 200..<300:
                await load()
                return .done
            case 403:
                JkaiLive.shared.redTeamRefused = true
                return .refused
            default:
                return .failed
            }
        } catch {
            return .failed
        }
    }

    // MARK: - Presence
    //
    // While the thread is on screen, the phone says so every fifteen seconds
    // (`POST /chat/presence`), and stops the moment it is not. The server
    // holds a gate's WhatsApp nudge while the beats come and sends it within
    // about thirty seconds of them stopping. Only on a server that reads them
    // (`features.presence`).

    static let presenceEvery: TimeInterval = 15
    private var presenceTask: Task<Void, Never>?
    private var lastBeat: Date?

    func startPresence() {
        onScreen = true
        guard presenceTask == nil, !SRDemo.isOn else { return }
        presenceTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                await self.beat()
                try? await Task.sleep(for: .seconds(ChatStore.presenceEvery))
            }
        }
    }

    func stopPresence() {
        presenceTask?.cancel()
        presenceTask = nil
        lastBeat = nil
        // Nobody is looking: stop asking about a turn elsewhere. The line
        // stays, and the next foreground's `rejoin()` asks again.
        onScreen = false
        elsewhereTask?.cancel()
        elsewhereTask = nil
        // A gate's stream was held only because the phone was open. It is not
        // now, so let it go: the server's nudge goes out as it used to.
        if gateOnStream {
            gateOnStream = false
            stop()
        }
    }

    /// At a gate, keep the stream: the beats, not the socket, now tell the
    /// server the phone is open.
    private var keepsStreamAtGate: Bool { JkaiLive.shared.features.presence && presenceTask != nil }

    private func beat() async {
        guard JkaiLive.shared.features.presence, AccessStore.shared.viewingAs == nil, client.isPaired else { return }
        guard let body = try? JSONEncoder().encode(["conversationId": conversationId, "surface": "ios"]) else { return }
        lastBeat = Date()
        _ = try? await client.call("api/workflows/orchestrator/chat/presence", method: "POST", body: body)
    }

    /// A turn this phone started, still running when the app was killed or
    /// the thread closed: pick it up again. Only when the server cannot be
    /// asked (`rejoin()`).
    ///
    /// Only when the thread ends with the question — if the answer is already
    /// there, the turn finished and there is nothing to rejoin. It is replayed
    /// from its first frame into a fresh bubble, which is safe because the
    /// bubble is new; a gate in that replay is held until the replay settles
    /// (`GateHold`), so one answered at the desk meanwhile is not shown again.
    private func rejoinIfRunning() {
        guard !sending, jobId == nil, !SRDemo.isOn, let entry = activeTurns.entry(for: conversationId) else { return }
        guard let last = foot, last.isUser else {
            activeTurns.clear(conversationId, jobId: entry.jobId)
            return
        }
        sending = true
        activity = TurnActivity()
        activity.status = "Picking the turn back up…"
        liveBubbleId = addBubble(for: entry.jobId)
        livePage = nil
        checklist = nil
        jobId = entry.jobId
        streamResume = TurnStreamResume()
        behind = []
        dropHeld()
        moves += 1
        rejoining = true
        streamTick &+= 1
        listen(to: entry.jobId)
    }

    private func listen(to job: String) {
        streamTask?.cancel()
        streamTask = Task { [weak self] in
            await self?.follow(job)
        }
    }

    /// What a connection's frames came to.
    private enum Stop {
        /// `done` or `error`: the turn is over and `finish` has run.
        case finished
        /// A gate: the turn waits on an answer and the stream is let go.
        case parked
        case failed(TurnStreamFailure)
    }

    /// Connect, read, and — on a drop — wait and connect again from the last
    /// frame handled, until the turn ends, waits on a gate, or is gone.
    private func follow(_ job: String) async {
        while !Task.isCancelled {
            let stop = await connect(job)
            if Task.isCancelled { return }
            switch stop {
            case .finished, .parked:
                streamTask = nil
                return
            case .failed(let failure):
                switch streamResume.next(after: failure) {
                case .reconnect(let wait):
                    if !gateOnStream, heldGates.isEmpty {
                        activity.status = "Reconnecting…"
                        streamTick &+= 1
                    }
                    try? await Task.sleep(for: .seconds(wait))
                case .reload:
                    await jobGone()
                    return
                case .expired:
                    finish(with: "This iPhone needs pairing again.")
                    streamTask = nil
                    return
                case .fail(let reason):
                    finish(with: reason)
                    streamTask = nil
                    return
                case .wait:
                    // Out of tries for now, and the turn may well still be
                    // running. Keep it — `resume()` picks it up from here when
                    // the app or the screen comes back.
                    activity.status = "Waiting for the connection…"
                    streamTick &+= 1
                    streamTask = nil
                    return
                }
            }
        }
    }

    /// One connection.
    private func connect(_ job: String) async -> Stop {
        // Whether the server answered, and whether it said anything after
        // that: a timeout with the first and not the second is `.silent`.
        var opened = false
        var heardSomething = false
        do {
            let stream = try client.stream(jobId: job, after: streamResume.lastEventId)
            for try await frame in stream {
                if Task.isCancelled { return .parked }
                let type = frame.json["type"] as? String ?? ""
                if TurnStreamResume.isKeepalive(type) { opened = true } else { heardSomething = true }
                switch handle(frame) {
                case .more: continue
                case .finished: return .finished
                case .parked: return .parked
                case .gone: return .failed(.jobGone)
                }
            }
            return .failed(.closedEarly)
        } catch is CancellationError {
            return .parked
        } catch SiteError.expired {
            return .failed(.expired)
        } catch SiteError.status(let code, _) {
            return .failed(.status(code))
        } catch {
            let ns = error as NSError
            if ns.domain == NSURLErrorDomain && ns.code == NSURLErrorCancelled { return .parked }
            if ns.domain == NSURLErrorDomain && ns.code == NSURLErrorTimedOut && opened && !heardSomething { return .failed(.silent) }
            if TurnStreamResume.isNetwork(domain: ns.domain, code: ns.code) { return .failed(.network) }
            return .failed(.other(error.localizedDescription))
        }
    }

    private enum FrameOutcome { case more, finished, parked, gone }

    private func handle(_ frame: SiteClient.StreamFrame) -> FrameOutcome {
        // A frame at or before the resume point was handled on an earlier
        // connection. Handling it again is how a reconnect doubles the text.
        guard streamResume.accept(frame.id) else { return .more }
        guard let type = frame.json["type"] as? String else { return .more }
        if TurnStreamResume.isJobGone(type: type, message: frame.json["message"] as? String) { return .gone }

        // Answered from this phone already, and said again because the stream
        // was picked up from before the answer.
        if GateHold.gates.contains(type), answered(GateHold.card(frame.json)) { return .more }

        // A gate held open on the stream, answered somewhere else (the desk,
        // another phone): the turn is moving again, so the card goes and a
        // fresh bubble takes what follows.
        if gateOnStream {
            behind = GateHold.waiting(behind, after: frame.json)
            if GateHold.isPast(frame.json, card: cardId) {
                gateOnStream = false
                if !behind.isEmpty, let job = jobId {
                    // There is another behind it: let go, and put that up.
                    let card = cardId
                    Task { await taken(job, card) }
                    return .parked
                }
                openBubbleAfterGate()
            } else if GateHold.gates.contains(type) {
                // A second question while the first is still up. One at a
                // time: it comes again once the first is answered.
                streamResume.putBack(frame.id)
                gateOnStream = false
                return .parked
            } else if type != "panel" && type != "steps" {
                // Another tool, still at work beside the card.
                return .more
            }
        }

        // A question waits a moment before it goes up, for the stream to show
        // whether the turn moved on past it.
        if GateHold.gates.contains(type) {
            let question = ActiveTurnProbe.OpenGate(kind: type, id: "", payload: frame.data, seq: frame.id)
            heldGates = GateHold.waiting(heldGates, after: frame.json, question: question)
            holdGate()
            return .more
        }
        if !heldGates.isEmpty {
            heldGates = GateHold.waiting(heldGates, after: frame.json)
            if heldGates.isEmpty { dropHeld() }
        }
        if type == "done" || type == "error", let job = jobId { seenOut.insert(job) }

        switch type {
        case "connected":
            return .more

        case "token":
            if let delta = frame.json["delta"] as? String { appendToLiveBubble(delta) }

        case "replace_bubble":
            // A revision, not an append: the model rewrote the answer.
            if let content = frame.json["content"] as? String { setLiveBubble(content) }

        case "thinking":
            if let delta = frame.json["delta"] as? String { activity.thinking += delta }

        case "status":
            activity.status = frame.json["text"] as? String

        case "heartbeat":
            activity.status = frame.json["summary"] as? String

        case "steps":
            // Whole each time, so the last one is the list.
            checklist = TurnChecklist(frame.json) ?? checklist
            if liveBubbleId != nil { activity.checklist = checklist }

        case "tool_start":
            let tool = frame.json["tool"] as? String
            activity.steps.append(ToolStep(
                tool: tool,
                status: "running",
                summary: frame.json["summary"] as? String
            ))

        case "tool_result":
            let tool = frame.json["tool"] as? String
            let status = frame.json["status"] as? String
            let summary = frame.json["summary"] as? String
            // Close the matching open step rather than appending a second row
            // for the same call.
            if let index = activity.steps.lastIndex(where: { $0.tool == tool && $0.status == "running" }) {
                activity.steps[index] = ToolStep(tool: tool, status: status, summary: summary ?? activity.steps[index].summary)
            } else {
                activity.steps.append(ToolStep(tool: tool, status: status, summary: summary))
            }

        case "panel":
            // The desk, live: one op on this turn's page (`PanelReducer`).
            // An op this build cannot read is a no-op.
            guard let op = try? JSONDecoder().decode(PanelFrame.self, from: frame.data).op, op != .ignored else { return .more }
            livePage = PanelReducer.apply(livePage, op)
            setLivePanel(PanelReducer.shown(livePage))

        case "done":
            let result = frame.json["result"] as? [String: Any] ?? [:]
            // `message` is what the server saved; `reply`/`content` are older
            // and demo shapes. The saved text wins over what was streamed.
            if let reply = Self.text(result, "message", "reply", "content") {
                setLiveBubble(reply)
            }
            switch PanelReducer.final(fromResult: result) {
            case .keep: break
            case .none:
                livePage = nil
                setLivePanel(nil)
            case .page(let page):
                setLivePanel(PanelReducer.shown(page))
            }
            if let steps = result["steps"] as? [String: Any] { checklist = TurnChecklist(steps) ?? checklist }
            if let id = liveBubbleId, let index = messages.firstIndex(where: { $0.id == id }) {
                messages[index].moves = result["next"] as? [String]
            }
            let job = jobId
            finish(with: nil)
            Task { await refreshAfterTurn(job) }
            return .finished

        case "error":
            let job = jobId
            finish(with: frame.json["message"] as? String ?? "That turn failed.")
            // Another message may have taken its place, sent at the desk or
            // from another phone. Nothing else will say so: that turn began,
            // and asked what it asks, while this one was still up.
            Task { await rejoin(besides: job) }
            return .finished

        default:
            return .more
        }
        return .more
    }

    private static func text(_ result: [String: Any], _ keys: String...) -> String? {
        for key in keys {
            if let value = result[key] as? String, !value.isEmpty { return value }
        }
        return nil
    }

    private var cardShown: Bool { plan != nil || clarify != nil || approval != nil || keyAsk != nil || blocked != nil }

    /// Which card is up, as its answer names it.
    var cardId: String? { plan?.planId ?? clarify?.clarifyId ?? approval?.confirmId ?? keyAsk?.requestId }

    /// The card for a gate frame — from the stream, or the server's `openGate`.
    /// A plan, a question, an approval and a key are answered on the phone. A
    /// frame this app cannot read falls back to the desk card, which names
    /// what the desk must answer, rather than to nothing: that stops a turn
    /// hanging silently with a spinner that never resolves.
    private func showGate(_ json: [String: Any]) {
        let type = json["type"] as? String ?? ""
        if type == "plan", let gate = PlanGate(json) {
            plan = gate
        } else if type == "clarify", let gate = ClarifyGate(json) {
            clarify = gate
        } else if type == "confirm", let gate = ApprovalGate(json) {
            approval = gate
        } else if type == "secret_request", let ask = KeyAsk(frame: json) {
            keyAsk = ask
        } else {
            blocked = BlockedTurn(kind: type, detail: (json["prompt"] as? String) ?? "")
        }
    }

    /// Believe the questions that are held once the stream has been quiet for a
    /// moment, and put the first of them up.
    ///
    /// What happens to the stream then depends on the server.
    ///
    /// WITHOUT PRESENCE (`features.presence` off, or an older site): LET GO OF
    /// IT. The site escalates a stalled turn to WhatsApp after a fifteen-second
    /// grace period, and it skips the ping if anything still holds the job's
    /// SSE stream open. A phone sitting on this card IS that subscriber — so
    /// the one case where you most need to be told, a turn waiting on an
    /// answer, was the one case where nothing told you. Dropping the socket
    /// takes the subscriber count to zero inside the grace window, the
    /// escalation fires, and the message carries the link. The turn is
    /// unaffected; it was already waiting.
    ///
    /// WITH PRESENCE: KEEP IT. The site now decides on the phone's presence
    /// beats, not on the socket: while this screen is open and beating, the
    /// nudge is held (you are looking at the card); once the beats stop — the
    /// screen closed, the phone pocketed — it goes out within about thirty
    /// seconds. Holding the stream means a gate answered at the desk carries
    /// straight on here (`gateOnStream` in `handle`), and `stopPresence()` lets
    /// the stream go the moment the beats stop.
    private func holdGate() {
        gateTimer?.cancel()
        let wait = rejoining ? GateHold.settle : GateHold.pause
        gateTimer = Task { [weak self] in
            try? await Task.sleep(for: .seconds(wait))
            guard !Task.isCancelled, let self else { return }
            let open = self.heldGates.filter { !self.answered($0.card) }
            self.heldGates = []
            self.gateTimer = nil
            guard let gate = TurnRejoin.first(open, pressed: self.pressed) else { return }
            self.behind = open.filter { $0 != gate }
            self.showGate(gate.frame)
            self.park()
            if self.keepsStreamAtGate {
                self.gateOnStream = true
                return
            }
            self.stop()
            // On a slow line its answer may still be on the way. The server
            // knows whether it has one.
            await self.rejoin()
        }
    }

    private func dropHeld() {
        gateTimer?.cancel()
        gateTimer = nil
        heldGates = []
    }

    /// Whether this phone has answered it. (A demo's cards share an id.)
    private func answered(_ card: String?) -> Bool { !SRDemo.isOn && AnsweredCards.has(card) }

    /// The server has let this job go — finished and cleared, or lost to a
    /// restart. The thread has whatever it saved, so read that.
    private func jobGone() async {
        flushTokens()
        // What the turn had said: the bubble's streamed text, or the server's
        // partial text from when the phone attached, whichever is longer.
        let streamed = liveBubbleId.flatMap { id in messages.first { $0.id == id }?.content } ?? ""
        let partial = [streamed, attachedPartial ?? ""].max { $0.count < $1.count } ?? ""
        attachedPartial = nil
        // A card held open on the stream is moot with the job gone, and so is
        // any that was still to come up.
        gateOnStream = false
        clearCards()
        behind = []
        dropHeld()
        moves += 1
        let job = jobId
        if let job { activeTurns.clear(conversationId, jobId: job) }
        jobId = nil
        sending = false
        streamTask = nil
        if let id = liveBubbleId { messages.removeAll { $0.id == id && $0.content.isEmpty } }
        liveBubbleId = nil
        livePage = nil
        checklist = nil
        activity = TurnActivity()
        rejoining = false
        streamTick &+= 1
        await load()
        // Lost before anything was saved (a restart on a site without the
        // durable record, another slot): keep what it had said on screen
        // rather than leave the question looking unanswered.
        if !partial.isEmpty, foot?.isUser == true {
            adrift = [addBubble(for: job, saying: partial)]
            streamTick &+= 1
        }
        // A message from the desk may have taken its place meanwhile.
        await rejoin(besides: job)
    }

    /// Deltas not yet in the bubble. Each one used to publish `messages`,
    /// which re-renders the thread: a fast model sends forty a second.
    private var tokenBuffer = ""
    private var tokenFlush: Task<Void, Never>?

    private func appendToLiveBubble(_ delta: String) {
        tokenBuffer += delta
        guard tokenFlush == nil else { return }
        tokenFlush = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(75))
            guard !Task.isCancelled else { return }
            self?.flushTokens()
        }
    }

    /// Into the bubble now. Before anything else reads or replaces it.
    private func flushTokens() {
        tokenFlush?.cancel(); tokenFlush = nil
        let text = tokenBuffer
        tokenBuffer = ""
        guard !text.isEmpty, let id = liveBubbleId, let index = messages.firstIndex(where: { $0.id == id }) else { return }
        messages[index].content += text
        streamTick &+= 1
    }

    private func setLiveBubble(_ content: String) {
        tokenBuffer = ""; tokenFlush?.cancel(); tokenFlush = nil
        guard let id = liveBubbleId, let index = messages.firstIndex(where: { $0.id == id }) else { return }
        messages[index].content = content
        streamTick &+= 1
    }

    /// The live answer's desk page, which the drawer pages to while it fills.
    private func setLivePanel(_ page: PanelPage?) {
        guard let id = liveBubbleId, let index = messages.firstIndex(where: { $0.id == id }) else { return }
        guard messages[index].panel != page else { return }
        messages[index].panel = page
    }

    /// The bubble the stream is writing into, for the desk to follow.
    var liveMessageId: String? { liveBubbleId }

    /// Put a turn down without calling it finished.
    ///
    /// NOT `finish(with:)`. That one writes "*(no reply)*" into an empty bubble,
    /// which is the right thing to say about a turn that ended with nothing and
    /// exactly the wrong thing to say about one that is still waiting on you.
    /// It also plays the success haptic. Here the placeholder is removed and
    /// the card takes its place.
    private func park() {
        flushTokens()
        sending = false
        if let id = liveBubbleId { messages.removeAll { $0.id == id && $0.content.isEmpty } }
        liveBubbleId = nil
        activity = TurnActivity()
        rejoining = false
        moves += 1
        streamTick &+= 1
    }

    private func finish(with error: String?) {
        flushTokens()
        sending = false
        moves += 1
        if let job = jobId { activeTurns.clear(conversationId, jobId: job) }
        jobId = nil
        rejoining = false
        gateOnStream = false
        attachedPartial = nil
        dropHeld()
        // The steps taken stay attached to the finished bubble; the thinking and
        // the status line do not, because they described a turn that is over.
        if let id = liveBubbleId, let index = messages.firstIndex(where: { $0.id == id }) {
            messages[index].toolSteps = activity.steps
            messages[index].checklist = checklist
            if messages[index].content.isEmpty {
                if error != nil, activity.steps.isEmpty, messages[index].panel == nil {
                    messages.remove(at: index)
                } else {
                    messages[index].content = "*(no reply)*"
                }
            }
        }
        activity = TurnActivity()
        liveBubbleId = nil
        livePage = nil
        checklist = nil
        streamTick &+= 1
        if let error {
            message = error
            SRHaptic.bad()
        } else {
            // The one haptic that is worth it: an answer that finished while
            // the phone was in a pocket. Nothing fires per token — a buzzing
            // pocket for ninety seconds is a bug, not a flourish.
            SRHaptic.ok()
        }
    }

    /// Re-read the thread so the local bubbles are replaced by the server's rows
    /// with their real ids. Without it, a second send in the same session builds
    /// on optimistic state the server never confirmed.
    private func refreshAfterTurn(_ job: String?) async {
        try? await Task.sleep(for: .milliseconds(600))
        await load()
        // The desk's next message may be at work already, or asking something.
        // The channel said so while this turn was still up, and says it once.
        await rejoin(besides: job)
    }

    /// Drop the stream without telling the server. Used when the screen closes —
    /// the turn keeps running and is picked up again by `resume()`, from the
    /// last frame handled.
    func stop() {
        streamTask?.cancel()
        streamTask = nil
    }

    /// Pick a dropped stream back up: the screen back on top, the app back in
    /// the foreground, or the connection given up on for a while.
    ///
    /// `stop()` and a run of failed reconnects both keep `jobId` and the
    /// resume point, so this is a reconnect rather than a restart — the server
    /// honours `Last-Event-ID` and replays only what was missed. Replaying the
    /// whole buffer into a handler that APPENDS is what silently doubled every
    /// bubble on the web client, which is why that header exists at all.
    ///
    /// A no-op unless a turn is actually in flight.
    func resume() {
        guard sending, streamTask == nil, let job = jobId else { return }
        streamResume.restart()
        listen(to: job)
    }

    // MARK: - Answering a gate

    /// Yes or no to an approval. A yes asks for Face ID first; backing out of
    /// that leaves the card as it was.
    func answerApproval(_ yes: Bool) async {
        guard let gate = approval, let job = jobId, !answering else { return }
        var proof: PresenceProof?
        if yes {
            answering = true
            defer { answering = false }
            do {
                proof = try await Presence.shared.prove(
                    PresenceStatement.confirm,
                    PresenceStatement.confirmSubject(jobId: job, confirmId: gate.confirmId),
                    reason: gate.title
                )
            } catch Presence.Failure.cancelled {
                return
            } catch {
                message = error.localizedDescription
                SRHaptic.bad()
                return
            }
            // Answered elsewhere, or a different card, while the prompt was up.
            guard approval == gate, jobId == job else { return }
        }
        await acknowledge(.confirm(id: gate.confirmId, approved: yes, presence: proof))
    }

    func answerPlan(_ decision: String, adjustment: String?) async {
        guard let gate = plan else { return }
        await acknowledge(.plan(id: gate.planId, decision: decision, adjustment: adjustment))
    }

    func answerClarify(_ answers: [String: String]) async {
        guard let gate = clarify else { return }
        await acknowledge(.clarify(id: gate.clarifyId, answers: answers))
    }

    /// How the private form was left. A key goes to the site's store and the
    /// site tells the turn, so unlike the other cards there is no answer to
    /// send from here: only the turn to pick back up.
    func keyAnswered(_ ask: KeyAsk, _ outcome: KeyOutcome) async {
        guard keyAsk == ask else { return }
        guard outcome != .cancelled else {
            // Closed with nothing said. If that is because the site would not
            // take it any more, this finds out and the card goes.
            await rejoin()
            return
        }
        AnsweredCards.note(ask.requestId)
        guard let job = jobId else { return }
        letGo()
        await taken(job, ask.requestId)
    }

    /// No, from the card itself. Needs nothing: stopping something is safe.
    func rejectKey() async {
        guard let ask = keyAsk, !answering else { return }
        message = nil
        answering = true
        defer { answering = false }
        do {
            _ = try await KeyPost.send(.refusing(ask))
            await keyAnswered(ask, .refused)
        } catch {
            message = error.localizedDescription
            SRHaptic.bad()
            // Answered somewhere else, or the turn stopped waiting.
            if case SiteError.status(let code, _) = error, code == 404 || code == 409, let job = jobId {
                letGo()
                await tooLate(job, ask.requestId, saying: error.localizedDescription)
            }
        }
    }

    /// Send the answer, then pick the turn back up where it stopped.
    ///
    /// The job id and the last event id survived `park()` and `stop()` for
    /// exactly this: the reconnect replays only what came after the gate.
    private func acknowledge(_ ack: GateAck) async {
        guard let job = jobId, !answering else { return }
        let card = cardId
        // Whatever was said about the last answer is not about this one.
        message = nil
        answering = true
        defer { answering = false }
        letGo()
        do {
            let _: EmptyReply = try await client.send(GateAck.path(jobId: job), method: "PATCH", body: try JSONEncoder().encode(ack))
        } catch SiteError.status(let code, _) where code == 404 {
            await tooLate(job, card)
            return
        } catch {
            // The site did not believe the yes: its words say why, and the key
            // is offered again before the next try.
            if case SiteError.status(403, _) = error, ack.isConfirm { Presence.shared.refused() }
            message = error.localizedDescription
            SRHaptic.bad()
            return
        }
        AnsweredCards.note(ack.id)
        await taken(job, card)
    }

    /// A stream held open at a card would start delivering the turn's next
    /// frames the moment the answer lands, into a second bubble. Let it go: the
    /// next connection picks up from the same place.
    private func letGo() {
        guard gateOnStream else { return }
        gateOnStream = false
        stop()
    }

    /// The site has an answer to the card that is up. With others behind it,
    /// the server is asked first which of those have been answered elsewhere.
    private func taken(_ job: String, _ card: String?) async {
        let probe = behind.isEmpty ? nil : await probeActive()
        guard stillUp(job, card) else { return }
        goOn(job, probe)
    }

    /// The server was not waiting for that answer: the card was answered
    /// somewhere else, or the turn gave up on it. The turn may well be running
    /// still, and then it is followed on from here.
    private func tooLate(_ job: String, _ card: String?, saying words: String = "That was already answered, or the turn stopped waiting.") async {
        let probe = await probeActive()
        guard stillUp(job, card) else { return }
        if let probe, probe.liveJob == job {
            // This is the slot that holds the turn, so it is done with.
            AnsweredCards.note(card)
            message = words
            goOn(job, probe)
            return
        }
        // Over, or on the site's other slot, or there is nobody to ask: what
        // the thread saved, and whatever is running now.
        clearCards()
        moves += 1
        activeTurns.clear(conversationId, jobId: job)
        jobId = nil
        await load()
        await rejoin()
        // Reading the thread again takes the banner down.
        if message == nil { message = words }
    }

    /// Whether this card is still up and nothing else has moved the turn on,
    /// after waiting for the site.
    private func stillUp(_ job: String, _ card: String?) -> Bool {
        jobId == job && cardId == card && !sending && streamTask == nil
    }

    /// The card that was up is done with: the next the stream has gone by, or
    /// the stream itself, which brings whatever comes after.
    private func goOn(_ job: String, _ probe: ActiveTurnProbe?) {
        let open = TurnRejoin.unasked(behind, probe, jobId: job, place: streamResume.lastEventId, answered: { self.answered($0) })
        guard let next = TurnRejoin.first(open, pressed: pressed) else {
            continueTurn(job)
            return
        }
        behind = open.filter { $0 != next }
        putUp(next, job)
    }

    /// Approve was pressed on the notification for another question than the
    /// one that is up. The turn is waiting on both: that one goes first, and
    /// this one is put up again after it.
    func bringUp(_ card: String) async {
        pressed = card
        let at = moves
        guard let job = jobId, let up = cardId, up != card, !answering, !answered(card),
              let probe = await probeActive(), moves == at, !answering, probe.liveJob == job, probe.listsAll,
              let gate = probe.openGates.first(where: { $0.card == card }) else { return }
        letGo()
        behind = TurnRejoin.unasked([], probe, jobId: job, place: streamResume.lastEventId, answered: { $0 == card || self.answered($0) })
        putUp(gate, job)
    }

    /// One question in place of another, the turn still stopped.
    private func putUp(_ gate: ActiveTurnProbe.OpenGate, _ job: String) {
        clearCards()
        showGate(gate.frame)
        moves += 1
        streamTick &+= 1
        if keepsStreamAtGate {
            gateOnStream = true
            listen(to: job)
        }
    }

    private func clearCards() {
        plan = nil
        clarify = nil
        approval = nil
        keyAsk = nil
        blocked = nil
    }

    /// A gate answered (here or elsewhere): the card goes, a fresh bubble
    /// takes what follows, and the stream reconnects from where it stopped.
    private func continueTurn(_ job: String) {
        gateOnStream = false
        behind = []
        openBubbleAfterGate()
        listen(to: job)
    }

    private func openBubbleAfterGate() {
        clearCards()
        moves += 1
        sending = true
        // The question was one step of the turn; the list it belongs to stays.
        activity = TurnActivity(checklist: checklist)
        liveBubbleId = addBubble(for: jobId)
        streamTick &+= 1
    }

    /// A bubble at the foot of the thread, for what a turn has said or says
    /// next. Which turn is not known yet while its message is being sent. A
    /// message that never went is not what it answers, and stays below it.
    @discardableResult
    private func addBubble(for job: String?, saying text: String = "") -> String {
        let id = "local-assistant-\(UUID().uuidString)"
        let last = messages.last.map { notGone && $0.id == failedSend?.bubbleId } ?? false
        messages.insert(ChatMessage.pending(id: id, role: "assistant", content: text), at: messages.count - (last ? 1 : 0))
        turnOf[id] = job
        return id
    }

    // MARK: - Voice notes

    /// Upload a recording and send it as its own turn.
    ///
    /// Transcribed on the phone first (`VoiceTranscriber`): the words are the
    /// turn, so the model reads what was said and the thread is titled by it.
    /// The transcript also rides the upload, where the site files it as the
    /// audio's reading — without that, the site would try to transcribe the
    /// file itself and tell the model it "could not be read". With no words
    /// (no permission, silence), the note goes as "Voice note" and audio.
    func sendVoiceNote(_ data: Data) async {
        guard !sending else { return }
        transcribing = true
        let transcript = await VoiceTranscriber.transcribe(data)
        transcribing = false
        var fields = ["conversationId": conversationId]
        if let transcript { fields["transcript"] = transcript }
        do {
            let row: ChatAttachment = try await client.upload(
                "api/native/chat/attachments",
                file: data,
                filename: "Voice note \(Self.photoStamp.string(from: Date())).m4a",
                mimeType: "audio/mp4",
                fields: fields
            )
            await send(transcript ?? "Voice note", extra: [row])
        } catch {
            message = error.localizedDescription
            SRHaptic.bad()
        }
    }

    func cancel() async {
        guard let job = jobId else { return }
        stop()
        let _: EmptyReply? = try? await client.send(
            "api/workflows/orchestrator/chat?jobId=\(job)",
            method: "DELETE"
        )
        finish(with: "Stopped.")
    }
}

/// A body we do not read. `send` needs a Decodable and some endpoints answer
/// with a shape this app has no use for.
struct EmptyReply: Decodable {}

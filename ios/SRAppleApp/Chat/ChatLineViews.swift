import SwiftUI

// Chat, drawn as Home is (John, 2026-12-22): a sentence, then one line. On the
// Chat page it leaves jkai and runs down through the questions worth asking and
// the day's threads; inside a conversation it links what you asked, what was
// looked up and the answer. `ChatLine` decides all of the words.

/// What the app knows about today, for Chat to open on: the same facts Home
/// ranks, from the same stores. Whoever draws from it observes them.
@MainActor
enum ChatDay {
    static func facts(now: Date = Date(), games: GamesStore) -> HomeBriefing.Facts {
        HomeFacts.gather(now: now, health: TodayStore.shared.payload?.health, rings: ActivityRingsStore.shared.rings,
                         news: TodayStore.shared.payload?.news, household: FamilyStore.current?.view,
                         flows: FlowAttentionStore.shared, games: games)
    }

    /// Whose phone this is, for the sentence.
    static var name: String? { FamilyStore.current?.view?.people.first(where: \.isSelf)?.name }

    /// The pages this person can be sent to from an answer.
    static var pages: Set<ChatPage> {
        let access = AccessStore.shared
        var pages: Set<ChatPage> = []
        if AccessStore.ownerSite { pages.formUnion([.health, .coach, .goals, .sleep, .activities]) }
        if access.allows(.family) { pages.insert(.family) }
        if access.familyBoards { pages.insert(.tasks) }
        if access.current.owner || access.current.family { pages.insert(.trips) }
        if access.drive && !SRDemo.isOn { pages.insert(.drive) }
        if access.allows(.flows) { pages.insert(.flows) }
        if access.allows(.news) { pages.insert(.news) }
        return pages
    }

    static func open(_ page: ChatPage, _ router: Router) {
        switch page {
        case .health: router.show(.health)
        case .coach:
            router.show(.health)
            router.push(HealthRoute.coach, on: .health)
        case .goals:
            router.show(.health)
            router.push(HealthRoute.goals, on: .health)
        case .sleep:
            router.show(.health)
            router.push(HealthRoute.sleep, on: .health)
        case .activities:
            router.show(.health)
            router.push(HealthRoute.activities, on: .health)
        case .family: router.show(.family)
        case .tasks: router.openFamilyPage(.tasks)
        case .trips: router.openTrips()
        case .drive: router.openDrive(DriveLink(space: .mine))
        case .flows: router.show(.flows)
        case .news: router.show(.news)
        }
    }
}

/// The colours the line runs through on the Chat page and in a thread: the
/// look's own where it has some, as on every other page.
enum ChatInk {
    static var page: [Color] { SRPaint.current.thread ?? [SR.Hue.chat.onPage, SR.accent, SR.Hue.messages.onPage] }
    static var family: [Color] { SRPaint.current.thread ?? [SR.Hue.messages.onPage, SR.Hue.family.onPage, SR.accent] }
    /// One turn's short length of it: from what you asked to jkai's answer.
    static var turn: [Color] { [SR.accent, SR.Hue.chat.onPage] }
}

// MARK: - The page

/// Where the line starts: somewhere to write. It looks like the box it opens.
struct ChatOpenRow: View {
    let title: String
    let icon: String
    let hue: SR.Hue
    let span: LineSpan
    let ramp: [Color]

    var body: some View {
        SRLineRow(mark: .symbol(icon, hue), span: span, ramp: ramp) {
            HStack(spacing: 10) {
                Text(title)
                    .font(SR.Text.body(17))
                    .foregroundStyle(SR.inkSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 0)
                Image(systemName: "square.and.pencil")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(SR.accent)
                    .accessibilityHidden(true)
            }
        }
        .background {
            Color.clear
                .srGlass(.paper, in: Capsule())
                .padding(.horizontal, 12)
                .padding(.vertical, 3)
        }
    }
}

/// A fold of older threads: a tap away, and shut to begin with.
struct ChatFoldRow: View {
    let title: String
    let count: String
    let open: Bool
    let span: LineSpan
    let ramp: [Color]

    var body: some View {
        SRLineRow(mark: .ring(SR.inkGhost), span: span, ramp: ramp) {
            HStack(spacing: 8) {
                Text(title)
                    .font(SRType.rounded(17, .bold, .headline))
                    .foregroundStyle(SR.inkSecondary)
                Spacer(minLength: 0)
                Text(count)
                    .font(SRType.rounded(18, .heavy, .headline).monospacedDigit())
                    .foregroundStyle(SR.inkMuted)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(SR.inkGhost)
                    .rotationEffect(.degrees(open ? 90 : 0))
                    .accessibilityHidden(true)
            }
        }
    }
}

// MARK: - The family's side

/// The family, on a line of their own: somewhere to write to everyone, the
/// newest few conversations, the bat phone, and the lines one tap sends.
struct ChatFamilySide: View {
    @ObservedObject private var family = FamilyMessagesStore.shared
    @EnvironmentObject private var router: Router

    var body: some View {
        let threads = Array(family.thread.suffix(3).reversed())
        let faces = FamilyFaces()
        // Writing, the threads, a heading, the bat phone, a heading, the lines.
        let quick = FamilyQuickList.lines()
        let count = 1 + threads.count + 2 + 1 + quick.count
        let spans = LineSpan.run(later: Array(repeating: false, count: count))
        let after = 1 + threads.count
        let ramp = ChatInk.family

        SRLead(sentence: ChatLine.family(unread: family.unreadCount, latest: family.latestLine, ago: family.lastActivityISO.map(Self.ago),
                                         known: family.feed != nil),
               identifier: "chat-family-sentence")
            .padding(.horizontal, 24)
            .padding(.top, 8)
            .padding(.bottom, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .srInkRow(poster: 0)

        Button {
            SRHaptic.tap()
            router.chat.append(FamilyPage.messages)
        } label: {
            ChatOpenRow(title: "Message the family", icon: "person.2.wave.2.fill", hue: .messages, span: spans[0], ramp: ramp)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Message the family")
        .accessibilityIdentifier("thread-msg-family")
        .srInkRow(poster: 0)

        ForEach(Array(threads.enumerated()), id: \.element.id) { index, message in
            let stop = stop(message, faces: faces)
            Button {
                SRHaptic.tap()
                router.openFamilyPage(.messages, thread: message.id)
            } label: {
                SRStopRow(stop: stop, span: spans[1 + index], ramp: ramp)
            }
            .buttonStyle(.plain)
            .accessibilityLabel([stop.title, stop.figure, stop.detail].compactMap { $0 }.joined(separator: ", "))
            .accessibilityHint("Opens the conversation")
            .accessibilityIdentifier("thread-family-\(message.id)")
            .srInkRow(poster: 1)
        }

        SRLineHeading(text: "If you need them", span: spans[after], ramp: ramp)
            .srInkRow(poster: 2)
        BatPhoneButton(size: .line(spans[after + 1], ramp))
            .srInkRow(poster: 2)
        SRLineHeading(text: "One tap sends to everyone", span: spans[after + 2], ramp: ramp)
            .srInkRow(poster: 2)
        FamilyQuickList(lines: quick, spans: Array(spans.suffix(quick.count)), ramp: ramp, identifier: "threads-quick")
            .srInkRow(poster: 2)
        Text("You have five seconds to undo one.")
            .font(SR.Text.secondary(13))
            .foregroundStyle(SR.inkMuted)
            .padding(.leading, SRLine.words)
            .padding(.trailing, SRLine.trailing)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .srInkRow(poster: 2)
    }

    /// One conversation: who started it, what was said last, and when. Its
    /// time is lit while there is something in it you have not seen.
    private func stop(_ message: FamilyMessage, faces: FamilyFaces) -> SRStop {
        // Emoji and poll votes are answers, not lines.
        let poll = FamilyPoll.parse(message.body)
        let last = message.replies.last { !$0.reaction && poll?.option(of: $0.body) == nil }
        let who = message.mine ? "You" : FamilyMessagesStore.first(message.fromName)
        let first = poll?.question ?? message.body
        let detail = last.map { "\($0.mine ? "You" : FamilyMessagesStore.first($0.fromName)): \($0.body)" } ?? first
        let unread = family.isUnread(message, since: family.readAt)
        let when = FamilyMessages.when(last?.at ?? message.at)
        return SRStop(mark: .face(id: message.fromId, subject: message.fromSubject, name: message.fromName, faces: faces),
                      title: last == nil ? who : "\(who): \(first)", detail: detail.replacingOccurrences(of: "\n", with: " "),
                      figure: unread ? "New" : when, figureColour: unread ? SR.accentDeep : SR.inkMuted, detailLines: unread ? 2 : 1)
    }

    /// "20 min ago", or "just now", as a sentence says it.
    private static func ago(_ iso: String) -> String {
        guard let date = parseTimestamp(iso) else { return "a while ago" }
        let seconds = Date().timeIntervalSince(date)
        return seconds < 60 ? "just now" : HomeLine.ago(seconds)
    }
}

extension ChatAsk {
    var hue: SR.Hue { source.map { HomeInsightRow.hue($0) } ?? .chat }

    /// As a stop on the line. `asking` while its thread is being made.
    func stop(asking: Bool = false) -> SRStop {
        SRStop(mark: .symbol(icon, hue), title: label, detail: why, figure: asking ? "Asking…" : nil, figureColour: SR.inkMuted, titleLines: 2)
    }
}

extension JkaiRowMark {
    var state: ChatLine.State {
        switch self {
        case .waiting: return .waiting
        case .reply: return .reply
        case .running: return .running
        }
    }
}

extension Conversation {
    var movedAt: Date? { updatedAt.flatMap(parseTimestamp) }

    /// As a stop on the line: filled in while it has something for you.
    func stop(state: ChatLine.State?, now: Date = Date()) -> SRStop {
        let colour: Color
        switch state {
        case .waiting: colour = SR.error
        case .reply: colour = SR.accentDeep
        case .running: colour = SR.accent
        case nil: colour = SR.inkMuted
        }
        let mark: SRStopMark = state != nil ? .dot(colour) : isWhatsApp ? .symbol("phone.bubble", .messages) : .ring(SR.Hue.chat.onPage)
        // The preview only when it says something the title does not: a thread
        // the site has not named yet is TITLED by its last line already.
        let said = oneLinePreview.flatMap { Conversation.clip($0) == displayTitle ? nil : $0 }
        let from = isWhatsApp ? "WhatsApp" : originTag
        return SRStop(mark: mark, title: displayTitle, badge: pinned ? "pin.fill" : nil,
                      detail: [from, said].compactMap { $0 }.joined(separator: " · ").nonEmpty,
                      figure: state?.figure ?? when(now), figureColour: colour, detailLines: state == .reply ? 2 : 1)
    }

    /// "10:12" today, "Mon" or "3 Oct" before it.
    private func when(_ now: Date) -> String? {
        guard let updatedAt, let moved = movedAt else { return nil }
        return Calendar.current.isDate(moved, inSameDayAs: now) ? ChatBubble.clock(updatedAt, now: now) : FamilyMessages.when(updatedAt, now: now)
    }

    /// "Backups, Needs you. Nightly restic to the second box…"
    func spoken(state: ChatLine.State?) -> String {
        let stop = stop(state: state)
        let said: String?
        switch state {
        case .waiting: said = "waiting on you"
        case .reply: said = "new reply"
        case .running: said = "jkai is working on this"
        case nil: said = stop.figure
        }
        let lead = [stop.title, pinned ? "pinned" : nil, said].compactMap { $0 }.joined(separator: ", ")
        return stop.detail.map { "\(lead). \($0)" } ?? lead
    }
}

private extension String {
    var nonEmpty: String? { isEmpty ? nil : self }
}

// MARK: - A conversation's rail

/// Where a turn sits on the conversation's own, slimmer line.
enum ChatRailMark {
    /// What you asked.
    case asked
    /// What jkai went to look at.
    case lookedUp(failed: Bool)
    /// Looking now.
    case working
    /// The answer.
    case answer
    /// It has stopped, and needs you.
    case waiting
}

/// One row of a conversation, on its rail: a question at the top of its line,
/// the answer at the foot of it. Between one answer and the next question
/// there is no line, so what belongs together reads as one piece.
struct ChatRailRow<Content: View>: View {
    let mark: ChatRailMark
    let span: LineSpan?
    @ViewBuilder let content: Content

    /// Where the rail runs, and where the words beside it start.
    static var rail: CGFloat { 22 }
    static var words: CGFloat { rail + 20 }
    static var trailing: CGFloat { 18 }

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            drawn
                .frame(width: 24, height: 24)
                .anchorPreference(key: SRLineAnchors.self, value: .center) { [.init(anchor: $0)] }
            content
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.leading, Self.rail - 12)
        .padding(.trailing, Self.trailing)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(SRSpanBehind(span: span, ramp: ChatInk.turn))
    }

    @ViewBuilder
    private var drawn: some View {
        switch mark {
        case .asked:
            Circle().fill(SR.accent)
                .overlay(Circle().stroke(SR.paper, lineWidth: 2))
                .frame(width: 14, height: 14)
                .accessibilityHidden(true)
        case .lookedUp(let failed):
            Circle().fill(SR.paper)
                .overlay(Circle().strokeBorder(failed ? SR.warn : SR.Hue.chat.onPage, lineWidth: 3))
                .frame(width: 13, height: 13)
                .accessibilityHidden(true)
        case .working:
            ZStack {
                Circle().fill(SR.paper)
                ProgressView().controlSize(.small).tint(SR.Hue.chat.onPage)
            }
            .frame(width: 22, height: 22)
            .accessibilityHidden(true)
        case .answer:
            Image(systemName: "sparkle")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(SR.Hue.chat.onMark)
                .frame(width: 22, height: 22)
                .background(Circle().fill(SR.Hue.chat.mark))
                .overlay(Circle().stroke(SR.paper, lineWidth: 1.5))
                .accessibilityHidden(true)
        case .waiting:
            Circle().fill(SR.error)
                .overlay(Circle().stroke(SR.paper, lineWidth: 2))
                .frame(width: 14, height: 14)
                .accessibilityHidden(true)
        }
    }
}

/// What jkai looked at on the way to an answer, in words, and what it cites:
/// a tap shows each step and whether it worked.
struct ChatLookedUp: View {
    let steps: [ToolStep]
    var sources: [ChatSource] = []
    var checklist: TurnChecklist? = nil
    @State private var open = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if !steps.isEmpty || checklist != nil { looked }
            if open {
                VStack(alignment: .leading, spacing: 10) {
                    if let checklist { TurnChecklistView(checklist: checklist) }
                    if !steps.isEmpty { ToolStepList(steps: steps) }
                }
                .padding(.bottom, 4)
            }
            if !sources.isEmpty { SourcesLine(sources: sources) }
        }
    }

    private var looked: some View {
        let plain = steps.map { ChatLine.Step(tool: $0.tool ?? "", failed: $0.failed) }
        let label = ChatLine.lookedUp(plain) ?? checklist?.summary ?? "", failures = ChatLine.failures(plain)
        return Button {
            SRHaptic.select()
            withAnimation(.snappy) { open.toggle() }
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                words(label, failures: failures)
                    .font(SR.Text.secondary(14))
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(SR.inkMuted)
                    .rotationEffect(.degrees(open ? 90 : 0))
                    .accessibilityHidden(true)
                Spacer(minLength: 0)
            }
            .frame(minHeight: 24)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel([label, failures].compactMap { $0 }.joined(separator: ". "))
        .accessibilityHint(open ? "Hides the steps" : "Shows the steps")
        .accessibilityIdentifier("chat-tool-line")
    }

    private func words(_ label: String, failures: String?) -> Text {
        let looked = Text(label).foregroundColor(SR.inkSecondary)
        guard let failures else { return looked }
        return looked + Text(" · \(failures)").foregroundColor(SR.warn)
    }
}

/// How jkai is going about it: what it said it would do, ticked off as it
/// goes. Nothing on it waits for anybody.
struct TurnChecklistView: View {
    let checklist: TurnChecklist

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let approach = checklist.approach, !approach.isEmpty {
                Text(approach)
                    .font(SR.Text.body(15))
                    .foregroundStyle(SR.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(Array(checklist.steps.enumerated()), id: \.offset) { _, step in
                HStack(alignment: .firstTextBaseline, spacing: 9) {
                    Image(systemName: icon(step.status))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(tint(step.status))
                        .frame(width: 16)
                        .accessibilityHidden(true)
                    Text(step.title)
                        .font(step.status == .doing ? SR.Text.bodyMedium(15) : SR.Text.body(15))
                        .strikethrough(step.status == .skipped)
                        .foregroundStyle(step.status == .doing ? SR.ink : SR.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(step.title), \(word(step.status))")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("chat-checklist")
    }

    private func icon(_ status: TurnChecklist.Status) -> String {
        switch status {
        case .done: return "checkmark.circle.fill"
        case .doing: return "circle.dotted.circle"
        case .skipped: return "minus.circle"
        case .todo: return "circle"
        }
    }

    private func tint(_ status: TurnChecklist.Status) -> Color {
        switch status {
        case .done: return SR.good
        case .doing: return SR.accent
        case .skipped, .todo: return SR.inkMuted
        }
    }

    private func word(_ status: TurnChecklist.Status) -> String {
        switch status {
        case .done: return "done"
        case .doing: return "in progress"
        case .skipped: return "skipped"
        case .todo: return "to do"
        }
    }
}

/// The questions worth asking now, as stops: an empty thread's way in. One tap
/// asks. The site's own come first where it has them (`ServerToday`: built
/// from what is waiting on the desk), then the app's (`ChatLine.asks`).
struct ChatStarters: View {
    let asks: [ChatAsk]
    let ask: (ChatAsk) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Ask about today")
                .font(SRType.rounded(25, .heavy, .title2))
                .foregroundStyle(SR.ink)
                .padding(.horizontal, 24)
                .padding(.bottom, 12)
                .accessibilityAddTraits(.isHeader)
            ForEach(asks) { item in
                Button {
                    SRHaptic.tap()
                    ask(item)
                } label: { SRStopRow(stop: item.stop()) }
                    .buttonStyle(.plain)
                    .accessibilityLabel([item.label, item.why].compactMap { $0 }.joined(separator: ". "))
                    .accessibilityHint("Asks jkai this")
                    .accessibilityIdentifier("chat-ask-\(item.id)")
            }
        }
        .padding(.top, 20)
        .srLine(ChatInk.page)
    }

    /// The server's first, made up to four with the day's own.
    static func asks(server: [PanelAsk], day: [ChatAsk]) -> [ChatAsk] {
        let theirs = server.prefix(ChatLine.askLimit).enumerated().map { index, item in
            ChatAsk(id: "desk-\(index)", label: item.label, prompt: item.detail, icon: "sparkle")
        }
        return Array((theirs + day).prefix(ChatLine.askLimit))
    }
}

/// The two or three things to do with an answer, under it.
struct ChatNextTaps: View {
    let taps: [ChatNext]
    let act: (ChatNext) -> Void

    var body: some View {
        OfflineFlowLayout(spacing: 8, lineSpacing: 8) {
            ForEach(taps) { tap in
                Button {
                    SRHaptic.tap()
                    act(tap)
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: tap.icon)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(SR.accent)
                            .accessibilityHidden(true)
                        Text(tap.label)
                            .font(SR.Text.title(14))
                            .foregroundStyle(SR.ink)
                            .multilineTextAlignment(.leading)
                    }
                    .padding(.horizontal, 13)
                    .padding(.vertical, 7)
                    .frame(minHeight: 36)
                    .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(SR.surface))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(SR.line, lineWidth: 1))
                    .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tap.label)
                .accessibilityHint(hint(tap))
                .accessibilityIdentifier("chat-next-\(tap.id)")
            }
        }
        .padding(.top, 4)
    }

    private func hint(_ tap: ChatNext) -> String {
        switch tap.act {
        case .send: return "Sends this to jkai"
        case .compose: return "Puts the question in the box for you to send"
        case .page: return "Opens the page"
        case .link: return "Opens the link"
        case .desk: return "Opens the desk at this answer"
        }
    }
}

extension ChatMessage {
    /// It went somewhere to answer, or cites something: a row of its own.
    var lookedAtSomething: Bool { !toolSteps.isEmpty || !(sources ?? []).isEmpty || checklist != nil }

    /// There is something of an answer to draw.
    var hasAnswer: Bool { !content.isEmpty || !attachments.isEmpty || !(artifacts ?? []).isEmpty }

    /// Words worth reading aloud, copying or following up: the app's own
    /// "*(no reply)*" for a turn that ended with nothing is not.
    var saysSomething: Bool {
        !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && content != "*(no reply)*"
    }

    /// As the rail sees it. `live` while it is being written: its first row is
    /// then what the turn is doing.
    func turn(live: Bool) -> ChatLine.Turn {
        .init(mine: isUser, looked: live || lookedAtSomething, said: hasAnswer || !live,
              day: createdAt.flatMap(parseTimestamp).map { Calendar.current.startOfDay(for: $0) })
    }

    /// What there is to do with this answer.
    func next(newest: Bool, pages: Set<ChatPage>) -> [ChatNext] {
        guard !isUser, saysSomething else { return [] }
        var answer = ChatLine.Answer(steps: toolSteps.map { .init(tool: $0.tool ?? "", failed: $0.failed) }, text: content, newest: newest)
        answer.moves = moves ?? []
        if let panel, panel.hasContent {
            answer.hasDesk = true
            for action in panel.actions {
                if action.kind == "ask", let ask = action.ask {
                    answer.asks.append(.init(id: action.id, label: action.label, text: ask.composerText))
                } else if action.kind == "link", let href = action.href {
                    answer.links.append(.init(id: action.id, label: action.label, href: href))
                }
            }
        }
        return ChatLine.next(answer, pages: pages)
    }
}

extension PanelPage {
    /// Every button on the page, in order: a group's own blocks with it.
    var actions: [PanelAction] {
        func buttons(_ blocks: [PanelBlock]) -> [PanelAction] {
            blocks.flatMap { block -> [PanelAction] in
                switch block.content {
                case .actions(let items): return items
                case .group(let inner): return buttons(inner)
                default: return []
                }
            }
        }
        return sections.flatMap { buttons($0.blocks) }
    }
}

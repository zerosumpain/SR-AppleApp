import SwiftUI
import UIKit

/// One turn in the transcript, on the conversation's rail (John, 2026-12-22:
/// "the line links question, what jkai looked up and the answer").
///
/// What you asked is a stop: a mark, your words set as its headline, and when.
/// Under it, joined by the line, is what jkai went to look at — in words, the
/// steps a tap away — and at the foot the answer: prose on the page with no
/// bubble round it, and two or three things to do with it. The line stops
/// there, so the next question starts something new.
///
/// Until then this was the web chat's register, a mono byline over each turn
/// (`YOU · 14:02`) and `● 4 tools · on the desk` under it.
struct ChatBubble: View {
    let message: ChatMessage
    /// Each of its rows' own length of the rail (`ChatLine.rail`).
    let spans: [LineSpan]
    /// What the turn is doing, while this answer is being written. An answer
    /// that has it is not read aloud or copied half-finished.
    var activity: TurnActivity? = nil
    /// Nothing asked for this answer, so it says when it came itself.
    var unasked = false
    /// What there is to do with it.
    var next: [ChatNext] = []
    var act: (ChatNext) -> Void = { _ in }
    /// This answer is being read aloud right now.
    var speaking: Bool = false

    var body: some View {
        if message.isUser { question } else { answer }
    }

    // MARK: - The question

    private var question: some View {
        ChatRailRow(mark: .asked, span: spans.first) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    asked
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if let time { stamp(time) }
                }
                attachments(register: .paper)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(time.map { "You asked, \($0)" } ?? "You asked")
    }

    @ViewBuilder
    private var asked: some View {
        if message.content.isEmpty {
            // Only an attachment: it is drawn below.
            Text(message.attachments.count == 1 ? "Sent this" : "Sent these")
                .font(SRType.rounded(18, .bold, .headline))
                .foregroundStyle(SR.inkSecondary)
        } else if ChatLine.headline(message.content) {
            Text(verbatim: message.content)
                .font(SRType.rounded(18, .bold, .headline))
                .foregroundStyle(SR.ink)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        } else {
            MarkdownText(raw: message.content)
        }
    }

    // MARK: - The answer

    private var answer: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let activity {
                ChatRailRow(mark: .working, span: spans.first) { TurnActivityPanel(activity: activity) }
            } else if message.lookedAtSomething {
                ChatRailRow(mark: .lookedUp(failed: message.toolSteps.contains(where: \.failed)), span: spans.first) {
                    ChatLookedUp(steps: message.toolSteps, sources: message.sources ?? [], checklist: message.checklist)
                }
            }
            if activity == nil || message.hasAnswer {
                ChatRailRow(mark: .answer, span: spans.last) { said }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(time.map { "jkai, \($0)" } ?? "jkai")
    }

    /// Prose on the page, the way an answer reads on the desk. Glass around a
    /// long answer would be a box around an essay.
    private var said: some View {
        VStack(alignment: .leading, spacing: 10) {
            if unasked, let time { stamp(time) }
            VStack(alignment: .leading, spacing: 10) {
                if message.content.isEmpty {
                    Text("…")
                        .font(SR.body(16))
                        .foregroundStyle(SR.inkMuted)
                } else {
                    // Not selectable: the long press is the turn's menu (Read
                    // aloud, Copy), and a selectable run inside it would take
                    // the press for itself on most of the answer. Copy is in
                    // the menu.
                    MarkdownText(raw: message.content, selectable: false)
                }

                attachments(register: .paper)

                ForEach(Array((message.artifacts ?? []).enumerated()), id: \.offset) { _, artifact in
                    ArtifactCard(artifact: artifact)
                }

                ForEach(Array((message.factCheck?.found ?? []).prefix(2).enumerated()), id: \.offset) { _, found in
                    ChatFactLine(found: found)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .contextMenu { if hasWords { answerMenu } }
            .accessibilityAction(named: speaking ? "Stop reading" : "Read aloud") { toggleSpeech() }

            if !next.isEmpty { ChatNextTaps(taps: next, act: act) }
        }
    }

    /// An answer worth a menu: finished, and with something in it to read.
    private var hasWords: Bool {
        activity == nil && message.saysSomething
    }

    /// The long press on an answer. Nothing here speaks on its own: reading
    /// aloud is always something you asked for.
    @ViewBuilder
    private var answerMenu: some View {
        Button {
            toggleSpeech()
        } label: {
            if speaking {
                Label("Stop reading", systemImage: "stop.circle")
            } else {
                Label("Read aloud", systemImage: "speaker.wave.2")
            }
        }
        Button {
            UIPasteboard.general.string = message.content
            SRHaptic.ok()
        } label: {
            Label("Copy", systemImage: "doc.on.doc")
        }
    }

    private func toggleSpeech() {
        if speaking {
            SpeechOut.shared.stop()
        } else {
            SpeechOut.shared.speak(message.content, id: message.id)
        }
    }

    // MARK: - When

    /// "14:02": the day is a heading over the first turn of it.
    private var time: String? {
        guard let created = message.createdAt, let date = parseTimestamp(created) else { return nil }
        return Self.clock(created, now: date)
    }

    private func stamp(_ time: String) -> some View {
        HStack(spacing: 8) {
            if message.source == "whatsapp" {
                Image(systemName: "phone.bubble")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(SR.good)
                    .accessibilityLabel("On WhatsApp")
            }
            Text(time)
                .font(SR.Text.secondary(13).monospacedDigit())
                .foregroundStyle(SR.inkMuted)
        }
        .fixedSize()
        // The turn's own label says it.
        .accessibilityHidden(message.source != "whatsapp")
    }

    /// `14:02` today, `30 Sep 14:02` before it. A clock, not "2h ago": it is a
    /// timestamp on a document, and it should not change while you read.
    static func clock(_ iso: String, now: Date = Date(), calendar: Calendar = .current) -> String {
        guard let date = parseTimestamp(iso) else { return "" }
        let format = DateFormatter()
        format.calendar = calendar
        format.timeZone = calendar.timeZone
        format.locale = Locale(identifier: "en_GB")
        format.dateFormat = calendar.isDate(date, inSameDayAs: now) ? "HH:mm" : "d MMM HH:mm"
        return format.string(from: date)
    }

    @ViewBuilder
    private func attachments(register: SRRegister) -> some View {
        if !message.attachments.isEmpty {
            // A photo is drawn; anything else is named. A paperclip and
            // "Photo 2026-09-23.jpg" tells you nothing about which picture.
            ForEach(message.attachments.filter(\.isImage)) { attachment in
                AttachmentImage(attachment: attachment)
            }
            ForEach(message.attachments.filter(\.isAudio)) { attachment in
                VoiceNoteRow(attachment: attachment, register: register)
            }
            ForEach(message.attachments.filter { !$0.isImage && !$0.isAudio }) { attachment in
                HStack(spacing: 7) {
                    Image(systemName: "paperclip").font(.system(size: 11))
                    Text(attachment.filename ?? attachment.kind ?? "Attachment")
                        .font(SR.mono(12))
                        .lineLimit(1)
                }
                .foregroundStyle(register.muted)
            }
        }
    }
}

struct ToolStepList: View {
    let steps: [ToolStep]

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            ForEach(Array(steps.enumerated()), id: \.offset) { _, step in
                HStack(alignment: .top, spacing: 7) {
                    Image(systemName: step.failed ? "xmark" : "checkmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(step.failed ? SR.error : SR.good)
                        .padding(.top, 3)
                    Text(step.summary ?? step.tool ?? "tool")
                        .font(SR.mono(12))
                        .foregroundStyle(SR.inkMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(.top, 2)
    }
}

/// A turn running in another session, which this phone shows but cannot
/// stream: what it had said when last asked, and one quiet line.
struct ElsewhereTurnLine: View {
    let turn: ElsewhereTurn

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !turn.partialText.isEmpty {
                Text(turn.partialText)
                    .font(SR.body(15))
                    .foregroundStyle(SR.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(turn.line)
                .font(SR.Text.secondary(14))
                .foregroundStyle(SR.inkMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// What a running turn is doing, between the question and the answer.
///
/// One line while it works — what it says it is doing, or what it is looking
/// at — with the steps and the reasoning a tap away. It used to print every
/// step as it ran, which on a phone pushed the answer that was about to arrive
/// off the bottom of the screen.
struct TurnActivityPanel: View {
    let activity: TurnActivity
    @State private var open = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let checklist = activity.checklist { TurnChecklistView(checklist: checklist) }
            Button {
                withAnimation(.easeOut(duration: 0.15)) { open.toggle() }
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(headline)
                        .font(SR.Text.secondary(14))
                        .foregroundStyle(SR.inkSecondary)
                        .multilineTextAlignment(.leading)
                        .lineLimit(2)
                    if hasDetail {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(SR.inkMuted)
                            .rotationEffect(.degrees(open ? 90 : 0))
                            .accessibilityHidden(true)
                    }
                    Spacer(minLength: 0)
                }
                .frame(minHeight: 24)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!hasDetail)
            .accessibilityHint(hasDetail ? (open ? "Hides the steps" : "Shows the steps") : "")
            .accessibilityIdentifier("chat-working")

            if open {
                if !activity.steps.isEmpty { ToolStepList(steps: activity.steps) }
                if !activity.thinking.isEmpty {
                    Text(activity.thinking)
                        .font(SR.mono(12))
                        .foregroundStyle(SR.inkMuted)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(10)
                        .background(SR.ink.opacity(0.05), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var hasDetail: Bool { !activity.steps.isEmpty || !activity.thinking.isEmpty }

    /// Its own words for what it is doing, else what the tools say.
    private var headline: String {
        let looking = ChatLine.lookedUp(activity.steps.map { .init(tool: $0.tool ?? "", failed: $0.failed) }, working: true)
        return activity.status ?? looking ?? "Thinking…"
    }
}

/// A turn that opened a gate the phone cannot answer.
struct BlockedTurnCard: View {
    let blocked: BlockedTurn
    /// The thread, so the link opens it on the desk rather than the desk's
    /// front page — and on the site this phone is paired with, not always
    /// production.
    var conversationId: String? = nil

    private var webLink: URL {
        SiteClient.shared.webURL(conversationId.map(ChatLink.webPath) ?? "jkai")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SRLabel(text: "Needs the website")
            Text(blocked.sentence)
                .font(SR.bodyMedium(15))
                .foregroundStyle(SR.ink)
                .fixedSize(horizontal: false, vertical: true)
            if !blocked.detail.isEmpty {
                Text(blocked.detail)
                    .font(SR.body(14))
                    .foregroundStyle(SR.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text("This one is answered on the website. The turn is waiting there.")
                .font(SR.body(14))
                .foregroundStyle(SR.inkMuted)
                .fixedSize(horizontal: false, vertical: true)
            Link(destination: webLink) {
                SRButtonLabel(title: "Open jkai on the web", icon: "safari")
            }
            .srButton(.prominent)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .srGlassCard(.paper)
        .overlay(
            RoundedRectangle(cornerRadius: SR.Glass.radius, style: .continuous)
                .strokeBorder(SR.accent.opacity(0.55), lineWidth: 1)
        )
    }
}

/// Markdown, rendered the way the system would set it.
///
/// `AttributedString(markdown:)` handles the inline run — bold, italic, code
/// spans, links — but it flattens block structure, so fenced code and list items
/// are split out here first. A code block set in body font is unreadable, and
/// the site inverts contrast for code (`--code-bg` is ink, `--code-text` cream)
/// rather than tinting it.
struct MarkdownText: View {
    let raw: String
    /// Which ground the prose is on. A user turn is smoked ink now, and ink
    /// type on it would be invisible.
    var register: SRRegister = .paper
    /// Off where the surrounding view has a long-press menu of its own.
    var selectable: Bool = true

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                switch block {
                case .code(let text, let language):
                    CodeBlock(text: text, language: language)
                case .prose(let text):
                    prose(text)
                }
            }
        }
    }

    @ViewBuilder
    private func prose(_ text: String) -> some View {
        let line = Text(inline(text))
            .font(SR.body(16))
            .lineSpacing(5)
            .foregroundStyle(register.primary)
            .tint(register.accent)
            .fixedSize(horizontal: false, vertical: true)
        if selectable {
            line.textSelection(.enabled)
        } else {
            line
        }
    }

    /// Internal rather than private so the splitter can be tested directly.
    /// It is the one piece of real logic in this view, and the half-streamed
    /// fence case is not something a screenshot would ever catch.
    enum Block {
        case prose(String)
        case code(String, String?)
    }

    /// The parsed blocks, for tests.
    var testBlocks: [Block] { blocks }

    /// Split on fences. A fence that never closes takes the rest of the message
    /// — which is what a half-streamed code block IS, and rendering it as code
    /// while it arrives is better than rendering it as prose and reflowing.
    private var blocks: [Block] {
        var result: [Block] = []
        var prose: [String] = []
        var code: [String] = []
        var language: String?
        var inFence = false

        for line in raw.components(separatedBy: "\n") {
            if line.hasPrefix("```") {
                if inFence {
                    result.append(.code(code.joined(separator: "\n"), language))
                    code = []
                    language = nil
                    inFence = false
                } else {
                    if !prose.isEmpty {
                        result.append(.prose(prose.joined(separator: "\n")))
                        prose = []
                    }
                    let tag = line.dropFirst(3).trimmingCharacters(in: .whitespaces)
                    language = tag.isEmpty ? nil : tag
                    inFence = true
                }
                continue
            }
            if inFence { code.append(line) } else { prose.append(line) }
        }
        if !code.isEmpty { result.append(.code(code.joined(separator: "\n"), language)) }
        if !prose.isEmpty { result.append(.prose(prose.joined(separator: "\n"))) }
        return result
    }

    private func inline(_ text: String) -> AttributedString {
        // Inline-only, WHITESPACE PRESERVED. `.full` was here, under a comment
        // saying it kept the newlines — it does not. It turns them into block
        // structure (`presentationIntent`) that a single `Text` never renders,
        // so a list came out as one run-on line: "off:Mon easy 6 kmWed 5 x 1 km".
        // Found by the demo screenshots. The block syntax a transcript actually
        // uses — bullets, numbered items, headings — is done by hand per line
        // below, and the inline syntax (bold, code, links) by the parser.
        let options = AttributedString.MarkdownParsingOptions(
            allowsExtendedAttributes: true,
            interpretedSyntax: .inlineOnlyPreservingWhitespace,
            failurePolicy: .returnPartiallyParsedIfPossible
        )
        var result = AttributedString()
        let lines = text.components(separatedBy: "\n")
        for (index, raw) in lines.enumerated() {
            var line = raw
            var heading = false
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") {
                let indent = String(line.prefix(while: { $0 == " " }))
                line = indent + "•  " + trimmed.dropFirst(2)
            } else if trimmed.hasPrefix("#") {
                let body = trimmed.drop(while: { $0 == "#" })
                if body.hasPrefix(" ") {
                    line = String(body.dropFirst())
                    heading = true
                }
            }
            var parsed = (try? AttributedString(markdown: line, options: options)) ?? AttributedString(line)
            for run in parsed.runs where run.inlinePresentationIntent == .code {
                parsed[run.range].font = SR.code(14)
            }
            if heading { parsed.font = SR.bodyBold(17) }
            result += parsed
            if index < lines.count - 1 { result += AttributedString("\n") }
        }
        return result
    }
}

/// A fenced block. Inverted contrast, per `--code-bg` / `--code-text`.
struct CodeBlock: View {
    let text: String
    let language: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let language {
                Text(language.uppercased())
                    .font(SR.mono(12))
                    .tracking(1)
                    .foregroundStyle(SR.onInk(.unit))
                    .padding(.horizontal, 12)
                    .padding(.top, 10)
            }
            // Code scrolls in its own container rather than wrapping. A wrapped
            // line of code is a different line of code, and `overflow-x: auto`
            // is what the site does with one.
            ScrollView(.horizontal, showsIndicators: false) {
                Text(text)
                    .font(SR.code(13))
                    .foregroundStyle(SR.paper)
                    .textSelection(.enabled)
                    .padding(12)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(SR.ink, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

/// "Sources disagree about this", under a reply: the words it is about, what a
/// page says, and the page. All of it is web text, shown as it is.
private struct ChatFactLine: View {
    let found: ResearchFactCheck.Found

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(found.line.isEmpty ? "Sources disagree about this" : found.line, systemImage: "exclamationmark.circle")
                .font(SR.Text.bodyMedium())
                .foregroundStyle(SR.warn)
            if !found.said.isEmpty { words("You were told: \(found.said)") }
            if !found.quote.isEmpty { words("“\(found.quote)”") }
            if let url = found.url.flatMap(URL.init(string:)), ResearchCitations.mayLeave(url) {
                Link(destination: url) {
                    Text(verbatim: [found.title.isEmpty ? url.absoluteString : found.title, ResearchWords.day(dated)]
                        .filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(SR.Text.secondary())
                        .foregroundStyle(SR.accentInk)
                        .multilineTextAlignment(.leading)
                        .frame(minHeight: SR.tapTarget, alignment: .leading)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The site sends a day alone ("2026-05-01").
    private var dated: String? { found.date.map { $0.count == 10 ? $0 + "T12:00:00Z" : $0 } }

    private func words(_ text: String) -> some View {
        Text(verbatim: text)
            .font(SR.Text.secondary())
            .foregroundStyle(SR.inkSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

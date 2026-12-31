import SwiftUI

// What the research pages are made of: the app's own shape (`SRLine.swift`), a
// sentence and one line down through the stops, in Research's colour. What they
// say is decided in `ResearchLine.swift`.

enum ResearchInk {
    /// The colour Research has in More and on Home.
    static var hue: SR.Hue { .backlog }
    /// What has not happened yet.
    static var ahead: Color { SR.Hue.trips.onPage }
    static var ramp: [Color] { [hue.onPage, SR.accent, ahead] }

    static func mark(_ mark: ResearchLine.Stop.Mark) -> SRStopMark {
        switch mark {
        case .new: return .dot(hue.onPage)
        case .working: return .dot(SR.accent)
        case .waiting: return .ring(ahead)
        case .done: return .ring(hue.onPage)
        case .stopped: return .ring(SR.inkMuted)
        }
    }

    /// How sure: agreed is filled, one source is a ring, and what sources
    /// differ on is the colour of a warning.
    static func standing(_ id: String?) -> SRStopMark {
        switch id {
        case "agreed": return .dot(SR.good)
        case "disputed", "contradicted": return .dot(SR.warn)
        default: return .ring(hue.onPage)
        }
    }

    /// What a made thing is, as its symbol.
    static func symbol(_ kind: String) -> String {
        switch kind {
        case "report-docx", "report-md": return "doc.text.fill"
        case "microsite": return "safari.fill"
        case "audio": return "headphones"
        case "chart": return "chart.bar.fill"
        case "timeline": return "calendar.day.timeline.left"
        case "network": return "point.3.connected.trianglepath.dotted"
        case "drawing": return "scribble.variable"
        case "casebook": return "books.vertical.fill"
        case "draft": return "square.and.pencil"
        default: return "shippingbox.fill"
        }
    }
}

/// A page of Research: one line behind all of it.
struct ResearchPageFrame<Content: View>: View {
    let title: String
    let identifier: String
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) { content }
                .padding(.bottom, 32)
                .frame(maxWidth: .infinity, alignment: .leading)
                .srLine(ResearchInk.ramp)
        }
        .scrollDismissesKeyboard(.interactively)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier)
        .srGround(.quiet, page: .research)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// A list whose rows come and go as it scrolls: each draws its own length.
struct ResearchListFrame<Content: View>: View {
    let title: String
    let identifier: String
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) { content }
                .padding(.bottom, 32)
                .frame(maxWidth: .infinity, alignment: .leading)
                .srPoster(0)
                .srPosterWall()
        }
        .scrollDismissesKeyboard(.interactively)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier)
        .srGround(.quiet, page: .research)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// The top of a page: its sentence inside the margins, and a word under it.
struct ResearchTop: View {
    let sentence: LineSentence
    let identifier: String
    /// Over the sentence: the question it answers.
    var over: String? = nil
    var under: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let over, !over.isEmpty {
                Text(over)
                    .font(SR.Text.title(16))
                    .foregroundStyle(SR.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                    .accessibilityIdentifier("\(identifier)-over")
            }
            SRLead(sentence: sentence, identifier: identifier)
            if let under, !under.isEmpty { ResearchNote(text: under) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, SRLine.trailing)
        .padding(.top, 12)
        .padding(.bottom, 14)
    }
}

/// A stop that opens a page.
struct ResearchStopLink<Value: Hashable>: View {
    let stop: SRStop
    let value: Value
    var span: LineSpan? = nil
    var identifier: String? = nil

    var body: some View {
        NavigationLink(value: value) {
            SRStopRow(stop: stop, span: span, ramp: ResearchInk.ramp)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier ?? "research-stop")
    }
}

/// A run, on the line.
struct ResearchRunStop: View {
    let stop: ResearchLine.Stop
    var span: LineSpan? = nil

    var body: some View {
        ResearchStopLink(stop: SRStop(mark: ResearchInk.mark(stop.mark), title: stop.title, detail: stop.detail, figure: stop.figure,
                                      figureColour: SR.accentInk, titleLines: 3, detailLines: 4, later: stop.later && span == nil),
                         value: ResearchRunRef(id: stop.id), span: span, identifier: "research-row-\(stop.id)")
    }
}

/// A page further in: its own symbol on Research's colour.
struct ResearchDoor<Value: Hashable>: View {
    let title: String
    var detail: String? = nil
    let icon: String
    var figure: String? = nil
    var identifier: String? = nil
    let value: Value

    var body: some View {
        ResearchStopLink(stop: SRStop(mark: .symbol(icon, ResearchInk.hue), title: title, detail: detail, figure: figure, titleLines: 3,
                                      detailLines: 3, tint: ResearchInk.hue.onPage),
                         value: value, identifier: identifier)
    }
}

/// Anything longer than a stop's words, where they go, beside the line.
struct ResearchBeside<Content: View>: View {
    var mark: SRStopMark? = nil
    var span: LineSpan? = nil
    @ViewBuilder let content: Content

    var body: some View {
        SRLineRow(mark: mark, span: span, ramp: ResearchInk.ramp, alignment: .top) {
            VStack(alignment: .leading, spacing: 8) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 4)
                .padding(.bottom, 10)
        }
    }
}

/// Something to do, as a stop: what it does, in a sentence.
struct ResearchActStop: View {
    let title: String
    var detail: String? = nil
    let icon: String
    var later = false
    var disabled = false
    var identifier: String? = nil
    let action: () -> Void

    var body: some View {
        Button { SRHaptic.tap(); action() } label: {
            SRStopRow(stop: SRStop(mark: .symbol(icon, ResearchInk.hue), title: title, detail: detail, titleLines: 2, detailLines: 3, later: later))
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier ?? "research-act")
    }
}

/// A small thing to do to one row, under its words.
struct ResearchAside: View {
    let title: String
    /// What it is done to, for VoiceOver.
    let about: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(SR.Text.title(14))
                .foregroundStyle(SR.accentInk)
                .frame(minHeight: SR.tapTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title): \(about)")
    }
}

/// A made thing, on the line.
struct ResearchThingStop: View {
    let thing: ResearchThing
    var span: LineSpan? = nil

    var body: some View {
        let trouble = [thing.error, thing.stale].compactMap { $0 }.first { !$0.isEmpty }
        let when = ResearchLine.made(thing.kindLabel, thing.status, thing.statusWords, ResearchWords.ago(thing.createdAt))
        ResearchStopLink(stop: SRStop(mark: .symbol(ResearchInk.symbol(thing.kind), ResearchInk.hue), title: thing.title,
                                      detail: [when, trouble].compactMap { $0 }.joined(separator: "\n"), titleLines: 3, detailLines: 4),
                         value: ResearchPage.thing(thing.id), span: span, identifier: "research-thing-\(thing.id)")
    }
}

/// Before a page has been answered, or when it could not be. A button only
/// where pressing it could help.
struct ResearchWaiting: View {
    let trouble: String?
    var retry: (() -> Void)? = nil

    var body: some View {
        if let trouble {
            ResearchTop(sentence: LineSentence(runs: [.init("This did not come.", .bad), .init(" \(trouble)")]), identifier: "research-trouble")
            if let retry, trouble != ResearchWords.needsUpdate {
                Button { retry() } label: { SRAnswer(title: "Try again") }
                    .buttonStyle(.plain)
                    .padding(.horizontal, SRLine.trailing)
            }
        } else {
            ProgressView().tint(SR.accent).frame(maxWidth: .infinity, minHeight: 200)
        }
    }
}

/// The one filled control of a page. Not ready, it is an empty capsule whose
/// words still read.
struct ResearchMain: View {
    let title: String
    let icon: String
    var busy = false
    var disabled = false
    let identifier: String
    let action: () -> Void

    var body: some View {
        Button { SRHaptic.tap(); action() } label: {
            SRAnswer(title: title, icon: icon, ink: disabled ? SR.inkSecondary : SR.paper, fill: disabled ? SR.surface : SR.accentDeep, busy: busy)
        }
        .buttonStyle(.plain)
        .disabled(busy || disabled)
        .accessibilityIdentifier(identifier)
    }
}

/// The same at the foot of a page. What scrolls under it fades out first.
struct ResearchFoot: View {
    let title: String
    let icon: String
    var busy = false
    var disabled = false
    let identifier: String
    let action: () -> Void

    var body: some View {
        ResearchMain(title: title, icon: icon, busy: busy, disabled: disabled, identifier: identifier, action: action)
            .padding(.top, 22)
            .padding(.bottom, 8)
            .frame(maxWidth: .infinity)
            .background {
                Rectangle()
                    .fill(.ultraThinMaterial)
                    .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.35)], startPoint: .top, endPoint: .bottom))
                    .ignoresSafeArea(edges: .bottom)
                    .allowsHitTesting(false)
            }
    }
}

extension View {
    /// Something said about what was just done, over the foot of a page.
    func researchBanner(_ message: String?, hush: @escaping () -> Void) -> some View {
        overlay(alignment: .bottom) {
            if let message { SRBanner(text: message).onTapGesture(perform: hush) }
        }
        .task(id: message) {
            guard message != nil else { return }
            try? await Task.sleep(for: .seconds(6))
            if !Task.isCancelled { withAnimation { hush() } }
        }
    }

    /// A box to type in. `large`: the one thing its sheet is for.
    func researchBox(large: Bool = false) -> some View {
        font(large ? SR.Text.display(21) : SR.Text.body())
            .foregroundStyle(SR.ink)
            .padding(large ? 16 : 12)
            .frame(maxWidth: .infinity, minHeight: SR.tapTarget, alignment: .leading)
            .background(SR.surface, in: RoundedRectangle(cornerRadius: large ? 22 : 16, style: .continuous))
    }

    /// Links in words the site wrote or quoted: a citation opens its source,
    /// a web page leaves the app, and nothing else is followed.
    func researchLinks(_ cite: @escaping (Int) -> Void) -> some View {
        environment(\.openURL, OpenURLAction { url in
            if let number = ResearchCitations.number(from: url) {
                cite(number)
                return .handled
            }
            return ResearchCitations.mayLeave(url) ? .systemAction : .discarded
        })
    }
}

/// Quiet words: a date, a count, a line of explanation.
struct ResearchNote: View {
    let text: String
    var tone: Color = SR.inkMuted

    var body: some View {
        Text(text)
            .font(SR.Text.secondary())
            .foregroundStyle(tone)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Markdown with its citations. Each [n] is a link, and VoiceOver is offered
/// each one by name as an action on its paragraph.
struct ResearchProse: View {
    let markdown: String
    var refs: [ResearchCitationRef] = []
    /// Opens the source a number names.
    var cite: (Int) -> Void = { _ in }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(ResearchCitations.blocks(markdown)) { block in
                row(block)
            }
        }
    }

    private var known: Set<Int> { Set(refs.map(\.number)) }

    @ViewBuilder
    private func row(_ block: ResearchBlock) -> some View {
        switch block.kind {
        case .heading:
            words(block.text, SR.Text.title())
                .accessibilityAddTraits(.isHeader)
        case .paragraph:
            words(block.text, SR.Text.body())
        case .item(let mark):
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(mark).font(SR.Text.body()).foregroundStyle(SR.inkMuted)
                words(block.text, SR.Text.body())
            }
        case .code:
            Text(verbatim: block.text)
                .font(SR.code())
                .foregroundStyle(SR.ink)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func words(_ text: String, _ font: Font) -> some View {
        let cited = ResearchCitations.cited(text, known: known)
        let shown = Text(attributed(text))
            .font(font)
            .foregroundStyle(SR.ink)
            .tint(SR.accentInk)
            .lineSpacing(3)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
        // One named action a citation, since a paragraph is one element.
        return cited.reduce(AnyView(shown)) { view, number in
            AnyView(view.accessibilityAction(named: Text("Open source \(number), \(title(number))")) { cite(number) })
        }
    }

    private func title(_ number: Int) -> String { refs.first { $0.number == number }?.title ?? "" }

    private func attributed(_ text: String) -> AttributedString {
        let linked = ResearchCitations.linked(text, known: known)
        let options = AttributedString.MarkdownParsingOptions(
            interpretedSyntax: .inlineOnlyPreservingWhitespace,
            failurePolicy: .returnPartiallyParsedIfPossible
        )
        return (try? AttributedString(markdown: linked, options: options)) ?? AttributedString(text)
    }
}

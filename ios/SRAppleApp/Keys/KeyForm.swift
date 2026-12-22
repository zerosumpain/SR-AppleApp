import SwiftUI
import UIKit

/// The private form: what a key is for, somewhere to type it, and Face ID.
///
/// Opened over the thread that asked, from a connection that dropped, and from
/// Waiting on you. What is typed is held here while the form is up and goes
/// nowhere but the request that stores it: not the chat, not a draft, not a
/// log. It is dropped the moment the site has it, or the form closes.
///
/// It closes itself, however it was left, and says how exactly once.
struct KeyForm: View {
    let ask: KeyAsk
    /// False once whatever asked has stopped waiting, where the opener can tell.
    let wanted: Bool
    let done: (KeyOutcome) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    /// Being recorded, mirrored or shown on a television.
    @Environment(\.isSceneCaptured) private var captured
    @ObservedObject private var presence = Presence.shared
    @State private var typed: [String: String]
    /// The answer on its way, and nil while there is none.
    @State private var work: Work?
    /// The Face ID prompt is up.
    @State private var proving = false
    /// Why the last try did not go through.
    @State private var trouble: String?
    /// What the site said once it was stored. The form is spent.
    @State private var said: String?
    @State private var told = false
    @State private var away = false
    @FocusState private var typing: String?

    private enum Work { case saving, rejecting }
    private var sending: Bool { work != nil }

    init(ask: KeyAsk, wanted: Bool = true, done: @escaping (KeyOutcome) -> Void) {
        self.ask = ask
        self.wanted = wanted
        self.done = done
        _typed = State(initialValue: ask.starting)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    SRLead(sentence: LineSentence(runs: [.init(ask.title, .strong)]), identifier: "key-form-title")
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, SRLine.trailing)
                        .padding(.top, 8)
                        .padding(.bottom, 14)
                    if let said {
                        result(said, .symbol("checkmark", .steps))
                    } else if over {
                        // After a try that went wrong, whether it was saved is
                        // not known, and the line below says what went wrong.
                        result(trouble == nil ? "jkai has stopped waiting for this. Nothing you typed was saved."
                                   : "jkai has stopped waiting for this.", .symbol("clock", .chat))
                    } else {
                        questions
                    }
                }
                .srLine([SR.accent, SR.Hue.chat.onPage])
                .padding(.bottom, 20)
            }
            .scrollDismissesKeyboard(.interactively)
            .srPaper()
            .safeAreaInset(edge: .bottom, spacing: 0) { answers }
            .navigationTitle("Private form")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { close(left) }
                        .disabled(sending)
                        .accessibilityIdentifier("key-form-close")
                }
            }
        }
        .overlay { if covered { KeyFormCover(captured: captured) } }
        .interactiveDismissDisabled(sending)
        // The Face ID prompt also takes the app out of the front, and must not
        // blank the form behind it.
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in away = !proving }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in away = true }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in away = false }
        .onChange(of: captured) { _, now in if now { typing = nil } }
        .onChange(of: over) { _, now in
            guard now else { return }
            typing = nil
            typed = [:]
        }
        .task(id: said) { await closeOnceRead() }
        // Swiped away, or closed by whoever opened it.
        .onDisappear { tell(left) }
    }

    /// Answered on the website, or the turn gave up. Not while this form's own
    /// answer is on its way, which is what ends the wait when it lands.
    private var over: Bool { !wanted && !sending && said == nil }

    /// The app switcher keeps a picture of what was on screen, and a recording
    /// shows it to somebody else.
    private var covered: Bool { (captured || away) && !SRDemo.isOn }

    // MARK: - What it asks

    @ViewBuilder
    private var questions: some View {
        if let why = ask.why {
            SRLineRow(mark: .symbol(ask.isRequest ? "quote.opening" : "exclamationmark", .chat), alignment: .top) {
                KeyFormWords(label: ask.isRequest ? "jkai says" : "What happened", text: ask.isRequest ? "“\(why)”" : why)
            }
        }
        if ask.where != nil || ask.note != nil {
            SRLineRow(mark: .symbol("arrow.up.right", .chat), alignment: .top) {
                KeyFormWords(label: ask.where == nil ? "What it can do" : ask.changesReach ? "Where it goes now" : "Only ever sent to",
                             text: ask.where, note: ask.note)
            }
        }
        ForEach(ask.fields, id: \.name) { box($0) }
        if let page = ask.page {
            SRLineRow(mark: nil) {
                Button {
                    SRHaptic.tap()
                    openURL(page)
                } label: {
                    Label("Where do I find this?", systemImage: "safari")
                        .font(SR.Text.title(15))
                        .foregroundStyle(SR.accentInk)
                        .frame(minHeight: SR.tapTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Opens \(page.host ?? "the page") in Safari")
                .accessibilityIdentifier("key-form-page")
            }
        }
        SRLineRow(mark: .symbol("lock.fill", .chat), alignment: .top) {
            Text(ask.changesReach
                 ? "The key itself is not shown or replaced. This only changes where it may go."
                 : "What you type goes to the site’s own store and never into the chat. jkai cannot see it or read it back.")
                .font(SR.Text.secondary())
                .foregroundStyle(SR.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
        }
    }

    private func box(_ field: KeyAsk.Field) -> some View {
        SRLineRow(mark: .symbol(field.secret ? "key.fill" : "text.cursor", .chat), alignment: .top) {
            VStack(alignment: .leading, spacing: 8) {
                Text(field.label)
                    .font(SR.Text.title(15))
                    .foregroundStyle(SR.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    // The box says it to VoiceOver.
                    .accessibilityHidden(true)
                entry(field)
                    .font(SR.Text.body())
                    .foregroundStyle(SR.ink)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(field.secret ? .asciiCapable : .emailAddress)
                    .submitLabel(.done)
                    .focused($typing, equals: field.name)
                    .padding(.horizontal, 14)
                    .frame(minHeight: SR.tapTarget + 4)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(SR.surface))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(typing == field.name ? SR.accent : SR.line, lineWidth: 1)
                    )
                    .accessibilityLabel(field.label)
                    .accessibilityIdentifier("key-form-\(field.name)")
                if let hint = field.hint {
                    Text(hint)
                        .font(SR.Text.secondary(13))
                        .foregroundStyle(SR.inkMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.top, 5)
            .padding(.bottom, 6)
        }
        .disabled(sending)
    }

    @ViewBuilder
    private func entry(_ field: KeyAsk.Field) -> some View {
        let text = Binding(get: { typed[field.name] ?? "" }, set: { typed[field.name] = $0 })
        if field.secret {
            SecureField("", text: text)
        } else {
            TextField("", text: text)
        }
    }

    /// How it ended, in the site's words when it has them: "Apple accepted it.
    /// Your 4 calendars are back."
    private func result(_ words: String, _ mark: SRStopMark) -> some View {
        SRLineRow(mark: mark) {
            Text(words)
                .font(SR.Text.title(18))
                .foregroundStyle(SR.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("key-form-said")
        }
    }

    // MARK: - The answers

    /// Over the keyboard, so Save is there whatever has been typed.
    private var answers: some View {
        VStack(alignment: .leading, spacing: 10) {
            if said == nil, let line = trouble ?? standing {
                Text(line)
                    .font(SR.Text.secondary())
                    .foregroundStyle(trouble == nil ? SR.inkMuted : SR.error)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("key-form-trouble")
            }
            SRFlowLayout(spacing: 10) {
                if said != nil || over {
                    Button { close(left) } label: { SRAnswer(title: "Done", icon: "checkmark", ink: SR.paper, fill: SR.accent) }
                        .accessibilityIdentifier("key-form-done")
                } else {
                    Button {
                        SRHaptic.tap()
                        Task { await save() }
                    } label: {
                        SRAnswer(title: ask.changesReach ? "Change it" : "Save", icon: "faceid", ink: SR.paper, fill: SR.accent, busy: work == .saving)
                    }
                    .disabled(sending || !ask.isReady(typed))
                    .opacity(work == .rejecting || !ask.isReady(typed) ? 0.45 : 1)
                    .accessibilityHint("Asks for Face ID")
                    .accessibilityIdentifier("key-form-save")

                    if ask.isRequest {
                        Button {
                            SRHaptic.select()
                            Task { await reject() }
                        } label: {
                            SRAnswer(title: "Reject", ink: SR.error, busy: work == .rejecting)
                        }
                        .disabled(sending)
                        .opacity(work == .saving ? 0.45 : 1)
                        .accessibilityHint("jkai carries on without it")
                        .accessibilityIdentifier("key-form-reject")
                    }
                }
            }
            .buttonStyle(SRPressStyle())
        }
        .padding(.horizontal, SRLine.trailing)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(SR.paper.ignoresSafeArea(edges: .bottom))
    }

    /// Said before anything is typed, when this iPhone could not save it.
    private var standing: String? {
        guard !over else { return nil }
        switch presence.standing {
        case .pairAgain, .noPasscode: return presence.standing.sentence
        case .unknown, .ready: return nil
        }
    }

    private func save() async {
        guard !sending, !over, said == nil, let subject = ask.subject, ask.isReady(typed) else { return }
        typing = nil
        trouble = nil
        work = .saving
        defer { work = nil }
        do {
            let proof = try await prove(subject)
            let words = try await KeyPost.send(.saving(ask, typed, proof))
            typed = [:]
            SRHaptic.ok()
            said = words
            UIAccessibility.post(notification: .announcement, argument: words)
        } catch Presence.Failure.cancelled {
            // Backed out of Face ID: the form is as it was.
        } catch {
            fail(error)
        }
    }

    private func prove(_ subject: String) async throws -> PresenceProof {
        proving = true
        defer { proving = false }
        return try await presence.prove(KeyAsk.signedAs, subject, reason: ask.title)
    }

    private func reject() async {
        guard !sending, said == nil else { return }
        typing = nil
        trouble = nil
        work = .rejecting
        defer { work = nil }
        do {
            _ = try await KeyPost.send(.refusing(ask))
            close(.refused)
        } catch {
            fail(error)
        }
    }

    private func fail(_ error: Error) {
        // The site did not believe the yes: its words say why, and this
        // iPhone's approval key is offered again before the next try.
        if case SiteError.status(403, _) = error { presence.refused() }
        trouble = error.localizedDescription
        SRHaptic.bad()
    }

    // MARK: - Closing

    /// How it stands, if it were closed now.
    private var left: KeyOutcome { said.map(KeyOutcome.saved) ?? .cancelled }

    /// Stored and read, it goes by itself. Not from under VoiceOver, which may
    /// still be reading, and not from under the showcase's camera.
    private func closeOnceRead() async {
        guard let said, !UIAccessibility.isVoiceOverRunning, !SRDemo.isShowcase else { return }
        try? await Task.sleep(for: .seconds(KeyOutcome.readingTime(said)))
        guard !Task.isCancelled else { return }
        close(.saved(said))
    }

    private func close(_ outcome: KeyOutcome) {
        tell(outcome)
        dismiss()
    }

    private func tell(_ outcome: KeyOutcome) {
        typed = [:]
        guard !told else { return }
        told = true
        done(outcome)
    }
}

/// A label, what it says, and a line more, beside the form's line.
private struct KeyFormWords: View {
    let label: String
    let text: String?
    var note: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(SR.Text.label(13))
                .foregroundStyle(SR.inkMuted)
            if let text {
                Text(verbatim: text)
                    .font(SR.Text.body())
                    .foregroundStyle(SR.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let note {
                Text(verbatim: note)
                    .font(SR.Text.secondary())
                    .foregroundStyle(SR.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.top, 6)
        .padding(.bottom, 8)
        .accessibilityElement(children: .combine)
    }
}

/// What the app switcher's picture and a recording show instead of the form.
private struct KeyFormCover: View {
    let captured: Bool

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "lock.fill")
                .font(.title)
                .foregroundStyle(SR.inkMuted)
                .accessibilityHidden(true)
            if captured {
                Text("This form is hidden while the screen is being recorded or shared.")
                    .font(SR.Text.body())
                    .foregroundStyle(SR.inkSecondary)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(SRLine.trailing)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(SR.paper.ignoresSafeArea())
    }
}

/// The one way a typed key leaves this iPhone.
@MainActor
enum KeyPost {
    private struct Reply: Decodable { let text: String }

    /// What the site said about it. Its refusals are sentences too, and never
    /// repeat what they were sent.
    ///
    /// Longer than most calls: a password is tried with its own service before
    /// it replaces the one stored.
    static func send(_ answer: KeyAnswer) async throws -> String {
        let reply: Reply = try await SiteClient.shared.send(
            "api/native/keys", method: "POST", body: try JSONEncoder().encode(answer), asSelf: true, timeout: 60
        )
        return reply.text
    }
}

// MARK: - In the thread

extension View {
    /// The private form over the thread that needs it: opened from its card,
    /// or by itself when the notification about it was what was tapped.
    func srKeyForm(_ open: Binding<KeyAsk?>, store: ChatStore) -> some View {
        modifier(ThreadKeyForm(open: open, store: store))
    }
}

private struct ThreadKeyForm: ViewModifier {
    @Binding var open: KeyAsk?
    @ObservedObject var store: ChatStore
    @EnvironmentObject private var router: Router

    func body(content: Content) -> some View {
        content
            .sheet(item: $open) { ask in
                KeyForm(ask: ask, wanted: store.keyAsk == ask) { outcome in
                    Task { await store.keyAnswered(ask, outcome) }
                }
            }
            // Whichever comes last, the card or the tap.
            .onChange(of: store.keyAsk) { _, _ in openIfTapped() }
            .onChange(of: router.keyTapped) { _, _ in openIfTapped() }
    }

    private func openIfTapped() {
        guard let ask = store.keyAsk, let tapped = router.keyTapped, tapped.requestId == ask.requestId else { return }
        router.keyTapped = nil
        open = ask
    }
}

/// jkai needs a key: what for, and the way to the form. Nothing is typed here,
/// because a thread is the one place a key must never be.
struct KeyAskCard: View {
    let ask: KeyAsk
    let answering: Bool
    let open: () -> Void
    let reject: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(ask.title)
                .font(SR.Text.display(20))
                .foregroundStyle(SR.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if let why = ask.why {
                Text(verbatim: "“\(why)”")
                    .font(SR.Text.body(15))
                    .foregroundStyle(SR.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(ask.changesReach ? "This only changes where the stored key may go."
                 : "It is typed into a private form and never into this chat.")
                .font(SR.Text.secondary())
                .foregroundStyle(SR.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)

            SRFlowLayout(spacing: 10) {
                Button {
                    SRHaptic.tap()
                    open()
                } label: {
                    SRAnswer(title: ask.changesReach ? "Look" : "Add key", icon: "key.fill", ink: SR.paper, fill: SR.accent)
                }
                .accessibilityHint("Opens the private form")
                .accessibilityIdentifier("key-ask-open")

                Button {
                    SRHaptic.select()
                    reject()
                } label: {
                    SRAnswer(title: "Reject", ink: SR.error, fill: SR.paper)
                }
                .accessibilityHint("jkai carries on without it")
                .accessibilityIdentifier("key-ask-reject")
            }
            .buttonStyle(SRPressStyle())
            .disabled(answering)
            .opacity(answering ? 0.45 : 1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .srGlassCard(.paper)
        .overlay(
            RoundedRectangle(cornerRadius: SR.Glass.radius, style: .continuous)
                .strokeBorder(SR.accent.opacity(0.55), lineWidth: 1)
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("key-ask-card")
    }
}

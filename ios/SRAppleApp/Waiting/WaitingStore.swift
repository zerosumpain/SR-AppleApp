import Combine
import CryptoKit
import Foundation

/// What is waiting on the owner: for the page that answers it (`WaitingScreen`)
/// and for the three that only say so, Home, Chat and More.
///
/// The site is asked in one of two ways. While the page is open, for all of it.
/// Otherwise only for what is held up, which is quick: on every return to the
/// app, and whenever jkai stops for an answer or carries on (`JkaiLive`).
///
/// The owner's alone. While they look at the app as somebody else it says
/// nothing, and a member's phone never asks.
@MainActor
final class WaitingStore: ObservableObject {
    static let shared = WaitingStore()

    /// What is held up, as last read.
    @Published private(set) var held: WaitingList?
    /// All of it, once the page has been opened.
    @Published private(set) var list: WaitingList?
    /// What goes together, by whichever look was last: Home's row says so.
    @Published private(set) var joined: [WaitingItem] = []
    /// What became of each one answered here. It keeps its place, saying so,
    /// until the page is left or pulled: a row that vanished under the thumb
    /// would take what happened with it.
    @Published private(set) var said: [String: String] = [:]
    /// Being answered: the item, and which of its answers.
    @Published private(set) var busy: [String: String] = [:]
    /// What the last answer came back with, for one that is still here.
    @Published private(set) var asides: [String: Aside] = [:]
    /// The list could not be read, and why.
    @Published private(set) var message: String?
    @Published private(set) var findingIdeas = false

    struct Aside: Equatable {
        let text: String
        let bad: Bool
    }

    /// The pages that are up: Home and Chat each open one.
    private var pages: Set<UUID> = []
    private var showing: Bool { !pages.isEmpty }
    private var ideas = WaitingStore.firstIdeas
    private static let firstIdeas = 3
    private static let ideasAtATime = 6
    /// As many as the site will send.
    private static let mostIdeas = 30

    private let client = SiteClient.shared
    private let reads = SharedRead()
    private var stirring: Task<Void, Never>?
    private var looking: Task<Void, Never>?

    /// What Home, Chat and More say. Nil with nothing held up.
    var summary: HomeBriefing.Waiting? {
        AccessStore.ownerSite ? WaitingWords.summary(held, answered: answered) : nil
    }

    /// Home's row for the page, whatever is or is not on it. Nil for anybody
    /// but the owner.
    var door: HomeStop? {
        guard AccessStore.ownerSite else { return nil }
        let says = WaitingWords.door(held, joined: joined, answered: answered)
        return HomeStop(id: "actions", source: .waiting, title: WaitingWords.page, detail: says.detail, trailing: says.figure, when: .now)
    }

    var answered: Set<String> { Set(said.keys) }

    /// Whether something is still waiting, as far as anybody knows. Nil when the
    /// last look failed, or could not read everything.
    func holds(_ id: String) -> Bool? {
        let held = list?.holds(id)
        return held == true || message == nil ? held : nil
    }

    var hasMoreIdeas: Bool { (list?.moreIdeas ?? 0) > 0 && ideas < Self.mostIdeas }

    // MARK: - Reading

    /// `again`: something has changed, so an answer already on its way is not enough.
    func load(again: Bool = false) async {
        guard AccessStore.ownerSite else { return }
        await reads.join(again: again) { [weak self] in await self?.read() }
    }

    private func read() async {
        do {
            if showing {
                let fresh: WaitingList = try await client.send("api/native/waiting?ideas=\(ideas)")
                // One that has changed since it was answered is a new question.
                for item in fresh.items where said[item.id] != nil && item != list?.items.first(where: { $0.id == item.id }) {
                    said[item.id] = nil
                }
                list = fresh.keeping(answered, from: list)
                held = fresh.heldUp
                joined = fresh.joined
            } else {
                let fresh: WaitingList = try await client.send("api/native/waiting?held=1")
                held = fresh.heldUp
                joined = fresh.joined
            }
            message = nil
        } catch is CancellationError {
        } catch let error as URLError where error.code == .cancelled {
        } catch {
            message = error.localizedDescription
        }
        lookAgain()
    }

    /// jkai has stopped for an answer, or carried on. A beat later, because one
    /// change arrives as several.
    func stir() {
        guard AccessStore.ownerSite else { return }
        stirring?.cancel()
        stirring = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            await self?.load(again: true)
        }
    }

    /// While jkai is writing something up for the page, look again shortly.
    private func lookAgain() {
        looking?.cancel()
        guard showing, list?.items.contains(where: \.writing) == true else { return }
        looking = Task { [weak self] in
            try? await Task.sleep(for: .seconds(15))
            guard !Task.isCancelled else { return }
            await self?.load()
        }
    }

    func opened(_ page: UUID) { pages.insert(page) }

    /// The page has been left: what was answered on it goes.
    func closed(_ page: UUID) {
        pages.remove(page)
        guard !showing else { return }
        looking?.cancel()
        settle()
        ideas = Self.firstIdeas
    }

    /// Everything as the site has it, answered rows gone.
    func refresh() async {
        settle()
        await load(again: true)
    }

    func moreIdeas() async {
        guard !findingIdeas, hasMoreIdeas else { return }
        findingIdeas = true
        ideas = min(Self.mostIdeas, ideas + Self.ideasAtATime)
        await load(again: true)
        findingIdeas = false
    }

    private func settle() {
        guard !said.isEmpty else { return }
        let gone = answered
        list = list.map { $0.without(gone) }
        held = held.map { $0.without(gone) }
        joined.removeAll { gone.contains($0.id) }
        said = [:]
        asides = [:]
    }

    /// Another person's phone now, or the site disconnected.
    func clear() {
        held = nil
        list = nil
        joined = []
        said = [:]
        asides = [:]
        message = nil
    }

    // MARK: - Answering

    /// Give one of an item's answers. True once the site has taken it.
    func answer(_ item: WaitingItem, _ answer: WaitingAnswer, text: String? = nil) async -> Bool {
        let words = text?.trimmingCharacters(in: .whitespacesAndNewlines)
        return await giving(item, answer.op) {
            var ask = WaitingReply.Ask(id: item.id, op: answer.op, version: item.version, text: words)
            if answer.faceId == true {
                let subject = WaitingAnswer.subject(item: item.id, op: answer.op, version: item.version, fingerprint: words.map(Self.fingerprint))
                ask.presence = try await Presence.shared.prove(WaitingAnswer.action, subject, reason: "\(answer.label): \(item.title)")
            }
            // As long as Cloudflare will hold one open. The site answers sooner,
            // with "still writing", when a model is taking its time.
            let (data, response) = try await self.client.exchange("api/native/waiting/answer", body: JSONEncoder().encode(ask), timeout: 100)
            return self.take(try? JSONDecoder().decode(WaitingReply.self, from: data), status: response.statusCode, for: item)
        }
    }

    /// Yes or no to something jkai wants to do. A yes asks for Face ID, over
    /// exactly this card, as it does in the thread.
    func approve(_ item: WaitingItem, _ card: ApprovalGate, _ yes: Bool) async {
        guard let job = item.gate?.jobId else { return }
        await acknowledge(item, yes ? "yes" : "no", done: yes ? "Approved. jkai is carrying on." : "Turned down. Nothing was done.") {
            var proof: PresenceProof?
            if yes {
                proof = try await Presence.shared.prove(
                    PresenceStatement.confirm, PresenceStatement.confirmSubject(jobId: job, confirmId: card.confirmId), reason: card.title
                )
            }
            return .confirm(id: card.confirmId, approved: yes, presence: proof)
        }
    }

    func decide(_ item: WaitingItem, _ plan: PlanGate, _ decision: String, adjustment: String?) async {
        let done = decision == "approved" ? "Approved. jkai is getting on with it."
            : decision == "adjusted" ? "Sent. jkai is changing the plan." : "Turned down. Nothing was done."
        await acknowledge(item, decision, done: done) { .plan(id: plan.planId, decision: decision, adjustment: adjustment) }
    }

    func tell(_ item: WaitingItem, _ question: ClarifyGate, _ answers: [String: String]) async {
        await acknowledge(item, "answer", done: "Answered. jkai is carrying on.") { .clarify(id: question.clarifyId, answers: answers) }
    }

    /// No to a key jkai asked for.
    func refuse(_ item: WaitingItem, _ ask: KeyAsk) async {
        _ = await giving(item, "no") {
            _ = try await KeyPost.send(.refusing(ask))
            AnsweredCards.note(ask.requestId)
            self.said[item.id] = Self.without
            return true
        }
    }

    /// The private form over the page was left, and how. It has said its own
    /// piece already; the row keeps it.
    func filled(_ item: WaitingItem, _ outcome: KeyOutcome) {
        switch outcome {
        case .saved(let words): said[item.id] = words
        case .refused: said[item.id] = Self.without
        case .cancelled: return
        }
        if case .key(let ask)? = item.card { AnsweredCards.note(ask.requestId) }
        asides[item.id] = nil
    }

    private static let without = "Turned down. jkai is carrying on without it."

    /// A turn that has stopped is answered the way its own thread answers it.
    private func acknowledge(_ item: WaitingItem, _ op: String, done: String, _ build: @escaping () async throws -> GateAck) async {
        guard let job = item.gate?.jobId else { return }
        _ = await giving(item, op) {
            let ack = try await build()
            let (data, response) = try await self.client.exchange(GateAck.path(jobId: job), method: "PATCH", body: JSONEncoder().encode(ack))
            switch response.statusCode {
            case 200..<300:
                AnsweredCards.note(ack.id)
                self.said[item.id] = done
                return true
            case 404:
                // At the desk already, or the turn gave up waiting.
                self.said[item.id] = "That was already answered, or jkai stopped waiting."
                return false
            default:
                // The site did not believe the yes: its words say why.
                if response.statusCode == 403, ack.isConfirm { Presence.shared.refused() }
                let reply = try? JSONDecoder().decode(WaitingReply.self, from: data)
                self.asides[item.id] = Aside(text: reply?.error ?? "The site did not take that. Try again.", bad: true)
                return false
            }
        }
    }

    /// One answer to one item at a time, with the button that was pressed
    /// showing it. Backing out of Face ID leaves everything as it was.
    private func giving(_ item: WaitingItem, _ op: String, _ work: @escaping () async throws -> Bool) async -> Bool {
        guard busy[item.id] == nil, said[item.id] == nil else { return false }
        busy[item.id] = op
        asides[item.id] = nil
        defer { busy[item.id] = nil }
        do {
            let taken = try await work()
            if taken { SRHaptic.ok() } else { SRHaptic.bad() }
            return taken
        } catch Presence.Failure.cancelled {
            return false
        } catch {
            asides[item.id] = Aside(text: error.localizedDescription, bad: true)
            SRHaptic.bad()
            return false
        }
    }

    /// What the site made of an answer, on the page.
    private func take(_ reply: WaitingReply?, status: Int, for item: WaitingItem) -> Bool {
        let taken = (200..<300).contains(status)
        if status == 403, reply?.reason != nil { Presence.shared.refused() }
        if let next = reply?.item { list = list?.with(next) }
        if let next = reply?.item, taken {
            asides[next.id] = reply?.message.map { Aside(text: $0, bad: false) }
        } else if taken {
            said[item.id] = reply?.message ?? "Done."
        } else if reply?.gone == true || status == 404 {
            said[item.id] = reply?.error ?? "That is no longer waiting."
        } else {
            asides[item.id] = Aside(text: reply?.error ?? "The site did not take that. Try again.", bad: true)
        }
        lookAgain()
        return taken
    }

    /// What Face ID signs in place of what was typed: the words themselves can
    /// be any length and hold anything.
    private static func fingerprint(_ words: String) -> String {
        SHA256.hash(data: Data(words.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

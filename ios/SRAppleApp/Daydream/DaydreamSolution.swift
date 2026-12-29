import SwiftUI

// MARK: - The one press that does what a note suggests
//
// Some notes come with a solution the site can carry out as it stands: open
// the page it is about, track a figure, turn the lights off, set a watch, put
// an idea on the build list (SR-Main `act/solution.ts`). The web card leads
// with it; so does this one.
//
// Wire (additive — an older server sends none of it):
//
//   Note+detail  "solution": { "kind", "label", "explain", "state": ready|done|undone,
//                              "href"?, "message"?, "undoable" } | null
//   POST api/native/daydream/solve  { "id", "op": "solve" | "undo" }
//        → { "ok": true, "message", "href"? } | { "ok": false, "reason" }
//
// Pressing it counts the note as worth knowing; the site records that.

struct DaydreamSolution: Decodable, Hashable {
    enum State: String { case ready, done, undone }

    /// `open`, `track`, `home`, `watch`, `build` — or one this build has not met.
    let kind: String
    let label: String
    let explain: String
    let state: State
    /// Where it leads, or where it lives once done. A site path or an https address.
    let href: String?
    let message: String?
    let undoable: Bool

    init(kind: String, label: String, explain: String = "", state: State = .ready, href: String? = nil,
         message: String? = nil, undoable: Bool = false) {
        self.kind = kind
        self.label = label
        self.explain = explain
        self.state = state
        self.href = href
        self.message = message
        self.undoable = undoable
    }

    enum CodingKeys: String, CodingKey { case kind, label, explain, state, href, message, undoable }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let label = c.lenient(String.self, .label), !label.isEmpty,
              let state = c.lenient(String.self, .state).flatMap(State.init(rawValue:)) else {
            throw DecodingError.dataCorruptedError(forKey: .label, in: c, debugDescription: "a solution needs a label and a known state")
        }
        self.label = label
        self.state = state
        kind = c.lenient(String.self, .kind) ?? ""
        explain = c.lenient(String.self, .explain) ?? ""
        href = c.lenient(String.self, .href).flatMap { $0.isEmpty ? nil : $0 }
        message = c.lenient(String.self, .message).flatMap { $0.isEmpty ? nil : $0 }
        undoable = c.lenient(Bool.self, .undoable) ?? false
    }

    /// Offered as a choice: not done yet, or taken back.
    var canPress: Bool { state != .done }
    var icon: String { kind == "open" ? "safari" : "bolt" }

    /// This solution after a press the site accepted.
    func pressed(undo: Bool, message: String?, href: String?) -> DaydreamSolution {
        DaydreamSolution(kind: kind, label: label, explain: explain, state: undo ? .undone : .done,
                         href: href ?? self.href, message: message,
                         undoable: !undo && ["track", "home", "watch"].contains(kind))
    }
}

struct DaydreamSolveRequest: Encodable, Equatable {
    let id: String
    let op: String
}

@MainActor
final class DaydreamSolutions: ObservableObject {
    static let shared = DaydreamSolutions()

    /// What was pressed on this phone, over what the note arrived with.
    @Published private(set) var local: [String: DaydreamSolution] = [:]
    @Published private(set) var busy: Set<String> = []
    /// The site's reason, when it would not or could not.
    @Published private(set) var problem: [String: String] = [:]

    private let client = SiteClient.shared

    func solution(for note: DaydreamNote) -> DaydreamSolution? { local[note.id] ?? note.solution }
    func isBusy(_ note: DaydreamNote) -> Bool { busy.contains(note.id) }

    /// Pressed here, and the note as read does not say so yet.
    func pressedHere(_ note: DaydreamNote) -> Bool {
        local[note.id].map { $0.state != note.solution?.state } ?? false
    }

    /// Carry it out, or take it back. What the site did, once it has; nil when it would not.
    @discardableResult
    func run(undo: Bool = false, for note: DaydreamNote) async -> DaydreamSolution? {
        guard let solution = solution(for: note), !busy.contains(note.id) else { return nil }
        busy.insert(note.id)
        problem[note.id] = nil
        defer { busy.remove(note.id) }
        guard let body = try? JSONEncoder().encode(DaydreamSolveRequest(id: note.id, op: undo ? "undo" : "solve")),
              let data = try? await client.post("api/native/daydream/solve", body: body),
              let reply = try? JSONDecoder().decode(Reply.self, from: data) else {
            problem[note.id] = "Not done. The site could not be reached. Try again."
            return nil
        }
        guard reply.ok == true else {
            problem[note.id] = reply.reason ?? "That did not work."
            return nil
        }
        SRHaptic.ok()
        let now = solution.pressed(undo: undo, message: reply.message, href: reply.href)
        local[note.id] = now
        return now
    }

    private struct Reply: Decodable { let ok: Bool?; let message: String?; let href: String?; let reason: String? }
}

/// What came of the press: the site's words, the way to it, and Undo where it
/// can be taken back.
struct DaydreamSolutionBanner: View {
    let solution: DaydreamSolution
    let busy: Bool
    let open: (String) -> Void
    let undo: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(solution.message ?? solution.label)
                .font(SR.Text.body(15))
                .foregroundStyle(SR.ink)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 20) {
                if let href = solution.href {
                    link(solution.kind == "open" ? "Open again" : "Open") { open(href) }
                        .accessibilityIdentifier("daydream-solution-open")
                }
                if solution.undoable {
                    link(busy ? "Undoing…" : "Undo", action: undo)
                        .disabled(busy)
                        .accessibilityIdentifier("daydream-solution-undo")
                }
            }
        }
        .padding(.vertical, 10)
        .padding(.leading, 14)
        .padding(.trailing, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(SR.good.opacity(0.08))
        .overlay(alignment: .leading) { Rectangle().fill(SR.good).frame(width: 3) }
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("daydream-solution-done")
    }

    private func link(_ title: String, action: @escaping () -> Void) -> some View {
        Button {
            SRHaptic.tap()
            action()
        } label: {
            Text(title.uppercased())
                .font(SR.Text.label(12))
                .tracking(1.1)
                .foregroundStyle(SR.accentInk)
                .frame(minHeight: SR.tapTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

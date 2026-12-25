import Foundation

/// What the message box does with words that turn up after they were sent.
///
/// The keyboard holds some input back: a prediction, an autocorrection waiting
/// on the next space, the end of a dictation. Send empties the box, and the
/// keyboard then hands over what it was holding, which is the message just
/// sent or the tail of it. Emptying the box a second time a moment later was
/// tried and did not hold. So words that arrive all at once in an empty box,
/// just after a send, and are the end of what was sent, are not typed.
///
/// Foundation only: the Linux harness compiles and tests it.
struct ComposerRules: Equatable {
    /// How long after a send the keyboard can still be handing over. Dictation
    /// is the slowest.
    static let window: TimeInterval = 1.5

    private(set) var sent = ""
    private(set) var at: Date?

    mutating func didSend(_ text: String, at now: Date = Date()) {
        sent = Self.plain(text)
        at = now
    }

    /// Whether the box going from `before` to `after` is the keyboard giving
    /// back what was sent. One character is always somebody typing.
    func isLeftover(_ after: String, before: String, now: Date = Date()) -> Bool {
        guard let at, now.timeIntervalSince(at) < Self.window, before.isEmpty else { return false }
        let text = Self.plain(after)
        return text.count > 1 && sent.hasSuffix(text)
    }

    /// An autocorrection can change a capital or the full stop on its way.
    private static func plain(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters)).lowercased()
    }
}

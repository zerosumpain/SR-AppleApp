import Foundation

/// The coach and the goals in the demo. SR-Health worked out the page for each
/// way of feeling and wrote them into `health-reads-demo.json`; this picks the
/// one that goes with what was tapped. Kept in memory for the session only.
final class CoachDemo: @unchecked Sendable {
    static let shared = CoachDemo()

    private let answers: [String: Any]
    private let lock = NSLock()
    private var said: [String: Any]?
    private var profile: [String: Any]?
    private var lifted: [String: Any]?
    private var familyOn = false

    init(answers: [String: Any] = ReadDemo.answers) { self.answers = answers }

    /// Nil for anything that is not one of these.
    func route(_ path: String, method: String, body: Data?, now: Date) -> String? {
        lock.lock()
        defer { lock.unlock() }
        let sent = body.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
        let today = ReadDemo.day(now)
        switch (method, path) {
        case ("GET", CoachPath.coach):
            return page(today)
        case ("POST", CoachPath.log):
            switch sent["kind"] as? String {
            case "morning": said = sent
            case "strength": lifted = sent
            default: break
            }
            return page(today)
        case ("POST", CoachPath.profile):
            profile = sent
            // Cleared, so what was raised is over.
            if sent["cleared"] is String { said?["flag"] = false }
            return page(today)
        case ("POST", CoachPath.tryGoal):
            return tried(sent, today)
        case ("POST", CoachPath.goals):
            return #"{"id":"demo-10k"}"#
        default:
            return method == "PATCH" && path.hasPrefix(CoachPath.goals + "/") ? #"{"ok":true}"# : nil
        }
    }

    /// The family's. The demo is the owner's phone; `-SRDemoCoach full` or `light`
    /// makes it somebody else's, for the photographs.
    func family(_ path: String, method: String, now: Date) -> String? {
        var whose = "own"
        #if DEBUG
        let words = ProcessInfo.processInfo.arguments
        if let i = words.firstIndex(of: "-SRDemoCoach"), i + 1 < words.count { whose = words[i + 1] }
        #endif
        let light = #"{"day":"2030-06-12","word":"Flying","line":"You’re having your best day this week.","notes":[{"title":"Your best day this week","line":"11,240 steps already, more than any day in the last seven."},{"title":"An hour of moving about","line":"That’s what keeps hearts and bones strong, and you’ve done it today."},{"title":"You slept well","line":"9 hours 20 last night. Sleep is when you grow."}]}"#
        lock.lock()
        defer { lock.unlock() }
        if path.hasSuffix("/today") {
            if whose == "light" { return #"{"kind":"light","light":\#(light)}"# }
            return page(ReadDemo.day(now)).map { #"{"kind":"full","read":\#($0)}"# }
        }
        if method == "POST" { familyOn.toggle() }
        if whose == "own" { return #"{"kind":"own","on":false,"children":[{"name":"Robin","light":\#(light)}],"others":["Alex"]}"# }
        return #"{"kind":"\#(whose)","on":\#(familyOn),"children":[],"others":[]}"#
    }

    /// Which of the mornings this one is. PURE.
    static func morning(_ said: [String: Any]?) -> String {
        guard let said else { return "coach" }
        func number(_ key: String) -> Int? { said[key] as? Int }
        if said["flag"] as? Bool == true { return "demo/coach/stop" }
        if said["ill"] as? String == "body" { return "demo/coach/ill" }
        if (number("pain") ?? 0) >= 4 { return "demo/coach/sore" }
        if (number("energy") ?? 3) <= 2 || (number("legs") ?? 3) <= 1 { return "demo/coach/tired" }
        return "demo/coach/well"
    }

    private func page(_ today: ReadWords.Day) -> String? {
        guard var answer = answers[Self.morning(said)] as? [String: Any] else { return nil }
        answer["evidence"] = answers["demo/evidence"]
        if let profile { answer["profile"] = profile }
        var logs = said.map { [$0] } ?? []
        if var brief = answer["brief"] as? [String: Any] {
            if let lifted {
                logs.append(lifted)
                brief["strength"] = NSNull()
            }
            // Asked for, so it is the routine with some weeks behind it.
            if profile?["weights"] as? Bool == true, brief["weights"] is [String: Any],
               var weights = answers["demo/weights/\(profile?["kit"] as? String ?? "gym")"] as? [String: Any] {
                weights["where"] = profile?["gym"] ?? NSNull()
                brief["weights"] = weights
            }
            answer["brief"] = brief
        }
        answer["today"] = logs
        return ReadDemo.text(answer, today: today)
    }

    /// There are two goals the demo has an answer to: the one it has, and one
    /// there is no time for.
    private func tried(_ spec: [String: Any], _ today: ReadWords.Day) -> String? {
        let due = (spec["due"] as? String).flatMap { ReadWords.Day($0) }?.number ?? today.number
        let its = (spec["metric"] as? String) == "race" && (spec["metres"] as? Double) == 10_000 && (spec["target"] as? Double) == 2880
        if its, due - today.number > 42 { return answers["demo/goals/yes"].flatMap { ReadDemo.text($0, today: today) } }
        if spec["metric"] as? String == "vo2max", (spec["target"] as? Double ?? 0) > 50, due - today.number < 200 {
            return answers["demo/goals/no"].flatMap { ReadDemo.text($0, today: today) }
        }
        return #"{"ok":false,"error":"This is the demo, so only its own goal can be worked out here.","due":null,"dueWords":null,"target":null,"targetWords":null}"#
    }
}

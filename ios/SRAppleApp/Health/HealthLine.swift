import Foundation

// The Health tab as one line (John, 2026-12-22, of Home: "i want the same
// design system approach to flow through").
//
// The sentence answers what the tab is opened for, "how am I doing", and then
// says why: what is furthest from your own normal, or that nothing is. The
// stops down the line are `HomeBody`'s, the very ones Home's tail runs
// through; what is decided here is the sentence, and the ways on at the foot.
//
// Foundation only and pure, so every rule is a unit test the Linux harness
// runs (`scripts/home-check.sh`).
enum HealthLine {
    struct Facts: Equatable {
        /// The owner's, from the site. Nil on everybody else's phone.
        var readiness: HomeBriefing.Readiness?
        var body = HomeBody.Facts()
        /// Nothing real was measured: the figures are a demonstration.
        var mock = false
        /// The health service did not answer.
        var silent = false
    }

    // MARK: - The sentence

    static func sentence(_ f: Facts) -> LineSentence {
        if f.silent {
            return LineSentence(runs: [.init("Health is not answering.", .bad), .init(" What this iPhone reads is still here.")])
        }
        if f.mock {
            return LineSentence(runs: [.init("These figures are made up.", .strong),
                                       .init(" Nothing real was measured in this window, so this is a demonstration.")])
        }
        let why = standsOut(f.body)
        if let readiness = f.readiness {
            return LineSentence(runs: opening(readiness) + (why.isEmpty ? [] : [.init(" ")] + why))
        }
        if !why.isEmpty { return LineSentence(runs: why) }
        let mine = f.body.steps.first(where: \.me)?.steps ?? 0
        return LineSentence(runs: HomeLine.moving(f.body.rings, steps: mine) ?? [.init("Nothing from Apple Health yet today.")])
    }

    private static func opening(_ readiness: HomeBriefing.Readiness) -> [LineSentence.Run] {
        let score = Int(readiness.score.rounded())
        if readiness.label.lowercased() == "primed" {
            return [.init("You’re "), .init("primed at \(score)", .good), .init(" today.")]
        }
        return [.init("Readiness is "), .init("\(score)", score < 40 ? .bad : .strong), .init(" today.")]
    }

    /// One figure a long way from your normal, in words.
    private struct Odd {
        let lead: String
        let amount: String
        var tail = ""
        let good: Bool
        /// 1 is only just worth saying.
        let size: Double
    }

    /// The two things furthest from your normal, anything bad first. Said
    /// plainly when nothing is, and not at all when nothing could be compared.
    private static func standsOut(_ f: HomeBody.Facts) -> [LineSentence.Run] {
        // Recovery is mostly HRV: with the one worth saying, the other is the
        // same news twice.
        let recovery = recovery(f), told = (recovery?.size ?? 0) >= 1
        let all = [sleep(f), recovery, heart(f), told ? nil : hrv(f)].compactMap { $0 }
        guard !all.isEmpty else { return [] }
        let odd = all.filter { $0.size >= 1 }.sorted { a, b in
            a.good == b.good ? a.size > b.size : b.good
        }
        guard let first = odd.first else { return [.init("Nothing is far from your normal.")] }
        var runs = words(first, starting: true)
        if odd.count > 1 {
            runs.append(.init(odd[1].good == first.good ? " and " : ", but "))
            runs += words(odd[1], starting: false)
        }
        return runs + [.init(".")]
    }

    private static func words(_ odd: Odd, starting: Bool) -> [LineSentence.Run] {
        let lead = LineSentence.Run(starting ? odd.lead.uppercasedFirst : odd.lead)
        let amount = LineSentence.Run(odd.amount, odd.good ? .good : .bad)
        return [lead, amount] + (odd.tail.isEmpty ? [] : [.init(odd.tail)])
    }

    /// Three quarters of an hour either way.
    private static func sleep(_ f: HomeBody.Facts) -> Odd? {
        guard let by = against("sleep", f) else { return nil }
        return Odd(lead: "you slept ", amount: "\(HomeBriefing.hours(abs(by))) \(by > 0 ? "more" : "less")", tail: " than usual",
                   good: by > 0, size: abs(by) / 0.75)
    }

    /// Under a third is the strap's own red, whatever is usual for you. Else
    /// a drop of twelve, which is what colours its stop, or a rise of twenty.
    private static func recovery(_ f: HomeBody.Facts) -> Odd? {
        guard let r = f.figures.first(where: { $0.key == "recovery" && $0.value > 0 }) else { return nil }
        let by = r.against
        if r.value < 34 { return Odd(lead: "your recovery is only ", amount: r.shown, good: false, size: max(1, abs(by ?? 0) / 12)) }
        guard let by else { return nil }
        return Odd(lead: "your recovery is ", amount: beside(by), good: by > 0, size: abs(by) / (by < 0 ? 12 : 20))
    }

    /// Four beats. Lower is the body recovering.
    private static func heart(_ f: HomeBody.Facts) -> Odd? {
        guard let by = against("rhr", f) else { return nil }
        return Odd(lead: "your resting heart rate is ", amount: beside(by), good: by < 0, size: abs(by) / 4)
    }

    /// A fifth of your own normal, which is anywhere from 20 to 120.
    private static func hrv(_ f: HomeBody.Facts) -> Odd? {
        guard let by = against("hrv", f), let usual = f.figures.first(where: { $0.key == "hrv" })?.usual, usual > 0 else { return nil }
        return Odd(lead: "your HRV is ", amount: beside(by), good: by > 0, size: abs(by) / (usual * 0.2))
    }

    private static func against(_ key: String, _ f: HomeBody.Facts) -> Double? {
        f.figures.first { $0.key == key && $0.value > 0 }?.against
    }

    /// "6 above normal".
    private static func beside(_ by: Double) -> String {
        "\(Int(abs(by).rounded())) \(by > 0 ? "above" : "below") normal"
    }

    // MARK: - The stops

    /// Down to and including the heart, then the rest: the day's heart rate is
    /// drawn between the two. `apart` is the site's word for the Watch and the
    /// strap disagreeing about the night (`differ`). PURE.
    static func stops(_ f: HomeBody.Facts, apart: String? = nil) -> (night: [HomeBody.Stop], day: [HomeBody.Stop]) {
        let all = HomeBody.page(f).map { stop -> HomeBody.Stop in
            guard stop.kind == .sleep, let apart else { return stop }
            var stop = stop
            stop.detail = [stop.detail, differ(apart)].compactMap { $0 }.joined(separator: " · ")
            return stop
        }
        let night: Set<HomeBody.Stop.Kind> = [.sleep, .recovery, .hrv, .heart]
        return (all.filter { night.contains($0.kind) }, all.filter { !night.contains($0.kind) })
    }

    /// The site says "SpO₂ apart", cut to fit a tile's one line. A stop has
    /// the room to say what is. PURE.
    static func differ(_ headline: String) -> String {
        let tail = " apart"
        guard headline.hasSuffix(tail) else { return headline }
        let what = String(headline.dropLast(tail.count))
        // "breathing", but SpO₂ and HRV as they are written.
        let coined = what.prefix { $0 != " " }.dropFirst().contains(where: \.isUppercase)
        return "Watch and strap differ on " + (coined ? what : what.prefix(1).lowercased() + what.dropFirst())
    }

    // MARK: - The ways on

    /// What is behind the pages this one leads to, from the site's longer read.
    struct Behind: Equatable {
        /// What has crossed its line, and what is close to it, by name.
        var tripped: [String] = []
        var close: [String] = []
        /// Something is being watched at all.
        var watching = false
        /// What the daydream loop noticed and nobody has answered.
        var noticed = 0
        /// The segment whose best is nearest.
        var nearest: String?
        var improving = 0
        var slipping = 0
        /// The goal being trained for, and how that is going in a word or two.
        var aim: String?
        var aimed: String?
        /// The site compared any segments at all.
        var compared = false
    }

    struct Door: Equatable, Identifiable {
        enum Kind: String, CaseIterable { case goals, sleep, activities, insights, routes, segments }

        let kind: Kind
        let title: String
        let detail: String
        var figure: String? = nil
        var tone: HomeInsight.Tone = .plain

        var id: String { kind.rawValue }
        var spoken: String { "\([title, figure].compactMap { $0 }.joined(separator: ", ")). \(detail)" }
    }

    /// Every page Health leads to that no stop above already opens: last night
    /// opens Sleep and the week opens Activities, so those two are here only
    /// on a morning when there is no night, or no week, to stop at. PURE.
    static func doors(_ b: Behind, stops: [HomeBody.Stop.Kind]) -> [Door] {
        var doors = [goals(b)]
        if !stops.contains(.sleep) { doors.append(Door(kind: .sleep, title: "Sleep", detail: "Last night, Watch and WHOOP")) }
        if !stops.contains(.week) { doors.append(Door(kind: .activities, title: "Activities", detail: "Every workout")) }
        return doors + [insights(b), Door(kind: .routes, title: "Routes", detail: "Plan, save and follow"), segments(b)]
    }

    private static func goals(_ b: Behind) -> Door {
        Door(kind: .goals, title: "Goals", detail: b.aim ?? "Set one, and see what is within reach", figure: b.aimed)
    }

    private static func insights(_ b: Behind) -> Door {
        if !b.tripped.isEmpty {
            return Door(kind: .insights, title: "Insights", detail: b.tripped.joined(separator: ", "), figure: "Tripped", tone: .bad)
        }
        if !b.close.isEmpty {
            return Door(kind: .insights, title: "Insights", detail: b.close.joined(separator: ", "), figure: "Close", tone: .warn)
        }
        let detail = b.noticed > 0 ? "\(b.noticed) thing\(b.noticed == 1 ? "" : "s") noticed"
            : b.watching ? "Nothing has tripped" : "The read, forecasts and the verdict"
        return Door(kind: .insights, title: "Insights", detail: detail)
    }

    private static func segments(_ b: Behind) -> Door {
        // The thing worth going out for, first.
        let detail = b.nearest.map { "Best in reach: \($0)" }
            ?? (b.compared ? "\(b.improving) improving, \(b.slipping) slipping" : "Your efforts, compared")
        return Door(kind: .segments, title: "Segments", detail: detail)
    }
}

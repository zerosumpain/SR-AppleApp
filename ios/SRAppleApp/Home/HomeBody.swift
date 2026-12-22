import Foundation

// Under today's stops the same line runs on into your body (John, 2026-12-22:
// "include some health information on the long tail"): last night, recovery and
// resting heart rate against your normal, today's rings and steps, and the
// week's training. Unlike the stops above it is always there: nothing here
// needs you, it is what the page is worth scrolling for.
//
// The owner's figures are the site's; rings and steps are this phone's and the
// family's, so everybody has a tail. Two of the site's habits matter here: a
// day the strap was off arrives as nought, which is a silence and not a
// reading, and recovery comes with nothing to compare it to. So noughts are
// dropped, and what the site does not compare is held against its own days.
//
// Foundation only and pure, so every rule is a unit test the Linux harness
// runs (`scripts/home-check.sh`).
enum HomeBody {
    /// One of /health's figures, as today sits in its last fortnight.
    struct Figure: Equatable {
        let key: String
        let value: Double
        /// With its unit: "7h 24m", "52 bpm", "68%".
        let shown: String
        /// The site's own comparison, in the figure's unit: a night against
        /// the week's, a resting heart rate against the month's.
        let delta: Double?
        /// Oldest first, today last. Empty until the site's longer answer is in.
        var series: [Double] = []

        /// The days that were measured at all, the last fortnight of them.
        var days: [Double] { Array(series.filter { $0 > 0 }.suffix(14)) }

        /// The mean of the days before this. Three are the fewest that are
        /// anybody's normal.
        var usual: Double? {
            let before = days.dropLast()
            guard before.count >= 3 else { return nil }
            return before.reduce(0, +) / Double(before.count)
        }

        /// Against your normal: the site's comparison where it makes one in
        /// this figure's own unit, else its own days. HRV's is a per cent
        /// against yesterday, which is neither.
        var against: Double? {
            if key != "hrv", let delta { return delta }
            return usual.map { value - $0 }
        }
    }

    /// The last seven days of training.
    struct Week: Equatable {
        let activities: Int
        let distanceKm: Double
        let minutes: Int
    }

    struct Facts: Equatable {
        var figures: [Figure] = []
        var rings: [HomeBriefing.Ring] = []
        /// Everybody's steps so far today, yours among them.
        var steps: [HomeBriefing.Stepper] = []
        /// Your steps a day up to yesterday, oldest first, from this phone.
        var stepDays: [Double] = []
        var week: Week?
        /// Kilometres on each of the last seven days, today last.
        var weekDays: [Double] = []
    }

    struct Stop: Equatable, Identifiable {
        enum Kind: String, CaseIterable { case sleep, recovery, hrv, heart, rings, steps, week }

        let kind: Kind
        let title: String
        var detail: String? = nil
        let figure: String
        var trend: LineTrend? = nil
        var tone: HomeInsight.Tone = .plain

        var id: String { kind.rawValue }

        /// Which of Settings → Home's switches it answers to.
        var source: HomeInsight.Source {
            switch kind {
            case .sleep: return .sleep
            case .recovery: return .readiness
            case .hrv, .heart, .week: return .vitals
            case .rings: return .rings
            case .steps: return .steps
            }
        }

        /// "Resting heart rate, 52 bpm. 2 below your normal"
        var spoken: String { detail.map { "\(title), \(figure). \($0)" } ?? "\(title), \(figure)" }
    }

    /// Top to bottom: last night, how you came out of it, today, the week. PURE.
    static func stops(_ f: Facts, shows: (HomeInsight.Source) -> Bool = { _ in true }) -> [Stop] {
        [sleep(f), recovery(f), heart(f), rings(f), steps(f), week(f)].compactMap { $0 }.filter { shows($0.source) }
    }

    /// The same stops on the page that is all about them, the Health tab: HRV
    /// as well, and not the rings, which are what that page's line leaves
    /// from. PURE.
    static func page(_ f: Facts) -> [Stop] {
        [sleep(f), recovery(f), hrv(f), heart(f), steps(f), week(f)].compactMap { $0 }
    }

    // MARK: - Last night

    private static func figure(_ key: String, _ f: Facts) -> Figure? {
        f.figures.first { $0.key == key && $0.value > 0 }
    }

    private static func sleep(_ f: Facts) -> Stop? {
        guard let night = figure("sleep", f) else { return nil }
        // In hours.
        let short = (night.against ?? 0) <= -0.75
        return Stop(kind: .sleep, title: "Last night",
                    detail: normal(night.against, least: 0.15, over: "more than", under: "less than", amount: HomeBriefing.hours),
                    figure: night.shown, trend: days(night), tone: short ? .warn : .plain)
    }

    private static func recovery(_ f: Facts) -> Stop? {
        guard let r = figure("recovery", f) else { return nil }
        // Under a third is the strap's own red; a big drop is worth a colour.
        let tone: HomeInsight.Tone = r.value < 34 ? .bad : (r.against ?? 0) <= -12 ? .warn : .plain
        return Stop(kind: .recovery, title: "Recovery", detail: normal(r.against, least: 2, amount: whole), figure: r.shown,
                    trend: days(r), tone: tone)
    }

    private static func hrv(_ f: Facts) -> Stop? {
        guard let ms = figure("hrv", f) else { return nil }
        // A fifth under your own normal is the body saying something.
        let low = ms.usual.map { ms.value <= $0 * 0.8 } ?? false
        return Stop(kind: .hrv, title: "HRV", detail: normal(ms.against, least: 2, amount: whole), figure: ms.shown,
                    trend: days(ms), tone: low ? .warn : .plain)
    }

    private static func heart(_ f: Facts) -> Stop? {
        guard let bpm = figure("rhr", f) else { return nil }
        return Stop(kind: .heart, title: "Resting heart rate", detail: normal(bpm.against, least: 1, amount: whole), figure: bpm.shown,
                    trend: days(bpm), tone: (bpm.against ?? 0) >= 4 ? .warn : .plain)
    }

    /// "2 below your normal", "18m more than your normal", "About your
    /// normal". Nil with nothing to hold it against: no claim is made up.
    static func normal(_ delta: Double?, least: Double, over: String = "above", under: String = "below",
                       amount: (Double) -> String) -> String? {
        guard let delta else { return nil }
        guard abs(delta) >= least else { return "About your normal" }
        return "\(amount(abs(delta))) \(delta > 0 ? over : under) your normal"
    }

    private static func whole(_ value: Double) -> String { String(Int(value.rounded())) }

    private static func days(_ figure: Figure) -> LineTrend? {
        let trend = LineTrend.days(figure.days)
        return trend.drawable ? trend : nil
    }

    // MARK: - Today

    /// How many are closed, and what is left of the rest.
    private static func rings(_ f: Facts) -> Stop? {
        let rings = f.rings.filter { $0.goal > 0 }
        guard !rings.isEmpty else { return nil }
        let trend = LineTrend.goals(rings.map(\.fraction))
        let open = rings.filter { $0.fraction < 1 }
        guard !open.isEmpty else {
            return Stop(kind: .rings, title: "Today’s rings", detail: sentence(rings.map(\.label)), figure: "Closed", trend: trend, tone: .good)
        }
        let left = open.map { "\(max(1, Int(($0.goal - $0.value).rounded()))) \($0.unit)" }
        return Stop(kind: .rings, title: "Today’s rings", detail: "\(sentence(left)) to go",
                    figure: "\(rings.count - open.count) of \(rings.count)", trend: trend)
    }

    /// Yours so far, and where that puts you in the family.
    private static func steps(_ f: Facts) -> Stop? {
        guard let mine = f.steps.first(where: \.me)?.steps, mine > 0 else { return nil }
        let best = f.steps.filter { !$0.me }.max { $0.steps < $1.steps }
        let detail: String?
        if let best, best.steps > mine {
            detail = "\(HomeBriefing.grouped(best.steps - mine)) behind \(best.name)"
        } else if let best, best.steps == mine {
            detail = "Level with \(best.name)"
        } else if best != nil {
            detail = "Ahead of everyone"
        } else {
            detail = f.stepDays.last.map { "\(HomeBriefing.grouped(Int($0.rounded()))) yesterday" }
        }
        let bars = LineTrend.bars(Array(f.stepDays.suffix(6)) + [Double(mine)])
        return Stop(kind: .steps, title: "Steps so far", detail: detail, figure: HomeBriefing.grouped(mine),
                    trend: f.stepDays.isEmpty ? nil : bars)
    }

    // MARK: - The week

    private static func week(_ f: Facts) -> Stop? {
        guard let week = f.week else { return nil }
        let title = "This week’s training"
        guard week.activities > 0 else { return Stop(kind: .week, title: title, detail: "Nothing recorded yet", figure: "0 km") }
        let count = "\(week.activities) activit\(week.activities == 1 ? "y" : "ies")"
        let time = HomeBriefing.hours(Double(week.minutes) / 60)
        let bars = LineTrend.bars(f.weekDays)
        // A week in the gym has no distance: the time is its figure.
        let far = week.distanceKm >= 0.1
        return Stop(kind: .week, title: title, detail: far ? "\(count) · \(time)" : count,
                    figure: far ? String(format: "%.1f km", week.distanceKm) : time, trend: bars.drawable ? bars : nil)
    }

    /// "188 kcal, 8 min and 3 h".
    private static func sentence(_ words: [String]) -> String {
        guard words.count > 1, let last = words.last else { return words.first ?? "" }
        return words.dropLast().joined(separator: ", ") + " and " + last
    }
}

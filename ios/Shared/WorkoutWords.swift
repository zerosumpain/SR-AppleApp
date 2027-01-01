import Foundation

/// Figures as a wrist shows them and as a voice says them. They differ: "6:10"
/// is read aloud as a time of day.
enum WorkoutWords {
    static func clock(_ seconds: Double) -> String {
        let s = max(0, Int(seconds.rounded(.down)))
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
    }

    static func pace(_ secondsPerKm: Double?) -> String {
        guard let p = secondsPerKm, p.isFinite, p > 0, p < 3600 else { return "—" }
        return clock(p.rounded())
    }

    static func km(_ metres: Double) -> String { String(format: metres < 99_950 ? "%.2f" : "%.1f", metres / 1000) }
    static func whole(_ v: Double?) -> String { v.map { String(Int($0.rounded())) } ?? "—" }
    static func one(_ v: Double?) -> String { v.map { String(format: "%.1f", $0) } ?? "—" }

    static func counted(_ n: Int, _ thing: String) -> String { "\(n) \(thing)\(n == 1 ? "" : "s")" }

    /// "40 minutes", "1 hour 10", "90 seconds".
    static func spell(_ seconds: Double) -> String {
        let s = Int(seconds.rounded())
        if s < 120, s % 60 != 0 { return counted(s, "second") }
        let m = Int((seconds / 60).rounded())
        guard m >= 60 else { return counted(m, "minute") }
        return m % 60 == 0 ? counted(m / 60, "hour") : "\(counted(m / 60, "hour")) \(m % 60)"
    }

    /// "6 minutes 10 a kilometre".
    static func spellPace(_ secondsPerKm: Double) -> String {
        let s = Int(secondsPerKm.rounded())
        return s % 60 == 0 ? counted(s / 60, "minute") : "\(counted(s / 60, "minute")) \(s % 60)"
    }
}

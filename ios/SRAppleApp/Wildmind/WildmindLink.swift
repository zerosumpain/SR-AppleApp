import Foundation

/// Where a Wildmind link leads.
///
///     sr://wildmind
///     sr://wildmind/stats
///     sr://wildmind/inventions
///     sr://wildmind/invention?id=<id>
///     sr://wildmind/talk | chronicle | map | world
///
/// A death's alert carries the stats page and a discovery's the invention it
/// is about, as `url` (all that is left on a phone that hides what its
/// notifications say). A page this build has not heard of is the valley's own
/// page: a newer site must never send a tap nowhere.
///
/// Foundation only, so the Linux harness can compile and run it.
struct WildmindLink: Equatable, Hashable, Sendable {
    enum Place: Equatable, Hashable, Sendable {
        case valley, stats, inventions, talk, chronicle, map, world
        case invention(String)
    }

    var place: Place = .valley

    static let category = "wildmind"

    static func from(url: URL) -> WildmindLink? {
        guard url.scheme?.lowercased() == "sr", url.host?.lowercased() == "wildmind" else { return nil }
        switch url.path.split(separator: "/").first?.lowercased() {
        case "stats"?: return .init(place: .stats)
        case "inventions"?: return .init(place: .inventions)
        case "invention"?:
            let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
            // One it cannot name is somewhere in the panel.
            return .init(place: cleanId(items.first { $0.name == "id" }?.value).map(Place.invention) ?? .inventions)
        case "talk"?: return .init(place: .talk)
        case "chronicle"?: return .init(place: .chronicle)
        case "map"?: return .init(place: .map)
        case "world"?: return .init(place: .world)
        default: return .init()
        }
    }

    static func from(link raw: String) -> WildmindLink? {
        URL(string: raw.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { from(url: $0) }
    }

    /// A tapped notification's page. One with no link this build can read is
    /// still about the valley.
    static func from(category: String, userInfo: [AnyHashable: Any]) -> WildmindLink? {
        if let link = (userInfo["url"] as? String).flatMap({ from(link: $0) }) { return link }
        return category == Self.category ? .init() : nil
    }

    var url: URL {
        let path: String
        switch place {
        case .valley: path = ""
        case .stats: path = "/stats"
        case .inventions: path = "/inventions"
        case .talk: path = "/talk"
        case .chronicle: path = "/chronicle"
        case .map: path = "/map"
        case .world: path = "/world"
        case .invention(let id): path = "/invention?id=\(id)"
        }
        return URL(string: "sr://wildmind\(path)")!
    }

    /// An invention's id as the valley mints them; anything else is dropped,
    /// so a link can never ask for something else.
    static func cleanId(_ raw: String?) -> String? {
        guard let raw, raw.range(of: #"^[A-Za-z0-9_-]{1,80}$"#, options: .regularExpression) != nil else { return nil }
        return raw
    }
}

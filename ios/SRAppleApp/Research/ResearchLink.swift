import Foundation

/// A link to research: the board, or one run. A notice sends the site's own
/// path (`/research` or `/research/<id>`); inside the app it is
/// `sr://research[/<id>]`.
struct ResearchLink: Equatable, Hashable {
    var runId: String? = nil

    private static func clean(_ id: String?) -> String? {
        guard let id, id.range(of: #"^[A-Za-z0-9_-]{1,64}$"#, options: .regularExpression) != nil else { return nil }
        return id
    }

    static func from(url: URL) -> ResearchLink? {
        let scheme = url.scheme?.lowercased()
        let parts = url.path.split(separator: "/").map(String.init)
        if scheme == "sr" {
            guard url.host?.lowercased() == "research", parts.count <= 1 else { return nil }
            return ResearchLink(runId: clean(parts.first))
        }
        guard scheme == "https" || scheme == "http" else { return nil }
        return fromParts(parts)
    }

    /// The site's path, or a whole address of it. `/research/made` and the
    /// other pages under it are not runs.
    static func from(path raw: String) -> ResearchLink? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.lowercased().hasPrefix("sr://") { return URL(string: trimmed).flatMap(from(url:)) }
        let absolute = trimmed.hasPrefix("/") ? "https://site.invalid" + trimmed : trimmed
        return URL(string: absolute).flatMap(from(url:))
    }

    private static func fromParts(_ parts: [String]) -> ResearchLink? {
        guard parts.first == "research", parts.count <= 2 else { return nil }
        guard parts.count == 2 else { return ResearchLink() }
        if ["made", "studio", "checks"].contains(parts[1]) { return nil }
        return clean(parts[1]).map { ResearchLink(runId: $0) }
    }

    /// A tapped notification's `url`.
    static func from(userInfo: [AnyHashable: Any]) -> ResearchLink? {
        (userInfo["url"] as? String).flatMap(from(path:))
    }

    var url: URL {
        URL(string: "sr://research" + (runId.map { "/" + $0 } ?? "")) ?? URL(string: "sr://research")!
    }
}

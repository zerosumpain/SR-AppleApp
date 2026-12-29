import Foundation
import Combine

/// What the desk says to something done to a story: the parts that were changed.
struct NewsActed: Decodable {
    let favourite: Bool?
    /// 1, -1 or 0, and what else there is to follow or leave out from here.
    let vote: Int?
    let topics: [String]?

    @MainActor static func send(_ action: NewsAction, on story: NewsStory) async throws -> NewsActed {
        let body = try JSONEncoder().encode(["action": action.rawValue, "source": story.source, "id": story.storyId])
        let data = try await SiteClient.shared.post("api/native/news/actions", body: body)
        return (try? JSONDecoder().decode(NewsActed.self, from: data)) ?? NewsActed(favourite: nil, vote: nil, topics: nil)
    }
}

/// A story just marked, and the topics it offers.
struct NewsMarked: Equatable {
    let key: String
    let vote: Int
    let topics: [String]

    /// "Follow SQLite", or "Leave out golf". PURE.
    var verb: String { vote == 1 ? "Follow" : "Leave out" }
}

/// What the news screen knows.
@MainActor
final class NewsStore: ObservableObject {
    @Published private(set) var feed: NewsFeed?
    @Published private(set) var loading = false
    @Published var view: NewsView = .top
    @Published var sort: String = "time"
    @Published var message: String?
    /// Rows whose state this session has changed, laid over the server's answer
    /// so a tap shows immediately rather than at the next refresh.
    @Published private(set) var savedOverrides: [String: Bool] = [:]
    @Published private(set) var keptOverrides: Set<String> = []
    @Published private(set) var voteOverrides: [String: Int] = [:]
    /// The last story marked here, while its topics are on offer under it.
    @Published var marked: NewsMarked?
    /// The picture, worked out once for each answer and not for each redraw.
    @Published private(set) var dots: [NewsLine.Dot] = []
    /// Stories with an action on its way. One per story, not one for the
    /// desk: a second story's tap must not be swallowed by the first's.
    @Published private(set) var busyKeys: Set<String> = []
    /// Which `load` is current. Switching views mid-read starts another; the
    /// older answer must not land on the newer view.
    private var generation = 0
    /// Bumped by every action, so a read that started before one does not wipe
    /// the override that action just set.
    private var mutations = 0

    private let client = SiteClient.shared

    /// The rows of the view that is chosen: none until its own have come.
    var stories: [NewsStory] { feed.flatMap { $0.view == view.rawValue ? $0.stories : nil } ?? [] }

    /// The site this phone talks to marks stories and keeps topics.
    var hasTopics: Bool { feed?.brief != nil }

    func vote(_ story: NewsStory) -> Int { voteOverrides[story.key] ?? story.vote ?? 0 }

    func isSaved(_ story: NewsStory) -> Bool {
        savedOverrides[story.key] ?? story.favourite ?? (view == .favourites)
    }

    func isKept(_ story: NewsStory) -> Bool {
        keptOverrides.contains(story.key) || story.kept
    }

    func load(force: Bool = false) async {
        generation += 1
        let mine = generation
        let asked = view
        let mutationsAtStart = mutations
        loading = true
        defer { if mine == generation { loading = false } }
        do {
            var path = "api/native/news?view=\(view.rawValue)&sort=\(sort)"
            if force { path += "&fresh=1" }
            let result: NewsFeed = try await client.send(path)
            guard mine == generation, view == asked else { return }
            feed = result
            dots = NewsLine.field(result.stories, brief: result.brief, gap: NewsFieldView.gap)
            sort = result.sort
            // The server's answer is authoritative again after a refresh; an
            // override that outlived its round trip would show a stale tick.
            // Not if an action ran meanwhile: this answer predates it.
            if mutationsAtStart == mutations, busyKeys.isEmpty {
                savedOverrides.removeAll()
                keptOverrides.removeAll()
                voteOverrides.removeAll()
            }
            message = nil
        } catch SiteError.expired {
            guard mine == generation else { return }
            message = "This iPhone needs pairing again."
        } catch {
            // Opening a story while this was on its way is not a failure.
            guard mine == generation, !Task.isCancelled else { return }
            // A desk that has stories on screen keeps them. Replacing a readable
            // list with an error because a refresh failed is worse than the
            // stale list, and the wire is flaky by nature.
            message = feed?.view != asked.rawValue
                ? error.localizedDescription
                : "Could not refresh. This is what loaded last."
        }
    }

    func select(_ next: NewsView) async {
        guard next != view else { return }
        view = next
        // `best` ranks on heat, not points: raw scores are not comparable across
        // wires and one wire reports none at all, so a points default made
        // "best" mean "best on the two wires that vote".
        sort = next == .best ? "heat" : "time"
        marked = nil
        // What is on screen stays until the next view is here: the top of the page
        // is the same in every one, and emptying it would throw the reader back up.
        await load()
    }

    func act(_ action: NewsAction, on story: NewsStory) async {
        guard !busyKeys.contains(story.key) else { return }
        busyKeys.insert(story.key)
        mutations += 1
        defer { busyKeys.remove(story.key); mutations += 1 }
        do {
            let done = try await NewsActed.send(action, on: story)
            switch action {
            case .favourite:
                let nowSaved = done.favourite ?? !isSaved(story)
                savedOverrides[story.key] = nowSaved
                message = nowSaved ? "Saved." : "Removed from saved."
            case .more, .less:
                let vote = done.vote ?? 0
                voteOverrides[story.key] = vote
                marked = vote == 0 ? nil : NewsMarked(key: story.key, vote: vote, topics: done.topics ?? [])
                message = NewsLine.markSaid(vote)
            case .graph:
                keptOverrides.insert(story.key)
                message = "Kept in the graph."
            case .note:
                message = "Linked in a note."
            case .research:
                message = "Research commissioned."
            }
        } catch SiteError.expired {
            message = "This iPhone needs pairing again."
        } catch {
            message = error.localizedDescription
        }
    }
}

/// One opened story.
@MainActor
final class StoryStore: ObservableObject {
    @Published private(set) var article: NewsArticle?
    @Published private(set) var loading = false
    @Published var message: String?
    /// What something done to it came to. Apart from `message`, which is why there is no article.
    @Published var said: String?
    /// Nil until this screen changes it — before that the server's `favourite`
    /// is the answer, and a `false` default would show an unsaved bookmark on a
    /// story that is in fact saved.
    @Published private(set) var savedOverride: Bool?

    @Published private(set) var voteOverride: Int?
    @Published var marked: NewsMarked?

    private let client = SiteClient.shared

    var isSaved: Bool { savedOverride ?? article?.favourite ?? false }

    func load(source: String, id: String) async {
        loading = true
        defer { loading = false }
        do {
            article = try await client.send("api/native/news/story/\(source)/\(id)")
            message = nil
        } catch {
            message = error.localizedDescription
        }
    }

    func act(_ action: NewsAction, on story: NewsStory) async {
        do {
            let done = try await NewsActed.send(action, on: story)
            switch action {
            case .favourite:
                let nowSaved = done.favourite ?? !isSaved
                savedOverride = nowSaved
                said = nowSaved ? "Saved." : "Removed from saved."
            case .more, .less:
                let vote = done.vote ?? 0
                voteOverride = vote
                marked = vote == 0 ? nil : NewsMarked(key: story.key, vote: vote, topics: done.topics ?? [])
                said = NewsLine.markSaid(vote)
            case .graph: said = "Kept in the graph."
            case .note: said = "Linked in a note."
            case .research: said = "Research commissioned."
            }
        } catch SiteError.expired {
            said = "This iPhone needs pairing again."
        } catch {
            said = error.localizedDescription
        }
    }
}

/// The reader's own topics: what they follow, and what they leave out.
@MainActor
final class NewsTopicsStore: ObservableObject {
    @Published private(set) var topics: NewsTopics?
    @Published private(set) var busy = false
    @Published var wrong: String?
    /// Goes up with each change, so the page behind knows to read again.
    @Published private(set) var changes = 0

    enum Change: String { case follow, mute, remove, unmark }

    private struct Ask: Encodable {
        let op: String
        var word: String? = nil
        var key: String? = nil
    }

    func load() async {
        do {
            topics = try await SiteClient.shared.send("api/native/news/topics")
            wrong = nil
        } catch {
            wrong = error.localizedDescription
        }
    }

    /// `what`: the word, or the story's key for `.unmark`. True if the site took it.
    @discardableResult
    func change(_ change: Change, _ what: String) async -> Bool {
        guard !busy else { return false }
        busy = true
        defer { busy = false }
        do {
            let ask = change == .unmark ? Ask(op: change.rawValue, key: what) : Ask(op: change.rawValue, word: what)
            let data = try await SiteClient.shared.post("api/native/news/topics", body: JSONEncoder().encode(ask))
            topics = try JSONDecoder().decode(NewsTopics.self, from: data)
            wrong = nil
            changes += 1
            return true
        } catch {
            wrong = error.localizedDescription
            return false
        }
    }
}

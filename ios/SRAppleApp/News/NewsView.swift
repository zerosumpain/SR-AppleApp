import SwiftUI

/// The news desk, on the app's line (John, 2026-12-28): the summary as the
/// sentence, what to look at first as the first stops, then the headlines, what
/// people are saying, a picture of what is moving, and every story under it.
///
/// What it says is decided in `NewsLine.swift`. A site from before the summary
/// sends none of it, and the page is then a sentence, the end of the line and
/// the stories.
struct NewsScreen: View {
    @StateObject private var store = NewsStore()
    @StateObject private var topics = NewsTopicsStore()
    @ObservedObject private var access = AccessStore.shared
    @State private var choosing = false
    @State private var picked: String?

    var body: some View {
        ScrollView {
            // One line through every section, so each is painted as its own
            // poster in that look; the stories have no marks and end it.
            VStack(alignment: .leading, spacing: 0) {
                top.srPoster(0, foot: 14)
                headlines
                talk
                moving
                stories.srPoster(4, room: 14, foot: 28)
            }
            .srLine([SR.Hue.news.onPage, SR.accent, SR.Hue.trips.onPage])
        }
        .accessibilityIdentifier("news-screen")
        .srGround(.wire, page: .news)
        .navigationTitle("News")
        // Inline, not large. A large title renders BLANK on this OS with this
        // appearance proxy: the bar lays out at full height and paints no text.
        .navigationBarTitleDisplayMode(.inline)
        // Every time it is shown, so a story just read, saved or marked is so
        // here too. What is on screen stays until the answer comes.
        .task { await store.load() }
        .task(id: store.message) {
            // Something done is said and goes; a page with nothing on it keeps its reason.
            guard store.message != nil, store.feed != nil else { return }
            try? await Task.sleep(for: .seconds(4))
            if !Task.isCancelled { withAnimation { store.message = nil } }
        }
        .onChange(of: topics.changes) { _, _ in Task { await store.load() } }
        .srRefreshable { await store.load(force: true) }
        .overlay { if store.loading, store.feed == nil { ProgressView().tint(SR.accent) } }
        .toolbar {
            ToolbarItem(placement: .principal) { SRBarMark() }
            if store.hasTopics {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { choosing = true } label: { Image(systemName: "slider.horizontal.3") }
                        .accessibilityLabel("Your topics")
                        .accessibilityIdentifier("news-topics")
                }
            }
        }
        .sheet(isPresented: $choosing) { NewsTopicsSheet(store: topics) }
        .overlay(alignment: .bottom) {
            if store.feed != nil, let message = store.message ?? topics.wrong { SRBanner(text: message) }
        }
    }

    private var brief: NewsBrief? { store.feed?.brief }

    // MARK: The top

    private var top: some View {
        VStack(alignment: .leading, spacing: 0) {
            if store.feed != nil || store.message != nil {
                SRLead(sentence: NewsLine.sentence(brief, stories: store.feed?.stories.count ?? 0, new: store.feed?.newSinceLast ?? 0,
                                                   trouble: store.feed == nil ? store.message : nil),
                       identifier: "news-sentence")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, SRLine.trailing)
                    .padding(.top, 12)
                if let said = NewsLine.written(brief) {
                    Text(said)
                        .font(SR.Text.label(13))
                        .foregroundStyle(SR.inkMuted)
                        .padding(.horizontal, SRLine.trailing)
                        .padding(.top, 6)
                }
            }
            let firsts = NewsLine.firsts(brief)
            if !firsts.isEmpty {
                SRLineHeading(text: "Look here first")
                ForEach(Array(firsts.enumerated()), id: \.element.id) { index, stop in
                    NavigationLink(value: stop.story) {
                        SRStopRow(stop: SRStop(mark: .number(index + 1, SR.Hue.news), title: stop.title, detail: stop.detail, titleLines: 3, detailLines: 3))
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("news-first-\(stop.id)")
                }
            }
        }
    }

    // MARK: The headlines

    @ViewBuilder
    private var headlines: some View {
        let stops = NewsLine.headlines(brief)
        if !stops.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                SRLineHeading(text: "The headlines")
                ForEach(stops) { stop in
                    NavigationLink(value: stop.story) {
                        SRStopRow(stop: SRStop(mark: stop.story.read ? .ring(SR.Hue.news.onPage) : .dot(SR.Hue.news.onPage),
                                               title: stop.title, detail: stop.story.read ? "\(stop.detail), read" : stop.detail, figure: stop.figure,
                                               trend: stop.line.count > 2 ? .days(stop.line) : nil, trendColour: SR.Hue.news.onPage,
                                               titleLines: 4, detailLines: 2))
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("news-headline-\(stop.id)")
                }
            }
            .srPoster(1, foot: 14)
        }
    }

    // MARK: What people are saying

    @ViewBuilder
    private var talk: some View {
        let threads = NewsLine.talk(brief)
        if !threads.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                SRLineHeading(text: "What people are saying")
                if let overall = brief?.overall, !overall.isEmpty {
                    SRLineRow(mark: nil) {
                        Text(overall.heldTogether)
                            .font(SR.Text.title(17))
                            .foregroundStyle(SR.ink)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .accessibilityLabel(overall)
                    }
                    .accessibilityIdentifier("news-overall")
                }
                ForEach(threads) { thread in
                    Link(destination: NewsLink.url(thread.story.discussionUrl)) { row(thread) }
                        .accessibilityElement(children: .combine)
                        .accessibilityHint("Opens the comments")
                        .accessibilityIdentifier("news-talk-\(thread.id)")
                }
            }
            .srPoster(2, foot: 14)
        }
    }

    private func row(_ thread: NewsLine.Talk) -> some View {
        SRLineRow(mark: .symbol(thread.icon, SR.Hue.messages), alignment: .top) {
            VStack(alignment: .leading, spacing: 3) {
                Text(thread.mood).font(SRType.rounded(17, .bold, .headline)).foregroundStyle(SR.ink)
                Text(thread.says).font(SR.Text.body(16)).foregroundStyle(SR.ink)
                Text("\(thread.story.title). \(thread.read).").font(SR.Text.secondary(14)).foregroundStyle(SR.inkSecondary)
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 4)
            .padding(.bottom, 10)
        }
    }

    // MARK: What is moving

    @ViewBuilder
    private var moving: some View {
        // Two dots are not a picture of anything.
        if store.dots.count > 2 {
            VStack(alignment: .leading, spacing: 0) {
                SRLineHeading(text: "What is moving")
                NewsFieldView(dots: store.dots, picked: $picked)
            }
            .srPoster(3, foot: 18)
        }
    }

    // MARK: Every story

    private var stories: some View {
        VStack(alignment: .leading, spacing: 0) {
            end
            SRChipStrip(chips: NewsView.allCases.map { SRChip(id: $0.rawValue, title: $0.label) }, selected: store.view.rawValue, identifier: "news-view") { chip in
                guard let next = NewsView(rawValue: chip.id) else { return }
                Task { await store.select(next) }
            }
            .padding(.vertical, 6)
            if store.stories.isEmpty, store.feed != nil {
                if store.loading {
                    ProgressView().tint(SR.accent).frame(maxWidth: .infinity, minHeight: 160)
                } else {
                    SREmpty(title: store.view == .favourites ? "Nothing saved yet" : "No stories",
                            icon: store.view == .favourites ? "bookmark" : "newspaper",
                            message: store.view == .favourites
                                ? "Save a story from any view and it is kept here and on the website."
                                : "Pull down to read the wires again.")
                }
            }
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(store.stories) { story in
                    VStack(alignment: .leading, spacing: 0) {
                        NavigationLink(value: story) { storyRow(story) }
                            .buttonStyle(.plain)
                        if let marked = store.marked, marked.key == story.key {
                            NewsOffer(marked: marked, topics: topics) { store.marked = nil }
                        }
                    }
                }
            }
        }
    }

    private func storyRow(_ story: NewsStory) -> some View {
        NewsRow(story: story, saved: store.isSaved(story), kept: store.isKept(story), vote: store.vote(story),
                busy: store.busyKeys.contains(story.key),
                actions: AccessPolicy.newsActions(can: store.feed?.can, access: access.current) + (store.hasTopics ? [.more, .less] : [])) { action in
            Task { await store.act(action, on: story) }
        }
    }

    /// The end of the line, over the stories: what this view is, and the way to
    /// change what is in it.
    @ViewBuilder
    private var end: some View {
        if store.feed != nil {
            let row = SRLineRow(mark: .ring(SR.accent)) {
                SRStopWords(title: "Every story", detail: store.hasTopics ? NewsLine.topicsSaid(store.feed?.leftOut) : strap, detailLines: 3)
            }
            if store.hasTopics {
                Button { choosing = true } label: { row }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .combine)
                    .accessibilityHint("Opens your topics")
            } else {
                row
            }
        }
    }

    private var strap: String {
        switch store.view {
        case .forYou: return "Closest to your notes first"
        case .best: return "The biggest on every wire first"
        case .favourites: return "What you saved, here or on the website"
        case .new: return "Newest first"
        case .top: return "The front pages, each story once"
        }
    }
}

// MARK: - A story

/// A story under the line: its place, what it is, and how popular, how quick
/// and how much about the reader it is.
struct NewsRow: View {
    let story: NewsStory
    let saved: Bool
    let kept: Bool
    let vote: Int
    let busy: Bool
    /// Only the verbs this reader may use: a member without research is never
    /// offered "Commission research", rather than offered it and refused.
    let actions: [NewsAction]
    let onAction: (NewsAction) -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 13) {
            Text("\(story.rank)")
                .font(SRType.rounded(17, .heavy, .headline).monospacedDigit())
                .foregroundStyle(SR.inkMuted)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(width: 30)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(story.title)
                    .font(SRType.rounded(17, .bold, .headline))
                    .foregroundStyle(story.read ? SR.inkMuted : SR.ink)
                Text(NewsLine.provenance(story, ago: shortAgo(story.publishedAt)))
                    .font(SR.Text.secondary(14))
                    .foregroundStyle(SR.inkSecondary)
                if let why = story.correlation?.why, !why.isEmpty {
                    Text(why).font(SR.Text.secondary(14)).foregroundStyle(SR.inkSecondary)
                }
                NewsMeters(meters: NewsLine.meters(story)).padding(.top, 2)
                if !state.isEmpty || busy {
                    HStack(spacing: 8) {
                        if !state.isEmpty { Text(state).font(SR.Text.label(13)).foregroundStyle(SR.inkMuted) }
                        if busy { ProgressView().controlSize(.small).tint(SR.accent) }
                    }
                }
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.leading, SRLine.rail - 15)
        .padding(.trailing, SRLine.trailing)
        .padding(.vertical, 11)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("news-row-\(story.key)")
        // A swipe would be invisible; a context menu is the one iOS affordance
        // that can carry six verbs without spending a column of the row on them.
        .contextMenu {
            ForEach(actions, id: \.rawValue) { action in
                Button { onAction(action) } label: { Label(action.label(saved: saved, vote: vote), systemImage: action.icon) }
            }
        }
    }

    /// "Saved, in your graph, also on Lobsters".
    private var state: String {
        let parts = [
            saved ? "saved" : nil, kept ? "in your graph" : nil, vote == 1 ? "more like this" : vote == -1 ? "less like this" : nil,
            story.alsoOn.isEmpty ? nil : "also on \(story.alsoOn.map(\.sourceLabel).joined(separator: ", "))",
        ].compactMap { $0 }.joined(separator: ", ")
        return parts.prefix(1).uppercased() + parts.dropFirst()
    }

    private var spoken: String {
        [story.title, NewsLine.provenance(story, ago: shortAgo(story.publishedAt)), story.correlation?.why, NewsLine.meters(story).spoken,
         story.read ? "read" : nil, state].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ". ")
    }
}

/// Three short bars, each with its name. A source that counts nothing has only
/// the last, and a story with none has no bars.
struct NewsMeters: View {
    let meters: NewsLine.Meters
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.srPoster) private var poster

    var body: some View {
        if !meters.isEmpty {
            let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 14))
            layout {
                bar("Popular", meters.popular)
                bar("Speed", meters.speed)
                bar("You", meters.you)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(meters.spoken)
        }
    }

    @ViewBuilder
    private func bar(_ name: String, _ share: Double?) -> some View {
        if let share {
            let ink = SR.Hue.news.onPage
            HStack(spacing: 6) {
                Text(name).font(SR.Text.label(12)).foregroundStyle(SR.inkMuted).lineLimit(1).fixedSize()
                Capsule()
                    .fill(SR.inkMuted.opacity(0.25))
                    .frame(width: 34, height: 5)
                    .overlay(alignment: .leading) {
                        Capsule().fill(poster?.drawn(ink) ?? ink).frame(width: max(5, 34 * min(1, max(0, share))))
                    }
            }
        }
    }
}

/// Under a story just marked: the topics in it, to follow or to leave out.
struct NewsOffer: View {
    let marked: NewsMarked
    @ObservedObject var topics: NewsTopicsStore
    let done: () -> Void

    var body: some View {
        if !marked.topics.isEmpty {
            SRChipStrip(chips: marked.topics.map { SRChip(id: $0, title: "\(marked.verb) \($0)", icon: marked.vote == 1 ? "plus" : "minus") },
                        identifier: "news-offer") { chip in
                Task { if await topics.change(marked.vote == 1 ? .follow : .mute, chip.id) { done() } }
            }
            .disabled(topics.busy)
            .padding(.bottom, 8)
        }
    }
}

enum NewsLink {
    /// A story's own address, or the site when it is not one to open.
    static func url(_ raw: String) -> URL {
        guard let url = URL(string: raw), url.scheme == "https" || url.scheme == "http" else { return SiteClient.defaultOrigin }
        return url
    }
}

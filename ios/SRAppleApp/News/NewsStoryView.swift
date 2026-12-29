import SwiftUI
import UIKit

/// One story, read in the app.
///
/// Opening this IS the read event — the server records it on the fetch, the same
/// way the desk records on navigation, so there is no second call for the phone
/// to forget to make.
struct NewsStoryScreen: View {
    let story: NewsStory
    @StateObject private var store = StoryStore()
    @StateObject private var topics = NewsTopicsStore()
    @State private var acting = false
    @ObservedObject private var access = AccessStore.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                head
                doors
                if let marked = store.marked { NewsOffer(marked: marked, topics: topics) { store.marked = nil }.padding(.horizontal, -SRLine.trailing) }
                if let why = story.correlation?.why, !why.isEmpty {
                    part("Why it is here") { Text(why).font(SR.Text.body(16)).foregroundStyle(SR.ink) }
                }
                articleBody(for: store.article)
                if !story.alsoOn.isEmpty { part("Also on") { others } }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, SRLine.trailing)
            .padding(.top, 12)
            .padding(.bottom, 32)
            .srPoster(0)
            .srPosterWall()
        }
        .srGround(.wire, page: .news)
        .navigationTitle(story.sourceLabel)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                ShareLink(item: NewsLink.url(story.url.isEmpty ? story.discussionUrl : story.url)) {
                    Image(systemName: "square.and.arrow.up")
                }
                .accessibilityLabel("Share this story")
            }
        }
        .task { await store.load(source: story.source, id: story.storyId) }
        .task(id: store.said) {
            guard store.said != nil else { return }
            try? await Task.sleep(for: .seconds(4))
            if !Task.isCancelled { withAnimation { store.said = nil } }
        }
        .overlay(alignment: .bottom) { if let said = store.said ?? topics.wrong { SRBanner(text: said) } }
    }

    // MARK: The top

    private var head: some View {
        VStack(alignment: .leading, spacing: 8) {
            SRLead(sentence: LineSentence(runs: [.init(story.title, .strong)]), identifier: "news-story-title")
            Text(footerLines.joined(separator: ", ")).font(SR.Text.secondary(14)).foregroundStyle(SR.inkSecondary)
            if let counted { Text(counted).font(SR.Text.secondary(14)).foregroundStyle(SR.inkSecondary) }
            NewsMeters(meters: NewsLine.meters(story)).padding(.top, 2)
        }
    }

    /// "412 points, 138 comments, +42/h, speeding up".
    private var counted: String? {
        let parts = [
            story.score > 0 ? "\(story.score) \(story.score == 1 ? "point" : "points")" : nil,
            story.commentCount > 0 ? "\(story.commentCount) \(story.commentCount == 1 ? "comment" : "comments")" : nil,
            NewsLine.perHour(story.pulse), NewsLine.trendSaid(story.pulse),
        ].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }

    private var doors: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Side by side, or one under the other at the largest sizes.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) { ways }
                VStack(alignment: .leading, spacing: 10) { ways }
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 48), spacing: 10, alignment: .leading)], alignment: .leading, spacing: 10) {
                ForEach(actions, id: \.rawValue) { action in
                    let on = isOn(action)
                    Button {
                        SRHaptic.tap()
                        Task { await act(action) }
                    } label: {
                        Image(systemName: on ? "\(action.icon).fill" : action.icon)
                            .font(.system(size: 16, weight: .medium))
                            .foregroundStyle(on ? SR.ink : SR.inkSecondary)
                            .frame(width: 48, height: 48)
                            .srGlass(.paper, in: Circle(), interactive: true)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .disabled(acting)
                    .accessibilityLabel(action.label(saved: store.isSaved, vote: vote))
                    .accessibilityAddTraits(on ? .isSelected : [])
                    .accessibilityIdentifier("news-act-\(action.rawValue)")
                }
            }
        }
    }

    @ViewBuilder
    private var ways: some View {
        Button { open(store.article?.finalUrl ?? story.url) } label: { SRAnswer(title: "Open article", ink: SR.paper, fill: SR.ink) }
            .buttonStyle(.plain)
        Button { open(story.discussionUrl) } label: { SRAnswer(title: "Discussion") }
            .buttonStyle(.plain)
    }

    /// A site that marks stories says so on each one.
    private var actions: [NewsAction] {
        AccessPolicy.newsActions(can: store.article?.can, access: access.current) + (story.vote == nil ? [] : [.more, .less])
    }

    private var vote: Int { store.voteOverride ?? story.vote ?? 0 }

    private func isOn(_ action: NewsAction) -> Bool {
        switch action {
        case .favourite: return store.isSaved
        case .more: return vote == 1
        case .less: return vote == -1
        default: return false
        }
    }

    // MARK: The rest

    private func part<Content: View>(_ name: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(name).font(SR.Text.label(13)).foregroundStyle(SR.inkMuted).accessibilityAddTraits(.isHeader)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var others: some View {
        ForEach(story.alsoOn) { also in
            Link(destination: NewsLink.url(also.discussionUrl)) {
                HStack {
                    Text(also.sourceLabel).font(SR.Text.title(17)).foregroundStyle(SR.ink)
                    Spacer(minLength: 13)
                    Text("\(also.score) points, \(also.commentCount) comments").font(SR.Text.secondary(14)).foregroundStyle(SR.inkSecondary)
                }
                .frame(minHeight: SR.tapTarget)
                .contentShape(Rectangle())
            }
        }
    }

    @ViewBuilder
    private func articleBody(for article: NewsArticle?) -> some View {
        if store.loading {
            HStack(spacing: 10) {
                ProgressView().tint(SR.accent)
                Text("Fetching the article\u{2026}").font(SR.Text.secondary(14)).foregroundStyle(SR.inkMuted)
            }
        } else if let article {
            VStack(alignment: .leading, spacing: 16) {
                if !article.summary.isEmpty {
                    Text(article.summary)
                        .font(SR.bodyMedium(16))
                        .lineSpacing(5)
                        .foregroundStyle(SR.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.leading, 12)
                        .overlay(alignment: .leading) {
                            Rectangle().fill(SR.accent).frame(width: 3)
                        }
                }

                if let message = article.message {
                    Text(message)
                        .font(SR.body(14))
                        .foregroundStyle(SR.inkMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if !article.content.isEmpty {
                    Text(article.content)
                        .font(SR.body(16))
                        .lineSpacing(6)
                        .foregroundStyle(SR.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if article.truncated {
                    Text("This is the opening of the article. Open it in full to keep reading.")
                        .font(SR.Text.secondary(14))
                        .foregroundStyle(SR.inkMuted)
                }
            }
        } else if let message = store.message {
            Text(message)
                .font(SR.body(14))
                .foregroundStyle(SR.error)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var footerLines: [String] {
        var lines = [story.sourceLabel]
        if story.domain != story.sourceLabel { lines.append(story.domain) }
        if let author = story.author, !author.isEmpty { lines.append("by \(author)") }
        if let published = isoDate(story.publishedAt) {
            lines.append(published.formatted(date: .abbreviated, time: .shortened))
        }
        return lines
    }

    private func open(_ raw: String) {
        UIApplication.shared.open(NewsLink.url(raw))
    }

    private func act(_ action: NewsAction) async {
        acting = true
        defer { acting = false }
        await store.act(action, on: story)
    }
}

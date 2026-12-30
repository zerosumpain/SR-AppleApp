import SwiftUI

/// One source: what was quoted from it, its kept text, watching and keeping it.
struct ResearchSourceScreen: View {
    @StateObject private var store: ResearchSourceStore

    init(ref: ResearchSourceRef) {
        _store = StateObject(wrappedValue: ResearchSourceStore(ref))
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: SR.cardGap) {
                if let source = store.source {
                    heading(source)
                    quotes(source)
                    actions(source)
                    kept(source)
                } else if let message = store.said {
                    SREmpty(title: "Could not read this source", icon: "exclamationmark.triangle", message: message)
                } else {
                    ProgressView().tint(SR.accent).frame(maxWidth: .infinity, minHeight: 200)
                }
            }
            .padding(SR.gutter)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("research-source")
        .srGround(.quiet)
        .navigationTitle(store.source?.number.map { "Source \($0)" } ?? "Source")
        .navigationBarTitleDisplayMode(.inline)
        .task { await store.load() }
        .overlay(alignment: .bottom) {
            if store.source != nil, let message = store.said {
                SRBanner(text: message)
                    .onTapGesture { store.hush() }
            }
        }
    }

    private func heading(_ source: ResearchSource) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(source.title)
                .font(SR.Text.display())
                .foregroundStyle(SR.ink)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            ResearchNote(text: facts(source))
            if let url = source.url.flatMap(URL.init(string:)), ResearchCitations.mayLeave(url) {
                Link(destination: url) {
                    SRAnswer(title: "Open the page", icon: "safari")
                }
                .accessibilityLabel("Open the page")
            }
        }
    }

    private func facts(_ source: ResearchSource) -> String {
        let published: String? = source.publishedAt.map { "Published \(ResearchWords.day($0))" }
        let read: String? = source.fetchedAt.map { "Read \(ResearchWords.day($0))" }
        let file: String? = source.isFile ? "A file in Drive" : nil
        let all: [String?] = [source.publisher, source.author, published, read, file]
        return all.compactMap { $0 }.joined(separator: " · ")
    }

    @ViewBuilder
    private func quotes(_ source: ResearchSource) -> some View {
        if !source.quotes.isEmpty {
            SRSectionLabel(text: "Quoted").padding(.top, 8)
            ForEach(Array(source.quotes.enumerated()), id: \.offset) { _, quote in
                VStack(alignment: .leading, spacing: 6) {
                    Text(verbatim: "“\(quote.quote)”")
                        .font(SR.Text.body())
                        .foregroundStyle(SR.ink)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                    ResearchNote(text: "\(ResearchWords.stance(quote.stance)): \(quote.finding)")
                }
                .researchCard()
                .accessibilityElement(children: .combine)
            }
        } else if let snippet = source.snippet, !snippet.isEmpty {
            Text(verbatim: snippet)
                .font(SR.Text.body())
                .foregroundStyle(SR.inkSecondary)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .researchCard()
        }
    }

    @ViewBuilder
    private func actions(_ source: ResearchSource) -> some View {
        if let can = source.can, can.watch || can.keep {
            VStack(spacing: 8) {
                if can.watch {
                    if source.watched {
                        SRButton(title: "Stop watching", disabled: store.busy) { Task { await store.unwatch() } }
                    } else {
                        SRButton(title: "Watch, every day", disabled: store.busy) { Task { await store.watch(everyHours: 24) } }
                        SRButton(title: "Watch, every week", disabled: store.busy) { Task { await store.watch(everyHours: 168) } }
                    }
                }
                if can.keep {
                    SRButton(title: "Keep in Drive", disabled: store.busy) { Task { await store.keep() } }
                }
            }
            .padding(.top, 8)
        }
    }

    @ViewBuilder
    private func kept(_ source: ResearchSource) -> some View {
        if source.hasText && store.text.isEmpty {
            SRButton(title: "Read the kept text", disabled: store.busy) { Task { await store.readText() } }
        }
        if !store.text.isEmpty {
            SRSectionLabel(text: "Kept text").padding(.top, 8)
            ForEach(Array(store.text.enumerated()), id: \.offset) { _, paragraph in
                Text(verbatim: paragraph)
                    .font(SR.Text.body())
                    .foregroundStyle(SR.ink)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if store.textCut { ResearchNote(text: "There is more of it on the website.") }
        }
    }
}

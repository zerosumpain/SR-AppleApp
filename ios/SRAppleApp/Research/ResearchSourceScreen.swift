import SwiftUI

/// One source: what it is, the words quoted from it, and then keeping it or
/// watching it for changes.
struct ResearchSourceScreen: View {
    @StateObject private var store: ResearchSourceStore
    @State private var howOften = false

    init(ref: ResearchSourceRef) {
        _store = StateObject(wrappedValue: ResearchSourceStore(ref))
    }

    var body: some View {
        ResearchPageFrame(title: store.source?.number.map { "Source \($0)" } ?? "Source", identifier: "research-source") {
            if let source = store.source {
                top(source).srPoster(0, foot: 14)
                after(source)
            } else {
                ResearchWaiting(trouble: store.said) { Task { await store.load() } }.srPoster(0)
            }
        }
        .task { await store.load() }
        .researchBanner(store.source == nil ? nil : store.said) { store.hush() }
        .confirmationDialog("How often should it look?", isPresented: $howOften, titleVisibility: .visible) {
            Button("Every day") { Task { await store.watch(everyHours: 24) } }
            Button("Every week") { Task { await store.watch(everyHours: 168) } }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func top(_ source: ResearchSource) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ResearchTop(sentence: LineSentence(runs: [.init(source.title, .strong)]), identifier: "research-source-title", under: facts(source))
            if let url = source.url.flatMap(URL.init(string:)), ResearchCitations.mayLeave(url) {
                Link(destination: url) { SRAnswer(title: "Open the page", icon: "safari", ink: SR.paper, fill: SR.accentDeep) }
                    .padding(.horizontal, SRLine.trailing)
                    .padding(.bottom, 6)
            }
            if !source.quotes.isEmpty {
                SRLineHeading(text: "Quoted from it")
                ForEach(Array(source.quotes.enumerated()), id: \.offset) { _, quote in
                    ResearchBeside(mark: quote.stance == "contradicts" ? .dot(SR.warn) : .dot(ResearchInk.hue.onPage)) {
                        ResearchQuote(words: quote.quote, from: "\(ResearchWords.stance(quote.stance)): \(quote.finding)", against: quote.stance == "contradicts")
                            .textSelection(.enabled)
                            .accessibilityElement(children: .combine)
                    }
                }
            } else if let snippet = source.snippet, !snippet.isEmpty {
                ResearchBeside {
                    Text(verbatim: snippet)
                        .font(SR.Text.body())
                        .foregroundStyle(SR.inkSecondary)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func facts(_ source: ResearchSource) -> String {
        let published: String? = source.publishedAt.map { "published \(ResearchWords.day($0))" }
        let read: String? = source.fetchedAt.map { "read \(ResearchWords.day($0))" }
        let file: String? = source.isFile ? "a file in Drive" : nil
        let all: [String?] = [source.publisher, source.author, published, read, file]
        let words = all.compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
        return words.prefix(1).uppercased() + words.dropFirst()
    }

    @ViewBuilder
    private func after(_ source: ResearchSource) -> some View {
        let watch = source.can?.watch == true, keep = source.can?.keep == true
        if watch || keep || source.hasText {
            VStack(alignment: .leading, spacing: 0) {
                if keep {
                    ResearchActStop(title: "Keep in Drive", detail: "A copy, in this research's folder", icon: "folder.fill",
                                    disabled: store.busy, identifier: "research-keep") { Task { await store.keep() } }
                }
                if source.hasText, store.text.isEmpty {
                    ResearchActStop(title: "Read the kept text", detail: "The page's words, as they were when it was read", icon: "text.alignleft",
                                    disabled: store.busy, identifier: "research-read-text") { Task { await store.readText() } }
                }
                if !store.text.isEmpty {
                    SRLineHeading(text: "Kept text")
                    ResearchBeside {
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
                if watch {
                    if source.watched {
                        ResearchActStop(title: "Watching for changes", detail: "Tap to stop", icon: "eye.fill", later: true,
                                        disabled: store.busy, identifier: "research-watch") { Task { await store.unwatch() } }
                    } else {
                        ResearchActStop(title: "Watch for changes", detail: "Be told when the page says something new", icon: "eye.fill", later: true,
                                        disabled: store.busy, identifier: "research-watch") { howOften = true }
                    }
                }
            }
            .padding(.top, 10)
            .srPoster(1, foot: 24)
        }
    }
}

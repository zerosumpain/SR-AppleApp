import SwiftUI

/// What the reader follows and what they leave out, by a word or a name, and
/// the stories they marked. The same lists as the website's.
struct NewsTopicsSheet: View {
    @ObservedObject var store: NewsTopicsStore
    @Environment(\.dismiss) private var dismiss
    @State private var word = ""

    private var typed: String { word.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("A word or a name", text: $word)
                        .autocorrectionDisabled()
                        .submitLabel(.done)
                        .onSubmit { add(.follow) }
                        .accessibilityIdentifier("news-topic-word")
                    Button("Follow", systemImage: "plus") { add(.follow) }
                        .accessibilityIdentifier("news-topic-follow")
                        .disabled(typed.isEmpty || store.busy)
                    Button("Leave out", systemImage: "minus") { add(.mute) }
                        .accessibilityIdentifier("news-topic-mute")
                        .disabled(typed.isEmpty || store.busy)
                } footer: {
                    if let wrong = store.wrong { Text(wrong).foregroundStyle(SR.error) }
                }
                if let topics = store.topics {
                    list("Following", topics.follow, none: "Nothing yet. A story about one of these goes near the top.")
                    list("Leaving out", topics.mute, none: "Nothing yet. A story with one of these in its headline is hidden.")
                    if !topics.suggestions.isEmpty {
                        Section("From stories you wanted more of") {
                            ForEach(topics.suggestions, id: \.self) { suggestion in
                                Button("Follow \(suggestion)", systemImage: "plus") { Task { await store.change(.follow, suggestion) } }
                            }
                        }
                    }
                    if !topics.marks.isEmpty {
                        Section("Stories you marked") {
                            ForEach(topics.marks) { mark in
                                row(mark.title, detail: mark.way == 1 ? "More like this" : "Less like this", remove: "Take the mark off") {
                                    await store.change(.unmark, mark.key)
                                }
                            }
                        }
                    }
                } else if store.wrong == nil {
                    ProgressView().tint(SR.accent)
                }
            }
            .disabled(store.busy)
            .srGround(.quiet)
            .navigationTitle("Your topics")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .task { await store.load() }
        }
        .presentationDetents([.medium, .large])
    }

    private func add(_ change: NewsTopicsStore.Change) {
        let asked = typed
        guard !asked.isEmpty else { return }
        Task { if await store.change(change, asked) { word = "" } }
    }

    private func list(_ name: String, _ topics: [NewsTopics.Topic], none: String) -> some View {
        Section(name) {
            if topics.isEmpty { Text(none).font(SR.Text.secondary(14)).foregroundStyle(SR.inkSecondary) }
            ForEach(topics) { topic in
                row(topic.word, detail: "\(topic.stories) \(topic.stories == 1 ? "story" : "stories") now", remove: "Remove") {
                    await store.change(.remove, topic.word)
                }
            }
        }
    }

    private func row(_ title: String, detail: String, remove: String, _ run: @escaping () async -> Bool) -> some View {
        HStack(spacing: 13) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(SR.Text.title(17)).foregroundStyle(SR.ink)
                Text(detail).font(SR.Text.secondary(14)).foregroundStyle(SR.inkSecondary)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
            Button { Task { _ = await run() } } label: {
                Image(systemName: "xmark").font(.system(size: 14, weight: .bold)).foregroundStyle(SR.inkMuted)
                    .frame(width: SR.tapTarget, height: SR.tapTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("\(remove): \(title)")
        }
    }
}

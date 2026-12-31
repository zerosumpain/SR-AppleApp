import SwiftUI

/// What a run is tied to: Drive's graph, and a list with the reason for each.
struct ResearchConnectionsScreen: View {
    @StateObject private var store: ResearchConnectionsStore
    @EnvironmentObject private var router: Router
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var drawn = true

    init(ref: ResearchConnectionsRef) {
        _store = StateObject(wrappedValue: ResearchConnectionsStore(id: ref.runId))
    }

    var body: some View {
        VStack(spacing: 0) {
            // The graph's names are a fixed size, so large text starts on the list.
            if store.graph != nil {
                Picker("Show", selection: $drawn) {
                    Text("Graph").tag(true)
                    Text("List").tag(false)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, SR.gutter)
                .padding(.vertical, 8)
            }
            if drawn, let graph = store.graph {
                ThingGraphView(graph: graph, picked: [], opening: store.opening, added: store.added, top: 0, bottom: 0,
                               frameToken: 0, covered: false, away: false) { node in
                    Task { await store.press(node.id) }
                }
                about
            } else {
                list
            }
        }
        .srGround(.quiet, page: .research)
        .navigationTitle("What it is tied to")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if typeSize.isAccessibilitySize { drawn = false } }
        .task { await store.load() }
        .researchBanner(store.said) { store.hush() }
    }

    /// The one pressed, under the graph.
    @ViewBuilder
    private var about: some View {
        if let about = store.current, about.thing?.ref != "research:\(store.id)" {
            VStack(alignment: .leading, spacing: 8) {
                Text(about.label).font(SR.Text.title()).foregroundStyle(SR.ink).lineLimit(3)
                if let thing = about.thing {
                    Button { SRHaptic.tap(); open(thing) } label: { SRAnswer(title: "Open it") }.buttonStyle(.plain)
                } else if let summary = about.name?.summary, !summary.isEmpty {
                    Text(summary).font(SR.Text.secondary()).foregroundStyle(SR.inkSecondary).lineLimit(4)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, SRLine.trailing)
            .padding(.vertical, 14)
        }
    }

    private var list: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if let list = store.list {
                    rows(list)
                } else if store.said == nil {
                    ProgressView().tint(SR.accent).frame(maxWidth: .infinity, minHeight: 160)
                }
                goesWith
            }
            .padding(.bottom, 32)
            .frame(maxWidth: .infinity, alignment: .leading)
            .srPoster(0)
            .srLine(ResearchInk.ramp)
            .srPosterWall()
        }
        .accessibilityIdentifier("research-connections-list")
    }

    @ViewBuilder
    private func rows(_ list: ResearchConnections) -> some View {
        if list.runs.isEmpty && list.things.isEmpty && list.dismissed.isEmpty && (store.current?.with.isEmpty ?? true) {
            ResearchTop(sentence: LineSentence(runs: [.init("Nothing is tied to this yet.", .strong)]), identifier: "research-connections-none")
        }
        if !list.runs.isEmpty {
            SRLineHeading(text: "Other research")
            ForEach(Array(list.runs.enumerated()), id: \.offset) { _, run in
                ResearchBeside(mark: .symbol("doc.text.magnifyingglass", ResearchInk.hue)) {
                    NavigationLink(value: ResearchRunRef(id: run.runId)) { words(run.title, run.reason) }
                        .buttonStyle(.plain)
                    aside(run.linkId, run.title)
                }
            }
        }
        if !list.things.isEmpty {
            SRLineHeading(text: "Elsewhere on the site")
            ForEach(Array(list.things.enumerated()), id: \.offset) { _, thing in
                ResearchBeside(mark: .symbol("arrow.up.right", ResearchInk.hue)) {
                    Link(destination: SiteClient.shared.webURL(thing.path)) { words(thing.title, thing.reason) }
                    aside(thing.linkId, thing.title)
                }
            }
        }
        if !list.dismissed.isEmpty {
            SRLineHeading(text: "Put aside")
            ForEach(Array(list.dismissed.enumerated()), id: \.offset) { _, one in
                ResearchBeside(mark: .ring(SR.inkMuted)) {
                    words(one.title, one.reason)
                    if let link = one.linkId {
                        ResearchAside(title: "Restore", about: one.title) { Task { await store.setDismissed(link, false) } }
                    }
                }
            }
        }
    }

    private func words(_ title: String, _ reason: String) -> some View {
        SRStopWords(title: title, detail: reason, titleLines: 3, detailLines: 4)
            .frame(maxWidth: .infinity, minHeight: SR.tapTarget, alignment: .leading)
            .multilineTextAlignment(.leading)
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func aside(_ link: String?, _ title: String) -> some View {
        if let link {
            ResearchAside(title: "Put aside", about: title) { Task { await store.setDismissed(link, true) } }
        }
    }

    /// What Drive's search says goes with it.
    @ViewBuilder
    private var goesWith: some View {
        if let with = store.current?.with, !with.isEmpty {
            SRLineHeading(text: "Goes with")
            ForEach(with) { thing in
                Button {
                    SRHaptic.tap()
                    open(thing)
                } label: {
                    SRLineRow(mark: .ring(ResearchInk.hue.onPage)) {
                        ThingWords(thing: thing)
                            .frame(maxWidth: .infinity, minHeight: SR.tapTarget, alignment: .leading)
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func open(_ thing: Thing) {
        if thing.kind == "research", let link = ResearchLink.from(path: "/research/" + thing.ref.dropFirst("research:".count)),
           let id = link.runId {
            router.pushFromHere(ResearchRunRef(id: id))
        } else {
            router.openThing(thing)
        }
    }
}

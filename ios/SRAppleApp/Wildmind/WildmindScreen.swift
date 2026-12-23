import SwiftUI

/// Wildmind, the owner's alone: JKai and Wren in their valley, on the app's one
/// line.
///
/// It opens on how the two of them are, in a sentence, with both their readings
/// drawn side by side under it. The line leaves JKai's and runs down through
/// what each is after, what they have left, how long this life has run and the
/// newest thing they made; then the ways on: Stats, Inventions, Talk,
/// Chronicle, the map and the valley in 3D.
///
/// `GET api/native/wildmind/stats` (`WildmindFeeds.stats`), every half minute
/// while the page is up. A valley or a site from before that route still has the
/// page: the sentence and the ways on come from the public snapshot
/// (`WildmindStore`), with a line to say why it is short. The words are
/// `WildmindLine`'s.
struct WildmindScreen: View {
    @ObservedObject private var feed = WildmindFeeds.stats
    @ObservedObject private var store = WildmindStore.shared
    /// "View as" hides whispering and the 3D valley: the site refuses writes
    /// then.
    @ObservedObject private var access = AccessStore.shared
    @Environment(\.scenePhase) private var scenePhase
    @ScaledMetric(relativeTo: .title2) private var leadHeight: CGFloat = 104

    private var digest: WildmindDigest? { feed.value }
    private var snapshot: WildmindSnapshot? { store.answer?.snapshot }
    private var names: (main: String, companion: String) {
        (digest?.person(WildmindWho.main)?.name ?? snapshot?.main?.name ?? "JKai",
         digest?.person(WildmindWho.companion)?.name ?? snapshot?.companion?.name ?? "Wren")
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if refused {
                    SREmpty(title: "Not on this phone", icon: "lock", message: "The valley is watched from the owner\u{2019}s phone.")
                } else {
                    page
                }
            }
            .padding(.bottom, 24)
            .frame(maxWidth: .infinity, alignment: .leading)
            .srLine([SR.accent])
        }
        .accessibilityIdentifier("wildmind-screen")
        .srRefreshable {
            WildmindStills.shared.again()
            await ask()
        }
        .srGround(.wire)
        .navigationTitle("Wildmind")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .principal) { SRBarMark() } }
        // While the page is up and the app is in front, and not otherwise:
        // SwiftUI cancels the task when either stops being true.
        .task(id: scenePhase == .active) {
            guard scenePhase == .active else { return }
            // Talk's composer knows from the snapshot whether a whisper can be
            // heard at all.
            Task { await store.load() }
            while !Task.isCancelled {
                await ask()
                try? await Task.sleep(for: .seconds(30))
            }
        }
    }

    /// The stats; and where there are none, what everybody can see.
    private func ask() async {
        await feed.load()
        if feed.value == nil { await store.load() }
    }

    private var refused: Bool {
        if case .refused = feed.phase { return true }
        if digest == nil, case .refused = store.phase { return true }
        return false
    }

    /// Nothing has been answered yet.
    private var waiting: Bool {
        digest == nil && (feed.phase == .loading || (snapshot == nil && store.phase == .loading))
    }

    // MARK: - The page

    @ViewBuilder
    private var page: some View {
        lead
        NavigationLink(value: WildmindPage.stats) {
            WildmindRings(main: digest?.person(WildmindWho.main), companion: digest?.person(WildmindWho.companion), names: names)
        }
        .buttonStyle(.plain)
        .padding(.bottom, 34)
        if let digest {
            ForEach(WildmindLine.stops(digest)) { stop in
                row(stop)
                if stop.kind == .person(WildmindWho.main), canWhisper { whisper }
            }
            // Without the stops there is nothing for the doors to be further
            // than, and the line from the rings would run through these words.
            SRLineHeading(text: "Further in")
        }
        ForEach(doors) { door in
            NavigationLink(value: Self.page(door.kind)) {
                SRStopRow(stop: Self.drawn(door))
            }
            .buttonStyle(.plain)
            .accessibilityLabel([door.title, door.figure, door.detail].compactMap { $0 }.joined(separator: ". "))
            .accessibilityIdentifier(door.kind == .world ? "wildmind-enter-valley" : "wildmind-open-\(door.id)")
        }
    }

    private var lead: some View {
        VStack(alignment: .leading, spacing: 12) {
            SRLead(sentence: sentence, identifier: "wildmind-sentence")
                .redacted(reason: waiting ? .placeholder : [])
            if let note { WildmindStaleNote(text: note) }
            if case .failed = feed.phase, digest == nil, snapshot == nil {
                Button(action: retry) { SRAnswer(title: "Try again") }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("wildmind-retry")
            }
        }
        // Three lines, however today reads: the rings do not move when the
        // valley answers.
        .frame(maxWidth: .infinity, minHeight: leadHeight, alignment: .topLeading)
        .padding(.horizontal, SRLine.trailing)
        .padding(.top, 10)
        .padding(.bottom, 14)
    }

    private var sentence: LineSentence {
        if let digest { return WildmindLine.sentence(digest) }
        if let snapshot, !waiting { return WildmindLine.sentence(snapshot, state: store.state) }
        return LineSentence(runs: [.init(waiting ? "JKai and Wren are somewhere in the valley, getting on with the day." : "The valley is quiet.")])
    }

    /// Why the page is older or shorter than it might be.
    private var note: String? {
        if digest != nil { return feed.stale ? WildmindStaleNote().text : nil }
        guard !waiting else { return nil }
        if snapshot != nil { return "The valley\u{2019}s stats didn\u{2019}t come just now, so this is the short version." }
        if case .failed(let message) = feed.phase { return message }
        return "Wildmind isn\u{2019}t answering just now. It\u{2019}ll be here when it does."
    }

    private func retry() {
        Task { await ask() }
    }

    // MARK: - The stops

    private func row(_ stop: WildmindLine.Stop) -> some View {
        NavigationLink(value: Self.page(stop.kind)) {
            if case .newest(let id) = stop.kind {
                WildmindThingRow(id: id, need: WildmindFeeds.entry(id)?.solves, tint: WildmindTone.drawn(.wildmind)) {
                    SRStopWords(title: stop.title, detail: stop.detail, titleLines: 2, detailLines: 2)
                    Spacer(minLength: 0)
                }
            } else {
                SRStopRow(stop: Self.drawn(stop))
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(stop.spoken)
        .accessibilityIdentifier("wildmind-stop-\(stop.id)")
    }

    /// Not to the dead, and not while looking through somebody else's eyes.
    private var canWhisper: Bool {
        access.viewingAs == nil && digest?.person(WildmindWho.main)?.alive == true
    }

    private var whisper: some View {
        SRLineRow(mark: nil) {
            NavigationLink(value: WildmindPage.talk(compose: true)) {
                SRAnswer(title: "Whisper to \(names.main)")
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("wildmind-whisper")
            Spacer(minLength: 0)
        }
        .padding(.bottom, 6)
    }

    private var doors: [WildmindLine.Door] {
        WildmindLine.doors(main: names.main, companion: names.companion, invented: digest?.made?.count ?? snapshot?.stats.invented)
            .filter { access.viewingAs == nil || $0.kind != .world }
    }

    // MARK: - How each is drawn, and where it goes

    private static func drawn(_ stop: WildmindLine.Stop) -> SRStop {
        let mark: SRStopMark
        let tint: Color
        switch stop.kind {
        case .person(let who):
            tint = WildmindTone.of(who: who)
            mark = .dot(tint)
        case .store(let key):
            let hue: SR.Hue = key == "food" ? .health : key == "water" ? .trips : .steps
            tint = WildmindTone.drawn(hue)
            mark = .symbol(key == "food" ? "fork.knife" : key == "water" ? "drop.fill" : "flame.fill", hue)
        case .record, .newest:
            tint = WildmindTone.drawn(.tasks)
            mark = .symbol("trophy.fill", .tasks)
        }
        return SRStop(mark: mark, title: stop.title, detail: stop.detail, figure: stop.figure, figureColour: WildmindTone.ink(stop.tone),
                      trend: stop.trend, trendColour: tint, titleLines: 2, detailLines: 3, tint: tint)
    }

    private static func drawn(_ door: WildmindLine.Door) -> SRStop {
        let symbol: String
        let hue: SR.Hue
        switch door.kind {
        case .stats: (symbol, hue) = ("chart.xyaxis.line", .flows)
        case .inventions: (symbol, hue) = ("lightbulb.fill", .tasks)
        case .talk: (symbol, hue) = ("text.bubble.fill", .chat)
        case .chronicle: (symbol, hue) = ("book.fill", .daydream)
        case .map: (symbol, hue) = ("map.fill", .trips)
        case .world: (symbol, hue) = ("mountain.2.fill", .wildmind)
        }
        return SRStop(mark: .symbol(symbol, hue), title: door.title, detail: door.detail, figure: door.figure, detailLines: 2, tint: WildmindTone.drawn(hue))
    }

    private static func page(_ kind: WildmindLine.Stop.Kind) -> WildmindPage {
        switch kind {
        case .person(let who): return .chronicle(who)
        case .store, .record: return .stats
        case .newest(let id): return .invention(id)
        }
    }

    private static func page(_ kind: WildmindLine.Door.Kind) -> WildmindPage {
        switch kind {
        case .stats: return .stats
        case .inventions: return .inventions
        case .talk: return .talk(compose: false)
        case .chronicle: return .chronicle(WildmindWho.main)
        case .map: return .map
        case .world: return .world
        }
    }
}

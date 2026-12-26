import SwiftUI

// Drive's first tab for the owner: one search over everything he has, and the
// graph that is the way through it. The graph is the page; the search and what
// it finds are in a drawer over its foot, as a trip's day is over its map.
// Type, and what answers is drawn and listed; press a name and it is picked, the graph grows from there and the list keeps
// to what has it in it. The same search as Drive's Connections and the `/` menu
// on the site (`DriveThingsLogic`). The owner's alone, as himself: the site
// answers nobody else. Home's Search button opens the same screen as the search
// of the whole app (`SiteSearchRef`): its drawer up, the keyboard out, and only
// a box until something is typed. What narrows it is behind one icon.

// MARK: - The top of Drive

enum DriveTab: String, CaseIterable, Identifiable {
    case connections, mine, shared

    init(_ space: DriveSpace) { self = space == .mine ? .mine : .shared }

    var id: String { rawValue }
    var space: DriveSpace? {
        switch self {
        case .connections: return nil
        case .mine: return .mine
        case .shared: return .shared
        }
    }
    var title: String { space?.title ?? "Connections" }
}

struct DriveTabs: View {
    let connections: Bool
    @Binding var tab: DriveTab

    var body: some View {
        Picker("Show", selection: $tab) {
            ForEach(DriveTab.allCases.filter { connections || $0 != .connections }) { Text($0.title).tag($0) }
        }
        .pickerStyle(.segmented)
        .accessibilityIdentifier("drive-space")
    }
}

/// What a `DriveRef` opens: Connections or a folder. The tabs swap the one for
/// the other in place, so Back still leaves Drive in one tap.
struct DriveTop: View {
    let ref: DriveRef
    @ObservedObject private var access = AccessStore.shared
    @State private var tab: DriveTab

    init(ref: DriveRef) {
        self.ref = ref
        _tab = State(initialValue: ref.connections ? .connections : DriveTab(ref.space))
    }

    private var has: Bool { access.current.owner && access.viewingAs == nil && ref.folder.isEmpty }

    var body: some View {
        if has && tab == .connections {
            DriveConnectionsScreen(tab: $tab)
        } else {
            let space = tab.space ?? ref.space
            DriveScreen(ref: DriveRef(space: space, folder: ref.folder), toConnections: has ? { tab = .connections } : nil)
                .id(space)
        }
    }
}

// MARK: - The search from anywhere

/// The search of everything, from Home.
struct SiteSearchRef: Hashable {}

extension Router {
    /// Onto the place that is open, so Back is where he was.
    func openSearch() {
        guard SRSearchButton.has else { return }
        pushFromHere(SiteSearchRef())
    }
}

/// Home's Search button (John, 2026-12-26: not in the bar, "a search button on
/// the main page, really simply"). The owner's, as himself: the site answers
/// this to nobody else.
struct SRSearchButton: View {
    @EnvironmentObject private var router: Router
    @ObservedObject private var access = AccessStore.shared

    @MainActor static var has: Bool {
        AccessStore.shared.viewingAs == nil && (SRDemo.isOn ? SRDemo.isDriveShot : AccessStore.ownerSite)
    }

    var body: some View {
        if Self.has {
            Button {
                SRHaptic.tap()
                router.openSearch()
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass").font(.system(size: 16, weight: .semibold)).foregroundStyle(SR.accentInk)
                    Text("Search").font(SR.Text.bodyMedium()).foregroundStyle(SR.ink)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 16)
                .frame(maxWidth: .infinity, minHeight: 46)
                .srGlass(.paper, in: Capsule(), interactive: true)
                .contentShape(Capsule())
            }
            .buttonStyle(SRPressStyle())
            .accessibilityLabel("Search everything")
            .accessibilityIdentifier("open-search")
        }
    }
}

// MARK: - The model

@MainActor
final class DriveThingsModel: ObservableObject {
    struct Question: Equatable {
        var q = ""
        var names: [String] = []
        var any = false
        var kind: String?
        var since: String?
        var until: String?
        var isEmpty: Bool { q.isEmpty && names.isEmpty }
    }

    @Published var query = ""
    @Published var any = false
    @Published var kind: String?
    @Published var since: Date?
    @Published var until: Date?
    @Published private(set) var graph: ThingGraph?
    @Published private(set) var picked: [ThingName] = []
    /// The one the screen tells of: pressed last, or where it started.
    @Published private(set) var current: ThingAbout?
    @Published private(set) var found: ThingsFound?
    @Published private(set) var things: [Thing] = []
    /// What says it only in its own text, or is about it without saying it.
    @Published private(set) var near: [Thing] = []
    @Published private(set) var opening: String?
    @Published private(set) var searching = false
    @Published private(set) var added: [String] = []
    @Published var message: String?
    /// The site has no such search yet: this build can reach a phone before the
    /// site's half of it is released.
    @Published private(set) var notYet = false

    private var known: [String: ThingAbout] = [:]
    private var start: String?
    private var wordTies: [ThingGraph.Tie] = []
    private var drawn = ""
    /// The question the list answers. Coming back to the page does not ask it
    /// again, so the list is as it was left.
    private var answered: Question?
    private var deepened: Question?
    /// Bumped when the graph starts again, so a late answer is dropped.
    private var turn = 0

    /// The search from Home, where a filter draws the graph again as well.
    private let redraws: Bool

    init(search: Bool = false) { redraws = search }

    private static let away = "The search over everything is not answering just now. Your files are not affected."

    var words: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    var pickedIds: Set<String> { Set(picked.map(\.id)) }

    var question: Question {
        let q = ThingsLogic.wordsLeft(words, picked: picked.map(\.name))
        var names = picked.map(\.id)
        if names.isEmpty && words.isEmpty, let one = current?.name { names = [one.id] }
        // Set the wrong way round, they still mean the days between.
        let ends = [since, until].compactMap { $0 }.sorted()
        return Question(q: q, names: names, any: any, kind: kind, since: since.map { _ in ThingsLogic.day(ends[0]) },
                        until: until.map { _ in ThingsLogic.day(ends[ends.count - 1]) })
    }

    var filtering: Bool { kind != nil || since != nil || until != nil }

    func unfilter() {
        kind = nil
        since = nil
        until = nil
    }

    private func ask(_ id: String) async -> ThingAbout? {
        if let had = known[id] { return had }
        let mine = turn
        opening = id
        defer { if mine == turn { opening = nil } }
        do {
            let got: ThingAbout = try await SiteClient.shared.send(ThingsLogic.about(id), timeout: 30)
            guard mine == turn else { return nil }
            notYet = false
            known[id] = got
            known[got.id] = got
            return got
        } catch {
            guard mine == turn, !Self.cancelled(error) else { return nil }
            // A path the site does not know is refused before anybody is asked for,
            // so here a 401 is not this phone's sign-in being gone.
            if case SiteError.expired = error { notYet = true; return nil }
            if case SiteError.status(404, _) = error { message = "That is no longer in the graph." } else { message = Self.away }
            return nil
        }
    }

    private static func cancelled(_ error: Error) -> Bool { error is CancellationError || (error as? URLError)?.code == .cancelled }

    private func grow(_ id: String, _ ties: [ThingGraph.Tie]) {
        guard var g = graph else { return }
        added = [id] + g.grow(id, ties)
        graph = g
    }

    private func ties(_ a: ThingAbout) -> [ThingGraph.Tie] { a.ties.map { ThingGraph.Tie(id: $0.id, label: $0.drawn, group: $0.group) } }

    /// One thing in the middle; `me` for the owner.
    func begin(at id: String = "me") async {
        turn += 1
        opening = nil
        message = nil
        drawn = ""
        picked = []
        guard let got = await ask(id) else { return }
        start = got.id
        current = got
        graph = ThingGraph(id: got.id, label: got.label, group: got.group)
        grow(got.id, ties(got))
    }

    /// Some words in the middle, and what answers them around it.
    private func draw(_ f: ThingsFound) {
        let now = question
        let key = ([f.q] + (redraws ? [now.kind, now.since, now.until].map { $0 ?? "" } : [])).joined(separator: "|")
        guard !f.q.isEmpty, f.q == words, picked.isEmpty, drawn != key else { return }
        let ties = f.names.prefix(8).map { ThingGraph.Tie(id: $0.id, label: $0.name, group: $0.group) }
            + f.things.prefix(6).map { ThingGraph.Tie(id: $0.ref, label: "\(ThingsLogic.word($0.kind)): \($0.title)", group: "thing") }
        guard !ties.isEmpty else { return }
        turn += 1
        opening = nil
        drawn = key
        wordTies = ties
        start = ThingGraph.words
        current = nil
        graph = ThingGraph(id: ThingGraph.words, label: "“\(f.q)”", group: "words")
        grow(ThingGraph.words, ties)
    }

    /// A name is picked, or let go; a thing is told of. One not drawn yet, from
    /// a list, is drawn first.
    func press(_ tie: ThingGraph.Tie) async {
        guard graph != nil, opening == nil else { return }
        message = nil
        if tie.id == ThingGraph.words { return grow(tie.id, wordTies) }
        if picked.contains(where: { $0.id == tie.id }) { return letGo(tie.id) }
        if tie.group != "thing" && picked.count >= ThingsLogic.picksMax {
            message = "\(ThingsLogic.picksMax) names is the most at once. Take one off first."
            return
        }
        if graph?.node(tie.id) == nil, let from = picked.last?.id ?? start { graph?.add(tie, to: from) }
        guard let got = await ask(tie.id) else { return }
        SRHaptic.select()
        grow(tie.id, ties(got))
        current = got
        if let name = got.name { picked.append(name) }
    }

    func more() {
        guard let one = current else { return }
        grow(one.id, ties(one))
    }

    func letGo(_ id: String) {
        picked.removeAll { $0.id == id }
        current = known[picked.last?.id ?? start ?? ""]
    }

    func search(_ now: Question) async {
        if words.isEmpty && !drawn.isEmpty { return await begin() }
        guard !now.isEmpty else {
            found = nil
            things = []
            near = []
            searching = false
            answered = nil
            return
        }
        guard now != answered else { return await deeper(now) }
        if !now.q.isEmpty {
            try? await Task.sleep(nanoseconds: 250_000_000)
            guard !Task.isCancelled else { return }
        }
        searching = true
        defer { if now == question { searching = false } }
        do {
            let f: ThingsFound = try await SiteClient.shared.send(ThingsLogic.search(now.q, names: now.names, any: now.any, kind: now.kind, since: now.since, until: now.until), timeout: 30)
            guard !Task.isCancelled, now == question else { return }
            notYet = false
            found = f
            things = f.things
            near = []
            answered = now
            message = nil
            draw(f)
            searching = false
            await deeper(now)
        } catch {
            guard now == question, !Task.isCancelled, !Self.cancelled(error) else { return }
            if case SiteError.expired = error { notYet = true; return }
            message = Self.away
        }
    }

    /// The mailbox and the search by meaning, once he has stopped typing. The
    /// rest is on screen by then, so it is no matter if this does not answer.
    private func deeper(_ now: Question) async {
        guard now.q.count > 3, now.names.isEmpty, redraws || now.kind == nil, now != deepened else { return }
        try? await Task.sleep(nanoseconds: 700_000_000)
        guard !Task.isCancelled else { return }
        let path = ThingsLogic.search(now.q, kind: now.kind, since: now.since, until: now.until, deeper: true)
        guard let more: ThingsFound = try? await SiteClient.shared.send(path, timeout: 30), now == question else { return }
        near = (more.near ?? []).filter { ThingsLogic.fits($0, kind: now.kind, since: now.since, until: now.until) }
        deepened = now
    }

    func next() async {
        let now = question
        guard !searching, let f = found, things.count < f.total else { return }
        searching = true
        defer { searching = false }
        let path = ThingsLogic.search(now.q, names: now.names, any: now.any, kind: now.kind, since: now.since, until: now.until, from: things.count)
        guard let more: ThingsFound = try? await SiteClient.shared.send(path, timeout: 30), now == question else { return }
        let had = Set(things.map(\.ref))
        things += more.things.filter { !had.contains($0.ref) }
    }
}

// MARK: - The screen

struct DriveConnectionsScreen: View {
    @Binding var tab: DriveTab
    /// Opened to search from anywhere: the drawer up and the keyboard out.
    var search = false
    @StateObject private var model: DriveThingsModel
    @EnvironmentObject private var router: Router
    @State private var searchingPhotos = false
    /// The filters are out, in the search from Home.
    @State private var advanced = false
    @State private var photo: PhotoHit?
    @State private var detent: TripDrawerDetent
    @State private var covered: CGFloat = Self.peek
    @State private var frameToken = 0
    @FocusState private var typing: Bool

    /// The search box and a line under it: all else of the page is the graph.
    private static let peek: CGFloat = 132
    /// The tabs, over the top of the graph.
    private static let top: CGFloat = 56

    init(tab: Binding<DriveTab>, search: Bool = false) {
        _tab = tab
        self.search = search
        _model = StateObject(wrappedValue: DriveThingsModel(search: search))
        _detent = State(initialValue: search ? .full : .peek)
    }

    /// Nothing typed yet, in the search: not a page about the owner.
    private var unasked: Bool { search && model.words.isEmpty && model.picked.isEmpty && model.current?.thing == nil }
    /// Nor filtered: then there is only the box.
    private var blank: Bool { unasked && !model.filtering }
    /// The one the list opens with. Words are answered by what they find, not by
    /// where the graph began.
    private var told: ThingAbout? {
        guard let one = model.current, !unasked else { return nil }
        return !model.words.isEmpty && model.picked.isEmpty && one.name != nil ? nil : one
    }

    var body: some View {
        GeometryReader { page in ZStack(alignment: .top) {
            if let graph = model.graph {
                ThingGraphView(graph: graph, picked: model.pickedIds, opening: model.opening, added: model.added,
                               top: search ? 0 : Self.top, bottom: covered + min(40, page.safeAreaInsets.bottom), frameToken: frameToken, covered: detent == .full, away: search && detent == .full) { node in
                    typing = false
                    Task { await model.press(ThingGraph.Tie(id: node.id, label: node.label, group: node.group)) }
                }
                // The keyboard comes up over the graph and does not squeeze it.
                .ignoresSafeArea(.all, edges: .bottom)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("drive-graph")
                .accessibilityHidden(detent == .full)
                wholeButton
            }
            if !search {
                DriveTabs(connections: true, tab: $tab)
                    .padding(4)
                    .srGlass(.paper, in: Capsule())
                    .padding(.horizontal, 12)
                    .padding(.top, 6)
            }
            TripDrawer(detent: $detent, covered: $covered, peek: Self.peek,
                       lower: "Show the graph", raise: "Show more of the list", name: "drive-drawer") {
                HStack(spacing: 8) {
                    searchBox
                    if search { filterButton }
                }
                if model.picked.isEmpty { standing } else { picks }
            } content: {
                list
            }
            if let message = model.message {
                SRBanner(text: message, tone: SR.error).onTapGesture { model.message = nil }
                    .padding(.top, Self.top + 6)
            }
        } }
        .srPaper()
        // A container, or its name would replace that of everything in it.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("drive-connections")
        .navigationTitle(search ? "Search" : "Drive")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) { SRBarMark() }
            ToolbarItemGroup(placement: .topBarTrailing) {
                if !search {
                    Button { searchingPhotos = true } label: { Image(systemName: "sparkle.magnifyingglass") }
                        .accessibilityLabel("Search photos")
                    Button { restart() } label: { Image(systemName: "arrow.counterclockwise") }
                        .accessibilityLabel("Start again from me")
                }
            }
        }
        .task {
            guard model.graph == nil && model.words.isEmpty else { return }
            if search {
                // Once the page has slid in: asked for sooner, the keyboard may not come.
                Task {
                    try? await Task.sleep(nanoseconds: 450_000_000)
                    typing = true
                }
            }
            await model.begin()
        }
        .task(id: model.question) { await model.search(model.question) }
        .onChange(of: model.words) { _, _ in if !search { model.kind = nil } }
        .navigationDestination(isPresented: $searchingPhotos) { DrivePhotoSearchScreen() }
        .fullScreenCover(item: $photo) { DrivePhotoPreview(hit: $0) }
        .onChange(of: typing) { _, now in if now { slide(.full) } }
    }

    private func slide(_ to: TripDrawerDetent) {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.86)) { detent = to }
    }

    /// Puts all of the graph back in sight, after looking about.
    private var wholeButton: some View {
        VStack {
            Spacer()
            HStack {
                Spacer()
                SRGlassIconButton(icon: "arrow.up.left.and.arrow.down.right", label: "Show all of the graph") { frameToken += 1 }
            }
        }
        .padding(.trailing, 12)
        .padding(.bottom, covered + 12)
        .opacity(detent == .full ? 0 : 1)
        .accessibilityHidden(detent == .full)
    }

    private var searchBox: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(SR.inkMuted).accessibilityHidden(true)
            TextField("Search everything", text: $model.query)
                .font(SR.Text.body())
                .foregroundStyle(SR.ink)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .focused($typing)
                .accessibilityIdentifier("drive-search")
            if model.searching { ProgressView().controlSize(.small) }
            if !model.query.isEmpty {
                Button { model.query = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(SR.inkMuted)
                        .frame(width: 32, height: SR.tapTarget).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear the search")
            }
        }
        .padding(.horizontal, 12)
        .frame(minHeight: SR.tapTarget)
        .background(SR.ink.opacity(0.07), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    /// What is in the drawer, in a line, before it is pulled up.
    private var standing: some View {
        let what = unasked ? "Everything" : model.words.isEmpty ? model.current?.label : "“\(model.words)”"
        return Text(blank ? "Files, emails, trips, chats, notes and more" : [what, tally].compactMap { $0 }.joined(separator: ", "))
            .font(SR.Text.bodyMedium(15)).foregroundStyle(SR.inkSecondary).lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier("drive-standing")
    }

    /// "3 things", and in the search what they are kept to.
    private var tally: String? {
        guard let found = model.found else { return nil }
        let count = "\(found.total) \(found.total == 1 ? "thing" : "things")"
        guard search else { return count }
        let now = model.question
        let kind = now.kind.map { k in found.kinds.first { $0.kind == k }?.label ?? ThingsLogic.word(k) }
        return [count, kind, ThingsLogic.stretch(now.since, now.until)].compactMap { $0 }.joined(separator: ", ")
    }

    private var filterButton: some View {
        let lit = advanced || model.filtering
        return Button {
            SRHaptic.tap()
            typing = false
            slide(.full)
            withAnimation(.snappy) { advanced.toggle() }
        } label: {
            Image(systemName: "slider.horizontal.3")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(lit ? SR.paper : SR.ink)
                .frame(width: SR.tapTarget, height: SR.tapTarget)
                .background(lit ? SR.ink : SR.ink.opacity(0.07), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Filters")
        .accessibilityValue([advanced ? "Showing" : "Hidden", model.filtering ? "on" : nil].compactMap { $0 }.joined(separator: ", "))
        .accessibilityIdentifier("search-filters")
    }

    /// Names to keep to: those that answer the words, else those tied to him.
    private var offered: [ThingGraph.Tie] {
        let all = model.words.isEmpty
            ? (model.current?.ties ?? []).filter { $0.group != "thing" }.map { ThingGraph.Tie(id: $0.id, label: $0.label, group: $0.group) }
            : (model.found?.names ?? []).map { ThingGraph.Tie(id: $0.id, label: $0.name, group: $0.group) }
        return Array(all.filter { !model.pickedIds.contains($0.id) }.prefix(10))
    }

    /// What narrows a search: what sort of thing, when, and who or what is in it.
    @ViewBuilder
    private var filters: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let found = model.found, !found.kinds.isEmpty || model.kind != nil {
                SRSectionLabel(text: "What")
                kinds(found)
            }
            if model.found?.dates == true {
                SRSectionLabel(text: "When").padding(.top, 8)
                dayRow("From", $model.since)
                dayRow("To", $model.until)
            }
            if !offered.isEmpty {
                SRSectionLabel(text: "Who or what is in it").padding(.top, 8)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(offered, id: \.id) { tie in
                            Button { Task { await model.press(tie) } } label: {
                                HStack(spacing: 6) {
                                    ThingDot(group: tie.group, side: 10)
                                    Text(tie.label).font(SR.Text.bodyMedium(14)).foregroundStyle(SR.ink).lineLimit(1)
                                }
                                .padding(.horizontal, 12)
                                .frame(minHeight: 34)
                                .background(SR.ink.opacity(0.07), in: Capsule())
                                .frame(minHeight: SR.tapTarget)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Only with \(tie.label)")
                        }
                    }
                }
            }
        }
        .padding(.bottom, 10)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("search-filter-panel")
        if model.filtering {
            press("Clear the filters") {
                SRHaptic.select()
                model.unfilter()
            }
        }
        press("Search inside photos") { searchingPhotos = true }
    }

    private func dayRow(_ title: String, _ day: Binding<Date?>) -> some View {
        HStack {
            Toggle(isOn: Binding(get: { day.wrappedValue != nil }, set: { day.wrappedValue = $0 ? Date() : nil })) {
                Text(title).font(SR.Text.body(15)).foregroundStyle(day.wrappedValue == nil ? SR.inkSecondary : SR.ink)
                    .frame(width: 48, alignment: .leading)
            }
            .tint(SR.accent)
            .fixedSize()
            .accessibilityIdentifier("search-day-\(title.lowercased())")
            Spacer()
            if let value = day.wrappedValue {
                DatePicker(title, selection: Binding(get: { value }, set: { day.wrappedValue = $0 }), displayedComponents: .date)
                    .labelsHidden()
            }
        }
        .frame(minHeight: SR.tapTarget)
    }

    private func restart(at id: String = "me") {
        SRHaptic.tap()
        typing = false
        model.query = ""
        slide(.peek)
        Task { await model.begin(at: id) }
    }

    private var list: some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            if model.notYet { waiting }
            if advanced { filters }
            if model.picked.count > 1 { allOrAny }
            if let one = told { about(one) }
            if let found = model.found, !blank { answers(found) }
            if let one = told, model.words.isEmpty { tied(one) }
        }
    }

    /// A row of the drawer: full width, with a line under it.
    private func line<Row: View>(@ViewBuilder _ row: () -> Row) -> some View {
        VStack(spacing: 0) {
            row().frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 10)
            Rectangle().fill(SR.divider).frame(height: 1).accessibilityHidden(true)
        }
    }

    private func press(_ title: String, _ action: @escaping () -> Void) -> some View {
        line {
            Button(action: action) {
                Text(title).font(SR.Text.bodyMedium(15)).foregroundStyle(SR.accentInk)
                    .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder
    private var waiting: some View {
        line {
            Text("The site can't answer this search yet. Your files are where they were.")
                .font(SR.Text.secondary()).foregroundStyle(SR.inkSecondary)
        }
        press("Try again") {
            Task {
                if model.graph == nil { await model.begin() }
                await model.search(model.question)
            }
        }
        if !search { press("Go to My files") { tab = .mine } }
    }

    private var picks: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(model.picked) { name in
                    Button { model.letGo(name.id) } label: {
                        HStack(spacing: 6) {
                            Text(name.name).font(SR.Text.bodyMedium(14)).lineLimit(1)
                            Image(systemName: "xmark").font(.system(size: 11, weight: .bold)).accessibilityHidden(true)
                        }
                        .foregroundStyle(ThingInk.on(name.group))
                        .padding(.horizontal, 12)
                        .frame(minHeight: 32)
                        .background(ThingInk.fill(name.group), in: Capsule())
                        .frame(minHeight: SR.tapTarget)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Take off \(name.name)")
                }
                if let tally {
                    Text(tally)
                        .font(SR.Text.secondary()).foregroundStyle(SR.inkMuted)
                }
            }
        }
    }

    private var allOrAny: some View {
        Picker("Show items with", selection: $model.any) {
            Text("All of them").tag(false)
            Text("Any of them").tag(true)
        }
        .pickerStyle(.segmented)
        .padding(.bottom, 8)
    }

    @ViewBuilder
    private func about(_ one: ThingAbout) -> some View {
        line {
            VStack(alignment: .leading, spacing: 4) {
                Text(one.thing.map { ThingsLogic.word($0.kind) } ?? (one.name?.type ?? "").replacingOccurrences(of: "_", with: " ").capitalized)
                    .font(SR.Text.label()).foregroundStyle(SR.inkMuted)
                Text(one.label).font(SR.Text.display()).foregroundStyle(SR.ink)
                let says = one.thing.map { [ThingsLogic.when($0), $0.says].filter { !$0.isEmpty }.joined(separator: ". ") }
                    ?? (one.name?.summary ?? "").replacingOccurrences(of: "**", with: "")
                if !says.isEmpty { Text(says).font(SR.Text.secondary()).foregroundStyle(SR.inkSecondary) }
            }
            .accessibilityElement(children: .combine)
        }
        if let thing = one.thing {
            press("Open it") { open(thing) }
        }
        if let left = model.graph?.node(one.id)?.more, left > 0 {
            press("Show \(min(left, ThingGraph.step)) more on the graph") {
                model.more()
                slide(.peek)
            }
        }
        if one.thing != nil && !one.with.isEmpty {
            SRSectionLabel(text: "Goes with").padding(.top, 18)
            ForEach(one.with) { row($0) }
        }
    }

    @ViewBuilder
    private func answers(_ found: ThingsFound) -> some View {
        if !model.words.isEmpty && model.picked.isEmpty && model.kind == nil { called(found.names) }
        if !search && (found.kinds.count > 1 || model.kind != nil) { kinds(found) }
        ForEach(model.things) { row($0) }
        if model.things.count < found.total {
            press("Show more of \(found.total)") { Task { await model.next() } }
        }
        if !model.near.isEmpty {
            SRSectionLabel(text: "Also about it").padding(.top, 18)
            ForEach(model.near) { row($0) }
        }
        VStack(alignment: .leading, spacing: 4) {
            if found.things.isEmpty && model.near.isEmpty && (found.names.isEmpty || !model.picked.isEmpty || model.filtering) { Text(model.picked.count > 1 && !model.any ? "Nothing has all of them in it." : search && model.filtering ? "Nothing found with these filters." : "Nothing found.") }
            if found.loose { Text("Nothing has every word. These have some of them.") }
            if !found.missing.isEmpty { Text("Not read just now, so something may be missing: \(found.missing.joined(separator: ", ")).") }
        }
        .font(SR.Text.secondary(13)).foregroundStyle(SR.inkMuted)
        .padding(.vertical, 10)
    }

    /// Who and what answers to the words. Pressed, the list keeps to what has it in.
    @ViewBuilder
    private func called(_ names: [ThingName]) -> some View {
        ForEach(names.prefix(4)) { name in
            line {
                Button {
                    typing = false
                    Task { await model.press(ThingGraph.Tie(id: name.id, label: name.name, group: name.group)) }
                } label: {
                    HStack(spacing: 10) {
                        ThingDot(group: name.group, side: 14)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(name.name).font(SR.Text.bodyMedium(15)).foregroundStyle(SR.ink)
                            Text(ThingsLogic.known(name)).font(SR.Text.secondary(12)).foregroundStyle(SR.inkMuted)
                        }
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("search-name-\(name.id)")
            }
        }
    }

    private func kinds(_ found: ThingsFound) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                kindButton(nil, "All", found.kinds.reduce(0) { $0 + $1.count })
                ForEach(found.kinds) { kindButton($0.kind, $0.label, $0.count) }
                // The one chosen stays, to be let go of, when there are none.
                if let kind = model.kind, !found.kinds.contains(where: { $0.kind == kind }) { kindButton(kind, ThingsLogic.word(kind), 0) }
            }
        }
    }

    private func kindButton(_ kind: String?, _ label: String, _ count: Int) -> some View {
        let on = model.kind == kind
        return Button {
            SRHaptic.select()
            model.kind = kind
        } label: {
            Text("\(label) \(count)")
                .font(SR.Text.mono(13))
                .foregroundStyle(on ? SR.paper : SR.inkSecondary)
                .padding(.horizontal, 12)
                .frame(minHeight: 34)
                .background(on ? SR.ink : SR.ink.opacity(0.07), in: Capsule())
                .frame(minHeight: SR.tapTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func row(_ t: Thing) -> some View {
        line {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 6) {
                    Button { open(t) } label: {
                        ThingWords(thing: t)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    pictures(t)
                }
                Button { put(t) } label: {
                    Image(systemName: "point.3.connected.trianglepath.dotted")
                        .foregroundStyle(SR.accentInk)
                        .frame(width: SR.tapTarget, height: SR.tapTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("What goes with \(t.title)")
            }
        }
    }

    @ViewBuilder
    private func pictures(_ t: Thing) -> some View {
        let shown = (t.photos?.assets ?? []).filter { ThingsLogic.thumb($0) != nil }.prefix(4)
        if !shown.isEmpty {
            HStack(spacing: 3) {
                ForEach(Array(shown), id: \.self) { asset in
                    Button { show(asset, of: t) } label: {
                        DrivePhotoThumb(path: ThingsLogic.thumb(asset)!, pixels: 240, icon: "photo").frame(height: 60)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Open a photo, \(t.title)")
                }
            }
        }
    }

    @ViewBuilder
    private func tied(_ one: ThingAbout) -> some View {
        if one.name != nil && !one.ties.isEmpty {
            SRSectionLabel(text: "Tied to \(one.label)").padding(.top, 18)
            ForEach(one.ties) { tie in
                line {
                    Button {
                        slide(.peek)
                        Task { await model.press(ThingGraph.Tie(id: tie.id, label: tie.drawn, group: tie.group)) }
                    } label: {
                        HStack(spacing: 10) {
                            ThingDot(group: tie.group, side: 12)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(tie.label).font(SR.Text.bodyMedium(15)).foregroundStyle(SR.ink)
                                if let how = tie.how { Text(how).font(SR.Text.secondary(12)).foregroundStyle(SR.inkMuted) }
                            }
                            Spacer(minLength: 0)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: Opening

    /// Onto the graph, with the drawer down so it can be seen there.
    private func put(_ t: Thing) {
        typing = false
        slide(.peek)
        Task { await model.press(ThingGraph.Tie(id: t.ref, label: "\(ThingsLogic.word(t.kind)): \(t.title)", group: "thing")) }
    }

    private func open(_ t: Thing) {
        SRHaptic.tap()
        typing = false
        router.openThing(t)
    }

    private func show(_ asset: String, of t: Thing) { photo = PhotoHit(asset, of: t) }
}

// MARK: - The graph, drawn

enum ThingInk {
    private static func hue(_ group: String) -> SR.Hue? {
        switch group {
        case "person": return SR.Hue.family
        case "organisation": return SR.Hue.chat
        case "project": return SR.Hue.trips
        case "place": return SR.Hue.health
        case "thing": return SR.Hue.news
        default: return nil
        }
    }
    static func fill(_ group: String) -> Color { hue(group)?.base ?? SR.inkSecondary }
    static func on(_ group: String) -> Color { hue(group)?.onFill ?? SR.paper }
}

/// A name is round; a thing with names in it (an email, a trip) is square.
private struct ThingDot: View {
    let group: String
    let side: CGFloat

    var body: some View {
        RoundedRectangle(cornerRadius: group == "thing" ? 2 : side / 2, style: .circular)
            .fill(ThingInk.fill(group))
            .frame(width: side, height: side)
            .accessibilityHidden(true)
    }
}

/// Drag to move about, pinch for closer, press one to open it. What is drawn
/// stays put; the view moves only as far as it takes to show what was added.
/// It fills the page: `top` and `bottom` are what lies over its edges, and what
/// is brought into sight is brought between them.
private struct ThingGraphView: View {
    let graph: ThingGraph
    let picked: Set<String>
    let opening: String?
    let added: [String]
    let top: CGFloat
    let bottom: CGFloat
    /// Bumped to see all of it.
    let frameToken: Int
    /// Under a drawer right up it cannot be seen or pressed, so it is not read
    /// out. Said of each name: hiding what holds them does not hide them.
    let covered: Bool
    /// Not drawn at all: the search is a box and a list until its drawer is let
    /// down. Unseen but there, its names could still be found by VoiceOver.
    let away: Bool
    let press: (ThingGraph.Node) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var scale = 1.0
    @State private var offset = CGSize.zero
    /// Moved or pinched since it was last framed: then it is left alone.
    @State private var byHand = false
    @GestureState private var drag = CGSize.zero
    @GestureState private var pinch = 1.0

    /// Smaller than this and the names cannot be read, so it is never chosen
    /// for him; a pinch, or seeing all of it, may go further out.
    private static let readable = 0.9
    private static let closest = 1.25
    private static let zoom = 0.3...2.0

    var body: some View {
        GeometryReader { room in
            let clear = self.clear(room.size)
            let k = held(scale * pinch)
            // A pinch is about the middle of what is in sight.
            let moved = CGSize(width: offset.width * k / scale + drag.width, height: offset.height * k / scale + drag.height)
            let at = Dictionary(graph.nodes.map { ($0.id, CGPoint(x: clear.midX + moved.width + $0.x * k, y: clear.midY + moved.height + $0.y * k)) }, uniquingKeysWith: { a, _ in a })
            ZStack {
                Color.clear.contentShape(Rectangle())
                ForEach(away ? [] : graph.edges) { edge in
                    if let a = at[edge.a], let b = at[edge.b] {
                        let lit = picked.contains(edge.a) || picked.contains(edge.b)
                        Path { p in
                            p.move(to: a)
                            p.addLine(to: b)
                        }
                        .stroke(lit ? SR.ink : SR.line, lineWidth: lit ? 2.5 : 1.5)
                    }
                }
                .accessibilityHidden(true)
                ForEach(away ? [] : graph.nodes) { node in
                    if let p = at[node.id] {
                        let rows = ThingGraph.lines(node.label, graph.shape)
                        Button { press(node) } label: { mark(node, rows) }
                            .buttonStyle(.plain)
                            .scaleEffect(k)
                            // The dot is on the spot, and the name hangs under it.
                            .position(x: p.x, y: p.y + (2 + graph.shape.line / 2 * Double(rows.count)) * k)
                            .accessibilityLabel(node.label)
                            .accessibilityValue(node.more > 0 ? "\(node.more) more to add" : "")
                            .accessibilityAddTraits(picked.contains(node.id) ? .isSelected : [])
                            .accessibilityHidden(covered)
                    }
                }
            }
            .gesture(DragGesture(minimumDistance: 6)
                .updating($drag) { value, state, _ in state = value.translation }
                .onEnded {
                    byHand = true
                    offset = CGSize(width: offset.width + $0.translation.width, height: offset.height + $0.translation.height)
                })
            .simultaneousGesture(MagnifyGesture()
                .updating($pinch) { value, state, _ in state = value.magnification }
                .onEnded { value in
                    byHand = true
                    let next = held(scale * value.magnification)
                    offset = CGSize(width: offset.width * next / scale, height: offset.height * next / scale)
                    scale = next
                })
            .onAppear { look(clear.size) }
            .onChange(of: graph.nodes[0].id) { _, _ in look(clear.size) }
            .onChange(of: added) { _, _ in look(clear.size) }
            .onChange(of: frameToken) { _, _ in look(clear.size, whole: true) }
            .onChange(of: bottom) { _, _ in
                // The drawer has settled somewhere else.
                if !byHand { look(self.clear(room.size).size) }
            }
        }
        .clipped()
    }

    private func held(_ k: Double) -> Double { min(Self.zoom.upperBound, max(Self.zoom.lowerBound, k)) }

    /// What is in sight between the tabs and the drawer. A drawer pulled right
    /// up hides the graph, so it is left framed for one that is half way.
    private func clear(_ size: CGSize) -> CGRect {
        let under = min(bottom, size.height * 0.58)
        return CGRect(x: 0, y: top, width: size.width, height: max(1, size.height - top - under))
    }

    private func mark(_ node: ThingGraph.Node, _ rows: [String]) -> some View {
        let on = picked.contains(node.id), root = node.from == nil
        return VStack(spacing: 4) {
            ThingDot(group: node.group, side: root ? 34 : 26)
                .overlay {
                    if !node.opened || node.more > 0 {
                        Image(systemName: "plus").font(.system(size: 13, weight: .bold)).foregroundStyle(ThingInk.on(node.group))
                    }
                }
                .opacity(opening == node.id ? 0.4 : 1)
            // A fixed size: the placing leaves room for exactly this. The same
            // names are in the drawer, at the reader's own size.
            Text(rows.joined(separator: "\n"))
                .font(.system(size: 14, weight: on || root ? .bold : .medium))
                .multilineTextAlignment(.center)
                .foregroundStyle(SR.ink)
                .fixedSize()
                .frame(height: graph.shape.line * Double(rows.count))
                // Lines pass behind a name, not through it.
                .padding(.horizontal, 3)
                .background(on ? .clear : SR.paper.opacity(0.85), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
        }
        .padding(6)
        .background {
            if on {
                RoundedRectangle(cornerRadius: 8, style: .continuous).fill(SR.paper)
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(SR.accent.opacity(0.22)))
            }
        }
        .contentShape(Rectangle())
    }

    /// Brings into sight as much as can be read at once: all of the graph; or
    /// the one just pressed with all it is tied to; or it and what it added.
    private func look(_ size: CGSize, whole: Bool = false) {
        guard size.width > 1, size.height > 1 else { return }
        func fits(_ box: ThingGraph.Box) -> Double {
            min((size.width - 12) / (box.x2 - box.x1), (size.height - 12) / (box.y2 - box.y1))
        }
        let new = Set(added)
        let views = [graph.nodes, added.first.map { graph.around($0) } ?? [], graph.nodes.filter { new.contains($0.id) }].compactMap { graph.box(of: $0) }
        guard let all = views.first, let last = views.last else { return }
        let box = whole ? all : views.first { fits($0) >= Self.readable } ?? last
        let next = min(Self.closest, max(whole ? Self.zoom.lowerBound : Self.readable, fits(box)))
        byHand = false
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.4)) {
            scale = next
            offset = CGSize(width: -(box.x1 + box.x2) / 2 * next, height: -(box.y1 + box.y2) / 2 * next)
        }
    }
}

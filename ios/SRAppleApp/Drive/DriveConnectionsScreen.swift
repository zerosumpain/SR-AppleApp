import SwiftUI

// Drive's first tab for the owner: one search over everything he has, and the
// graph that is the way through it. Type, and what answers is drawn and listed;
// press a name and it is picked, the graph grows from there and the list keeps
// to what has it in it. The same search as Drive's Connections and the `/` menu
// on the site (`DriveThingsLogic`). The owner's alone, as himself: the site
// answers nobody else.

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

// MARK: - The model

@MainActor
final class DriveThingsModel: ObservableObject {
    struct Question: Equatable {
        var q = ""
        var names: [String] = []
        var any = false
        var kind: String?
        var isEmpty: Bool { q.isEmpty && names.isEmpty }
    }

    @Published var query = ""
    @Published var any = false
    @Published var kind: String?
    @Published private(set) var graph: ThingGraph?
    @Published private(set) var picked: [ThingName] = []
    /// The one the screen tells of: pressed last, or where it started.
    @Published private(set) var current: ThingAbout?
    @Published private(set) var found: ThingsFound?
    @Published private(set) var things: [Thing] = []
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
    /// Bumped when the graph starts again, so a late answer is dropped.
    private var turn = 0

    private static let away = "The search over everything is not answering just now. Your files are not affected."

    var words: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    var pickedIds: Set<String> { Set(picked.map(\.id)) }

    var question: Question {
        let q = ThingsLogic.wordsLeft(words, picked: picked.map(\.name))
        var names = picked.map(\.id)
        if names.isEmpty && words.isEmpty, let one = current?.name { names = [one.id] }
        return Question(q: q, names: names, any: any, kind: kind)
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
        guard !f.q.isEmpty, f.q == words, picked.isEmpty, drawn != f.q else { return }
        let ties = f.names.prefix(8).map { ThingGraph.Tie(id: $0.id, label: $0.name, group: $0.group) }
            + f.things.prefix(6).map { ThingGraph.Tie(id: $0.ref, label: "\(ThingsLogic.word($0.kind)): \($0.title)", group: "thing") }
        guard !ties.isEmpty else { return }
        turn += 1
        opening = nil
        drawn = f.q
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
            searching = false
            return
        }
        if !now.q.isEmpty {
            try? await Task.sleep(nanoseconds: 250_000_000)
            guard !Task.isCancelled else { return }
        }
        searching = true
        defer { if now == question { searching = false } }
        do {
            let f: ThingsFound = try await SiteClient.shared.send(ThingsLogic.search(now.q, names: now.names, any: now.any, kind: now.kind), timeout: 30)
            guard !Task.isCancelled, now == question else { return }
            notYet = false
            found = f
            things = f.things
            message = nil
            draw(f)
        } catch {
            guard now == question, !Task.isCancelled, !Self.cancelled(error) else { return }
            if case SiteError.expired = error { notYet = true; return }
            message = Self.away
        }
    }

    func next() async {
        let now = question
        guard !searching, let f = found, things.count < f.total else { return }
        searching = true
        defer { searching = false }
        let path = ThingsLogic.search(now.q, names: now.names, any: now.any, kind: now.kind, from: things.count)
        guard let more: ThingsFound = try? await SiteClient.shared.send(path, timeout: 30), now == question else { return }
        let had = Set(things.map(\.ref))
        things += more.things.filter { !had.contains($0.ref) }
    }
}

// MARK: - The screen

struct DriveConnectionsScreen: View {
    @Binding var tab: DriveTab
    @StateObject private var model = DriveThingsModel()
    @EnvironmentObject private var router: Router
    @Environment(\.openURL) private var openURL
    @State private var searchingPhotos = false
    @State private var photo: PhotoHit?

    var body: some View {
        GeometryReader { room in
            VStack(spacing: 0) {
                DriveTabs(connections: true, tab: $tab)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                // With the keyboard up there is only room for the answers.
                if let graph = model.graph, room.size.height > 440 {
                    ThingGraphView(graph: graph, picked: model.pickedIds, opening: model.opening, added: model.added) { node in
                        Task { await model.press(ThingGraph.Tie(id: node.id, label: node.label, group: node.group)) }
                    }
                    .frame(height: room.size.height * 0.42)
                }
                list
            }
        }
        .srPaper()
        .accessibilityIdentifier("drive-connections")
        .navigationTitle("Drive")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $model.query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search everything")
        .autocorrectionDisabled()
        .toolbar {
            ToolbarItem(placement: .principal) { SRBarMark() }
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button { searchingPhotos = true } label: { Image(systemName: "sparkle.magnifyingglass") }
                    .accessibilityLabel("Search photos")
                Button { restart() } label: { Image(systemName: "arrow.counterclockwise") }
                    .accessibilityLabel("Start again from me")
            }
        }
        .task { if model.graph == nil && model.words.isEmpty { await model.begin() } }
        .task(id: model.question) { await model.search(model.question) }
        .onChange(of: model.words) { _, _ in model.kind = nil }
        .navigationDestination(isPresented: $searchingPhotos) { DrivePhotoSearchScreen() }
        .fullScreenCover(item: $photo) { DrivePhotoPreview(hit: $0) }
        .overlay(alignment: .bottom) {
            if let message = model.message {
                SRBanner(text: message, tone: SR.error).onTapGesture { model.message = nil }
            }
        }
    }

    private func restart(at id: String = "me") {
        SRHaptic.tap()
        model.query = ""
        Task { await model.begin(at: id) }
    }

    private var list: some View {
        List {
            if model.notYet { waiting }
            if !model.picked.isEmpty { picks }
            if let one = model.current { about(one) }
            if let found = model.found { answers(found) }
            if let one = model.current, model.words.isEmpty { tied(one) }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.immediately)
        .srRefreshable {
            if model.graph == nil { await model.begin() }
            await model.search(model.question)
        }
    }

    private var waiting: some View {
        Section {
            Text("The site can't answer this search yet. Pull down to try again. Your files are where they were.")
                .font(SR.Text.secondary()).foregroundStyle(SR.inkSecondary).srGlassRow()
            Button("Go to My files") { tab = .mine }.srGlassRow()
        }
    }

    private var picks: some View {
        Section {
            SRFlowLayout(spacing: 8) {
                ForEach(model.picked) { name in
                    Button { model.letGo(name.id) } label: {
                        HStack(spacing: 6) {
                            Text(name.name).font(SR.Text.bodyMedium(14)).lineLimit(1)
                            Image(systemName: "xmark").font(.system(size: 11, weight: .bold)).accessibilityHidden(true)
                        }
                        .foregroundStyle(ThingInk.on(name.group))
                        .padding(.horizontal, 12)
                        .frame(minHeight: 36)
                        .background(ThingInk.fill(name.group), in: Capsule())
                        .frame(minHeight: SR.tapTarget)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Take off \(name.name)")
                }
            }
            if model.picked.count > 1 {
                Picker("Show items with", selection: $model.any) {
                    Text("All of them").tag(false)
                    Text("Any of them").tag(true)
                }
                .pickerStyle(.segmented)
            }
        }
        .srBareRow()
    }

    @ViewBuilder
    private func about(_ one: ThingAbout) -> some View {
        Section {
            VStack(alignment: .leading, spacing: 4) {
                Text(one.thing.map { ThingsLogic.word($0.kind) } ?? (one.name?.type ?? "").replacingOccurrences(of: "_", with: " ").capitalized)
                    .font(SR.Text.label()).foregroundStyle(SR.inkMuted)
                Text(one.label).font(SR.Text.display()).foregroundStyle(SR.ink)
                let says = one.thing.map { [ThingsLogic.when($0), $0.says].filter { !$0.isEmpty }.joined(separator: ". ") }
                    ?? (one.name?.summary ?? "").replacingOccurrences(of: "**", with: "")
                if !says.isEmpty { Text(says).font(SR.Text.secondary()).foregroundStyle(SR.inkSecondary) }
            }
            .accessibilityElement(children: .combine)
            .srGlassRow()
            if let thing = one.thing, ThingsLogic.place(thing) != .graph {
                Button("Open it") { open(thing) }.srGlassRow()
            }
            if let left = model.graph?.node(one.id)?.more, left > 0 {
                Button("Show \(min(left, ThingGraph.step)) more on the graph") { model.more() }.srGlassRow()
            }
        }
        if one.thing != nil && !one.with.isEmpty {
            Section {
                ForEach(one.with) { row($0) }
            } header: { SRSectionLabel(text: "Goes with") }
        }
    }

    @ViewBuilder
    private func answers(_ found: ThingsFound) -> some View {
        Section {
            if found.kinds.count > 1 || model.kind != nil { kinds(found) }
            ForEach(model.things) { row($0) }
            if model.things.count < found.total {
                Button("Show more of \(found.total)") { Task { await model.next() } }.srGlassRow()
            }
            if found.things.isEmpty {
                Text(model.picked.count > 1 && !model.any ? "Nothing has all of them in it." : "Nothing found.")
                    .font(SR.Text.secondary()).foregroundStyle(SR.inkMuted).srGlassRow()
            }
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                if found.loose { Text("Nothing has every word. These have some of them.") }
                if !found.missing.isEmpty { Text("Not read just now, so something may be missing: \(found.missing.joined(separator: ", ")).") }
            }
            .font(SR.Text.secondary(13))
        }
    }

    private func kinds(_ found: ThingsFound) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                kindButton(nil, "All", found.kinds.reduce(0) { $0 + $1.count })
                ForEach(found.kinds) { kindButton($0.kind, $0.label, $0.count) }
            }
        }
        .srBareRow()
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
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 6) {
                Button { open(t) } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text([ThingsLogic.word(t.kind), ThingsLogic.when(t)].filter { !$0.isEmpty }.joined(separator: ", "))
                            .font(SR.Text.secondary(12)).foregroundStyle(SR.inkMuted)
                        Text(t.title).font(SR.Text.bodyMedium(15)).foregroundStyle(SR.ink).lineLimit(2)
                        if let says = t.why ?? (t.says.isEmpty || t.says == t.title ? nil : t.says) {
                            Text(says).font(SR.Text.secondary(13)).foregroundStyle(SR.inkSecondary).lineLimit(2)
                        }
                    }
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
        .srGlassRow()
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
            Section {
                ForEach(one.ties) { tie in
                    Button {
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
                    .srGlassRow()
                }
            } header: { SRSectionLabel(text: "Tied to \(one.label)") }
        }
    }

    // MARK: Opening

    private func put(_ t: Thing) {
        Task { await model.press(ThingGraph.Tie(id: t.ref, label: "\(ThingsLogic.word(t.kind)): \(t.title)", group: "thing")) }
    }

    private func open(_ t: Thing) {
        SRHaptic.tap()
        switch ThingsLogic.place(t) {
        case .file(let id): router.pushFromHub(DriveFileRef(space: .mine, id: id))
        case .recording(let id): router.pushFromHub(CaptureRef(id: id))
        case .trip(let id): router.openTrip(TripLink(tripId: id, date: nil))
        case .chat(let id): router.openThread(id)
        case .web(let href): if let url = DeskLinks.resolve(href, origin: SiteClient.shared.origin) { openURL(url) }
        case .graph:
            if let first = t.photos?.assets.first(where: { ThingsLogic.thumb($0) != nil }) { show(first, of: t) } else { put(t) }
        }
    }

    private func show(_ asset: String, of t: Thing) {
        guard let path = ThingsLogic.thumb(asset) else { return }
        photo = PhotoHit(key: asset, assetId: asset, place: t.title, thumbPath: path, previewPath: path + "?size=preview")
    }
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
private struct ThingGraphView: View {
    let graph: ThingGraph
    let picked: Set<String>
    let opening: String?
    let added: [String]
    let press: (ThingGraph.Node) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var scale = 0.8
    @State private var offset = CGSize.zero
    @GestureState private var drag = CGSize.zero
    @GestureState private var pinch = 1.0

    var body: some View {
        GeometryReader { room in
            let k = min(2, max(0.3, scale * pinch))
            let mid = CGPoint(x: room.size.width / 2, y: room.size.height / 2)
            // A pinch is about the middle of what is on screen.
            let moved = CGSize(width: offset.width * k / scale + drag.width, height: offset.height * k / scale + drag.height)
            let at = Dictionary(graph.nodes.map { ($0.id, CGPoint(x: mid.x + moved.width + $0.x * k, y: mid.y + moved.height + $0.y * k)) }, uniquingKeysWith: { a, _ in a })
            ZStack {
                Color.clear.contentShape(Rectangle())
                ForEach(graph.edges) { edge in
                    if let a = at[edge.a], let b = at[edge.b] {
                        let lit = picked.contains(edge.a) || picked.contains(edge.b)
                        Path { p in
                            p.move(to: a)
                            p.addLine(to: b)
                        }
                        .stroke(lit ? SR.ink : SR.line, lineWidth: lit ? 2 : 1.2)
                    }
                }
                .accessibilityHidden(true)
                ForEach(graph.nodes) { node in
                    if let p = at[node.id] {
                        Button { press(node) } label: { mark(node) }
                            .buttonStyle(.plain)
                            .scaleEffect(k)
                            .position(x: p.x, y: p.y + 10 * k)
                            .accessibilityLabel(node.label)
                            .accessibilityValue(node.more > 0 ? "\(node.more) more to add" : "")
                            .accessibilityAddTraits(picked.contains(node.id) ? .isSelected : [])
                    }
                }
            }
            .gesture(DragGesture(minimumDistance: 6)
                .updating($drag) { value, state, _ in state = value.translation }
                .onEnded { offset = CGSize(width: offset.width + $0.translation.width, height: offset.height + $0.translation.height) })
            .simultaneousGesture(MagnifyGesture()
                .updating($pinch) { value, state, _ in state = value.magnification }
                .onEnded { value in
                    let next = min(2, max(0.3, scale * value.magnification))
                    offset = CGSize(width: offset.width * next / scale, height: offset.height * next / scale)
                    scale = next
                })
            .onAppear { look(room.size, whole: true) }
            .onChange(of: graph.nodes[0].id) { _, _ in look(room.size, whole: true) }
            .onChange(of: added) { _, _ in look(room.size, whole: false) }
        }
        .background(SR.ink.opacity(0.04))
        .clipped()
    }

    private func mark(_ node: ThingGraph.Node) -> some View {
        let on = picked.contains(node.id), root = node.from == nil
        return VStack(spacing: 4) {
            ThingDot(group: node.group, side: root ? 28 : 20)
                .overlay {
                    if !node.opened || node.more > 0 {
                        Image(systemName: "plus").font(.system(size: 11, weight: .bold)).foregroundStyle(ThingInk.on(node.group))
                    }
                }
                .opacity(opening == node.id ? 0.4 : 1)
            // A fixed size: the placing leaves room for exactly this. The same
            // names are in the list beneath, at the reader's own size.
            Text(ThingGraph.clip(node.label))
                .font(.system(size: 13, weight: on || root ? .bold : .regular))
                .foregroundStyle(SR.ink)
                .fixedSize()
        }
        .padding(6)
        .background(on ? SR.accent.opacity(0.22) : .clear, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        .contentShape(Rectangle())
    }

    /// Shows what matters now: all of it at the start, then what was just added.
    private func look(_ size: CGSize, whole: Bool) {
        guard size.width > 0, size.height > 0 else { return }
        let ids = Set(added)
        let shown = whole || ids.isEmpty ? graph.nodes : graph.nodes.filter { ids.contains($0.id) }
        guard let first = shown.first else { return }
        let box = shown.dropFirst().reduce(ThingGraph.box(x: first.x, y: first.y, label: first.label)) { all, n in
            let b = ThingGraph.box(x: n.x, y: n.y, label: n.label)
            return ThingGraph.Box(x1: min(all.x1, b.x1), y1: min(all.y1, b.y1), x2: max(all.x2, b.x2), y2: max(all.y2, b.y2))
        }
        let fits = min((size.width - 24) / (box.x2 - box.x1), (size.height - 24) / (box.y2 - box.y1))
        // Never so small that the names cannot be read.
        let next = max(0.62, min(whole ? 1 : scale, fits))
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.4)) {
            scale = next
            offset = CGSize(width: -(box.x1 + box.x2) / 2 * next, height: -(box.y1 + box.y2) / 2 * next)
        }
    }
}

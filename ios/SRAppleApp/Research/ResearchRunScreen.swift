import SwiftUI

/// One piece of research, on the app's line: its answer as the sentence, how
/// sure that is, what was found, what is new, and then, reached dotted, what is
/// not settled and when it looks again. Followed only while it shows.
struct ResearchRunScreen: View {
    @StateObject private var store: ResearchRunStore
    @EnvironmentObject private var router: Router
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @State private var deleting = false
    @State private var stopping = false
    @State private var asking = false
    @State private var howItRan = false
    /// An open question tapped, waiting for a yes.
    @State private var lookInto: String?

    init(ref: ResearchRunRef) {
        _store = StateObject(wrappedValue: ResearchRunStore(id: ref.id))
    }

    var body: some View {
        ResearchPageFrame(title: store.run?.way ?? "Research", identifier: "research-run") {
            if store.gone {
                ResearchTop(sentence: LineSentence(runs: [.init("This is not there any more.", .strong)]), identifier: "research-gone").srPoster(0)
            } else if let run = store.run {
                top(run).srPoster(0, foot: 14)
                found(run)
                lately(run)
                ahead(run)
            } else {
                ResearchWaiting(trouble: store.said) { Task { await store.load() } }.srPoster(0)
            }
        }
        .researchLinks { open($0) }
        .toolbar { ToolbarItem(placement: .topBarTrailing) { menu } }
        // Cancelled when the screen goes, or another is pushed over it, and
        // begun again when a run starts or stops running.
        .task(id: "\(phase == .active) \(store.run?.live ?? false)") {
            guard phase == .active else { return }
            await store.load()
            await store.follow()
        }
        .srRefreshable { await store.load() }
        .researchBanner(store.run == nil || store.gone || asking ? nil : store.said) { store.hush() }
        .sheet(isPresented: $asking) {
            if let can = store.run?.can {
                ResearchFollowSheet(store: store, canAsk: can.followUp, canAdd: can.add) { id in router.pushFromHere(ResearchRunRef(id: id)) }
            }
        }
        .sheet(isPresented: $howItRan) {
            if let run = store.run { ResearchRanSheet(run: run) }
        }
        .confirmationDialog("Look into this?", isPresented: Binding(get: { lookInto != nil }, set: { if !$0 { lookInto = nil } }),
                            titleVisibility: .visible, presenting: lookInto) { question in
            Button("Look into it") { followUp(question) }
            Button("Cancel", role: .cancel) {}
        } message: { Text($0) }
        .confirmationDialog("Stop this research?", isPresented: $stopping, titleVisibility: .visible) {
            Button("Stop", role: .destructive) { Task { await store.control("stop") } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("It writes up what it has and ends.")
        }
        .confirmationDialog("Delete this research?", isPresented: $deleting, titleVisibility: .visible) {
            Button("Delete", role: .destructive) { Task { if await store.delete() { dismiss() } } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Its findings and sources go, on the website too. This cannot be undone.")
        }
    }

    private var menu: some View {
        Menu {
            if let can = store.run?.can {
                if can.resume { Button { Task { await store.control("resume") } } label: { Label("Carry on", systemImage: "play") } }
                if can.pause { Button { Task { await store.control("pause") } } label: { Label("Pause", systemImage: "pause") } }
                if can.stop { Button { stopping = true } label: { Label("Stop and write up", systemImage: "stop") } }
            }
            if store.run != nil { Button { howItRan = true } label: { Label("How it ran", systemImage: "list.bullet.clipboard") } }
            Link(destination: SiteClient.shared.webURL("research/\(store.id)")) { Label("Open on the web", systemImage: "safari") }
            if store.run?.can?.delete == true {
                Button(role: .destructive) { deleting = true } label: { Label("Delete", systemImage: "trash") }
            }
        } label: {
            Image(systemName: "ellipsis.circle")
        }
        .disabled(store.busy)
        .accessibilityLabel("More")
        .accessibilityIdentifier("research-menu")
    }

    /// A tapped [n].
    private func open(_ number: Int) {
        guard let ref = store.run?.refs.first(where: { $0.number == number }) else { return }
        SRHaptic.tap()
        router.pushFromHere(ResearchSourceRef(runId: store.id, sourceId: ref.sourceId))
    }

    private func followUp(_ words: String) {
        Task {
            if let id = await store.follow(up: words).newRun { router.pushFromHere(ResearchRunRef(id: id)) }
        }
    }

    // MARK: The answer, and how sure it is

    private func top(_ run: ResearchRun) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ResearchTop(sentence: ResearchLine.run(run), identifier: "research-answer", over: run.topic,
                        under: ResearchWords.ago(run.completedAt ?? run.createdAt))
            if let can = run.can, can.followUp || can.add {
                ResearchMain(title: can.followUp ? "Ask a follow-up" : "Add a page to read", icon: "plus", identifier: "research-follow-up") { asking = true }
                    .padding(.horizontal, SRLine.trailing)
                    .padding(.bottom, 14)
            }
            if let now = ResearchLine.now(run) {
                SRStopRow(stop: SRStop(mark: .dot(SR.accent), title: now.title, detail: now.detail, titleLines: 3, detailLines: 2))
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("research-now")
            }
            if run.status == "paused", run.can?.resume == true {
                ResearchBeside(mark: .ring(SR.accent)) {
                    SRStopWords(title: "Paused", detail: "Nothing is being looked up.", detailLines: 2)
                    Button { Task { await store.control("resume") } } label: { SRAnswer(title: "Carry on", busy: store.busy) }
                        .buttonStyle(.plain)
                        .disabled(store.busy)
                }
            }
            if let parent = run.parent {
                ResearchDoor(title: "Follows on from", detail: parent.topic, icon: "arrow.turn.left.up", value: ResearchRunRef(id: parent.id))
            }
            if let words = ResearchLine.answer(run) {
                ResearchBeside(mark: .symbol("text.alignleft", ResearchInk.hue)) {
                    ResearchProse(markdown: words, refs: run.refs) { open($0) }
                }
                .accessibilityIdentifier("research-answer-full")
            }
            if !run.standings.isEmpty {
                SRLineHeading(text: "How sure")
                ForEach(run.standings) { one in
                    ResearchStopLink(stop: SRStop(mark: ResearchInk.standing(one.id),
                                                  title: one.label.isEmpty ? ResearchWords.standing(one.id) ?? one.id : one.label, figure: "\(one.n)", titleLines: 2),
                                     value: list(run, .findings, standing: one.id), identifier: "research-standing-\(one.id)")
                }
            }
        }
    }

    private func list(_ run: ResearchRun, _ what: ResearchListRef.What, standing: String? = nil, only: [String] = []) -> ResearchListRef {
        ResearchListRef(runId: run.id, what: what, standing: standing, findings: only, canDismiss: run.can?.dismiss ?? true)
    }

    // MARK: What was found

    @ViewBuilder
    private func found(_ run: ResearchRun) -> some View {
        let parts = ResearchLine.parts(run), disputes = run.report?.disputes ?? []
        let findings = run.counts?.findings ?? 0, sources = run.counts?.sources ?? 0
        if !parts.isEmpty || !disputes.isEmpty || findings + sources > 0 {
            VStack(alignment: .leading, spacing: 0) {
                SRLineHeading(text: "What was found")
                ForEach(parts) { part in
                    ResearchStopLink(stop: SRStop(mark: .ring(ResearchInk.hue.onPage), title: part.title, detail: part.detail, titleLines: 3, detailLines: 3),
                                     value: part.reading, identifier: "research-part-\(part.id)")
                }
                ForEach(Array(disputes.enumerated()), id: \.offset) { _, dispute in
                    ResearchStopLink(stop: SRStop(mark: .dot(SR.warn), title: dispute.headline, detail: "Sources differ on this", titleLines: 4),
                                     value: list(run, .findings, only: dispute.factIds), identifier: "research-dispute")
                }
                if findings > 0 {
                    ResearchDoor(title: "Every finding", detail: "Each with the words it rests on", icon: "quote.opening", figure: "\(findings)",
                                 identifier: "research-findings", value: list(run, .findings))
                }
                if sources > 0 {
                    ResearchDoor(title: "Where it looked", detail: "The pages and files it used", icon: "globe", figure: "\(sources)",
                                 identifier: "research-sources", value: list(run, .sources))
                }
                ResearchDoor(title: "What it is tied to", detail: "Your other research, and the rest of the site", icon: "point.3.connected.trianglepath.dotted",
                             identifier: "research-connections", value: ResearchConnectionsRef(runId: run.id))
            }
            .srPoster(1, foot: 14)
        }
    }

    // MARK: What is new, and what was made

    @ViewBuilder
    private func lately(_ run: ResearchRun) -> some View {
        let canMake = run.can?.make == true && (run.counts?.findings ?? 0) > 0
        if !store.updates.isEmpty || !run.watches.isEmpty || !run.things.isEmpty || canMake {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(ResearchWords.byDay(store.updates)) { day in
                    SRLineHeading(text: day.id)
                    ForEach(day.items) { update in
                        SRStopRow(stop: SRStop(mark: update.isNew ? .dot(ResearchInk.hue.onPage) : .ring(ResearchInk.hue.onPage), title: update.headline,
                                               detail: update.body.isEmpty ? nil : update.body, figure: update.isNew ? "New" : nil,
                                               figureColour: SR.accentInk, titleLines: 4, detailLines: 8))
                            .accessibilityElement(children: .combine)
                    }
                }
                if !run.watches.isEmpty {
                    SRLineHeading(text: "Pages being watched")
                    ForEach(run.watches) { watch($0, in: run) }
                }
                if !run.things.isEmpty || canMake {
                    SRLineHeading(text: "Made from it")
                    ForEach(run.things) { thing in
                        ResearchDoor(title: thing.title, detail: ResearchLine.made(thing.kindLabel, thing.status, thing.statusWords),
                                     icon: ResearchInk.symbol(thing.kind), value: ResearchPage.thing(thing.id))
                    }
                    if canMake {
                        ResearchDoor(title: "Make something", detail: "A report, a page, a chart or something to listen to", icon: "plus",
                                     identifier: "research-make-door", value: ResearchPage.make(runId: run.id))
                        ResearchDoor(title: "Write from it", detail: "Pick findings in Studio and say what it is for", icon: "square.and.pencil",
                                     identifier: "research-studio-door", value: ResearchPage.studio(runId: run.id))
                    }
                }
            }
            .srPoster(2, foot: 14)
        }
    }

    @ViewBuilder
    private func watch(_ watch: ResearchWatch, in run: ResearchRun) -> some View {
        if let sourceId = watch.sourceId {
            ResearchDoor(title: watch.title, detail: ResearchWords.watched(watch), icon: "eye.fill", value: ResearchSourceRef(runId: run.id, sourceId: sourceId))
        } else {
            SRStopRow(stop: SRStop(mark: .symbol("eye.fill", ResearchInk.hue), title: watch.title, detail: ResearchWords.watched(watch), titleLines: 3, detailLines: 2))
                .accessibilityElement(children: .combine)
        }
    }

    // MARK: Not settled yet

    @ViewBuilder
    private func ahead(_ run: ResearchRun) -> some View {
        let open = run.report?.openQuestions ?? [], change = run.report?.wouldChange ?? [], next = ResearchLine.next(run)
        if !open.isEmpty || !change.isEmpty || next != nil {
            VStack(alignment: .leading, spacing: 0) {
                SRLineHeading(text: "Not settled yet")
                ForEach(open, id: \.self) { question in
                    let row = SRStopRow(stop: SRStop(mark: .ring(ResearchInk.ahead), title: question,
                                                     detail: run.can?.followUp == true ? "Tap to look into it" : nil, titleLines: 5, later: true))
                    if run.can?.followUp == true {
                        Button { SRHaptic.tap(); lookInto = question } label: { row }
                            .buttonStyle(.plain)
                            .disabled(store.busy)
                            .accessibilityElement(children: .combine)
                            .accessibilityIdentifier("research-open-question")
                    } else {
                        row.accessibilityElement(children: .combine)
                    }
                }
                ForEach(change, id: \.self) { words in
                    SRStopRow(stop: SRStop(mark: .ring(ResearchInk.ahead), title: "What would change the answer", detail: words, titleLines: 2, detailLines: 6, later: true))
                        .accessibilityElement(children: .combine)
                }
                if let next {
                    SRStopRow(stop: SRStop(mark: .symbol("clock.fill", .trips), title: next.title, detail: next.detail, titleLines: 2, later: true))
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("research-next-look")
                }
            }
            .srPoster(3, foot: 24)
        }
    }
}

// MARK: - A part of it, read

/// One part of the write-up on a page of its own, at a width made for reading.
struct ResearchReadingScreen: View {
    let reading: ResearchReading
    @EnvironmentObject private var router: Router

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                SRLead(sentence: LineSentence(runs: [.init(reading.title, .strong)]), identifier: "research-reading-title")
                if let table = reading.table { rows(table) } else {
                    ResearchProse(markdown: reading.markdown, refs: reading.refs) { open($0) }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, SRLine.trailing)
            .padding(.top, 12)
            .padding(.bottom, 32)
            .srPoster(0)
            .srPosterWall()
        }
        .researchLinks { open($0) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("research-reading")
        .srGround(.quiet, page: .research)
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func open(_ number: Int) {
        guard let ref = reading.refs.first(where: { $0.number == number }) else { return }
        SRHaptic.tap()
        router.pushFromHere(ResearchSourceRef(runId: reading.runId, sourceId: ref.sourceId))
    }

    /// A table as one entry under another: columns do not fit a phone, and not
    /// at all at large text.
    private func rows(_ table: ResearchReport.Table) -> some View {
        ForEach(Array(table.rows.enumerated()), id: \.offset) { _, row in
            VStack(alignment: .leading, spacing: 4) {
                Text(ResearchLine.plain(row.first ?? "")).font(SRType.rounded(18, .bold, .headline)).foregroundStyle(SR.ink)
                ForEach(Array(row.enumerated().dropFirst()), id: \.offset) { column, cell in
                    HStack(alignment: .firstTextBaseline, spacing: 13) {
                        Text(column < table.columns.count ? table.columns[column] : "").font(SR.Text.secondary()).foregroundStyle(SR.inkSecondary)
                        Spacer(minLength: 0)
                        Text(ResearchLine.plain(cell)).font(SR.Text.bodyMedium()).foregroundStyle(SR.ink).multilineTextAlignment(.trailing)
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
        }
    }
}

// MARK: - Asking more of it

/// A question that follows, or pages for it to read: the site is told which by
/// what was typed.
struct ResearchFollowSheet: View {
    @ObservedObject var store: ResearchRunStore
    let canAsk: Bool
    let canAdd: Bool
    let started: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var words = ""
    @FocusState private var typing: Bool

    private var isLinks: Bool { !ResearchWords.readInput(words).urls.isEmpty }
    private var ready: Bool {
        !words.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && (isLinks ? canAdd : canAsk || canAdd)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    TextField(canAsk ? "What else do you want to know?" : "A web address to read", text: $words, axis: .vertical)
                        .lineLimit(2...7)
                        .focused($typing)
                        .researchBox(large: true)
                        .accessibilityIdentifier("research-follow-up-words")
                    ResearchNote(text: isLinks ? (canAdd ? "It will read this next." : "This research has ended, so it cannot read more pages. Ask a question instead.")
                        : canAsk && canAdd ? "Ask a question, or paste a web address for it to read." : canAsk ? "It starts from what this found." : "Paste a web address for it to read.")
                    if let message = store.message { ResearchNote(text: message, tone: SR.error) }
                }
                .padding(.horizontal, SRLine.trailing)
                .padding(.top, 12)
            }
            .srGround(.quiet)
            .navigationTitle(canAsk ? "Follow-up" : "Add to it")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .safeAreaInset(edge: .bottom) {
                ResearchFoot(title: isLinks ? "Add it" : "Ask", icon: "arrow.right", busy: store.busy, disabled: !ready, identifier: "research-follow-up-send") { send() }
            }
            .onAppear {
                store.hush()
                typing = true
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func send() {
        Task {
            if isLinks || !canAsk {
                if await store.add(words) { dismiss() }
                return
            }
            let got = await store.follow(up: words)
            // A question that was refused stays in the box.
            guard got.taken else { return }
            dismiss()
            if let id = got.newRun { started(id) }
        }
    }
}

// MARK: - How it ran

struct ResearchRanSheet: View {
    let run: ResearchRun
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                if !run.goals.isEmpty {
                    Section("What it was asked to do") { ForEach(run.goals, id: \.self) { words($0) } }
                }
                if let ran = run.ran {
                    Section {
                        LabeledContent("Rounds", value: "\(ran.rounds)")
                        LabeledContent("Pages read", value: "\(ran.documents)")
                        if run.elapsedMs > 0 { LabeledContent("Time", value: ResearchWords.duration(ms: run.elapsedMs)) }
                        if let used = ran.used {
                            LabeledContent("Paid searches", value: ran.limits.map { "\(used.paidSearches) of \($0.paidPerRun)" } ?? "\(used.paidSearches)")
                            LabeledContent("Model calls", value: ran.limits.map { "\(used.modelCalls) of \($0.modelCallsPerRun)" } ?? "\(used.modelCalls)")
                        }
                    }
                    if !ran.searches.isEmpty {
                        Section("Searched for") { ForEach(Array(ran.searches.enumerated()), id: \.offset) { words($0.element.query) } }
                    }
                    if !ran.steps.isEmpty {
                        Section("Step by step") {
                            ForEach(Array(ran.steps.enumerated()), id: \.offset) { words($0.element.note, tone: $0.element.status == "failed" ? SR.error : SR.ink) }
                        }
                    }
                } else {
                    Section { words("Nothing was kept about how this one ran.") }
                }
            }
            .font(SR.Text.body())
            .srGround(.quiet)
            .navigationTitle("How it ran")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }

    private func words(_ text: String, tone: Color = SR.ink) -> some View {
        Text(verbatim: text).font(SR.Text.body()).foregroundStyle(tone)
    }
}

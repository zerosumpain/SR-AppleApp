import SwiftUI

/// One run: the answer with its citations, how sure, what is disputed and still
/// open, what is new, and what can be done with it. Followed only while it shows.
struct ResearchRunScreen: View {
    @StateObject private var store: ResearchRunStore
    @EnvironmentObject private var router: Router
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @State private var deleting = false
    @State private var stopping = false
    @State private var link = ""
    @State private var question = ""
    @State private var howItRan = false

    init(ref: ResearchRunRef) {
        _store = StateObject(wrappedValue: ResearchRunStore(id: ref.id))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SR.cardGap) {
                if store.gone {
                    SREmpty(title: "Not there any more", icon: "doc.text.magnifyingglass", message: store.said)
                } else if let run = store.run {
                    content(run)
                } else if let message = store.said {
                    SREmpty(title: "Could not read this run", icon: "exclamationmark.triangle", message: message,
                            actionLabel: "Try again", action: { retry() })
                } else {
                    ProgressView().tint(SR.accent).frame(maxWidth: .infinity, minHeight: 200)
                }
            }
            .padding(SR.gutter)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollDismissesKeyboard(.interactively)
        .researchLinks { open($0) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("research-run")
        .srGround(.quiet)
        .navigationTitle(store.run?.way ?? "Research")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .topBarTrailing) { menu } }
        // Cancelled when the screen goes, or another is pushed over it, and
        // begun again when a run starts or stops running.
        .task(id: "\(phase == .active) \(store.run?.live ?? false)") {
            guard phase == .active else { return }
            await store.load()
            await store.follow()
        }
        .srRefreshable { await store.load() }
        .overlay(alignment: .bottom) {
            if store.run != nil, !store.gone, let message = store.said {
                SRBanner(text: message)
                    .onTapGesture { store.hush() }
            }
        }
        .confirmationDialog("Stop this research?", isPresented: $stopping, titleVisibility: .visible) {
            Button("Stop", role: .destructive) { Task { await store.control("stop") } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("It writes up what it has and ends.")
        }
        .confirmationDialog("Delete this research?", isPresented: $deleting, titleVisibility: .visible) {
            Button("Delete", role: .destructive) { delete() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Its findings and sources go, on the website too. This cannot be undone.")
        }
    }

    private func retry() {
        Task { await store.load() }
    }

    private func delete() {
        Task {
            if await store.delete() { dismiss() }
        }
    }

    private var menu: some View {
        Menu {
            Link(destination: SiteClient.shared.webURL("research/\(store.id)")) {
                Label("Open on the web", systemImage: "safari")
            }
            if store.run?.can?.delete == true {
                Button(role: .destructive) { deleting = true } label: { Label("Delete", systemImage: "trash") }
            }
        } label: {
            Image(systemName: "ellipsis.circle")
        }
        .accessibilityLabel("More")
    }

    /// A tapped [n].
    private func open(_ number: Int) {
        guard let ref = store.run?.refs.first(where: { $0.number == number }) else { return }
        SRHaptic.tap()
        router.pushFromHere(ResearchSourceRef(runId: store.id, sourceId: ref.sourceId))
    }

    // MARK: - The page

    @ViewBuilder
    private func content(_ run: ResearchRun) -> some View {
        heading(run)
        controls(run)
        answer(run)
        sure(run)
        if let report = run.report {
            sections(run, report)
            unsettled(run, report)
        }
        news(run)
        adding(run)
        VStack(alignment: .leading, spacing: 0) {
            ResearchDoor(title: "Findings", detail: ResearchWords.count(run.counts?.findings ?? 0, "finding"), icon: "list.bullet",
                         value: ResearchListRef(runId: run.id, what: .findings, canDismiss: run.can?.dismiss ?? true))
            ResearchDoor(title: "Sources", detail: ResearchWords.count(run.counts?.sources ?? 0, "source"), icon: "globe",
                         value: ResearchListRef(runId: run.id, what: .sources))
            ResearchDoor(title: "Connections", detail: "What it is tied to, and why", icon: "point.3.connected.trianglepath.dotted",
                         value: ResearchConnectionsRef(runId: run.id))
        }
        .researchCard()
        watches(run)
        // Things made and Studio each have a file of their own.
        ResearchMadeSection(run: run)
        ResearchStudioSection(run: run)
        ran(run)
    }

    private func heading(_ run: ResearchRun) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(run.topic)
                .font(SR.Text.display())
                .foregroundStyle(SR.ink)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            ResearchNote(text: [ResearchWords.statusWords(run.status), run.sentence, ResearchWords.ago(run.createdAt)]
                .filter { !$0.isEmpty }.joined(separator: " · "))
            if run.live, let now = run.now, !now.isEmpty {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small).tint(SR.accent)
                    ResearchNote(text: now, tone: SR.accentInk)
                }
            }
            if let next = run.nextRoundAt, run.status == "resting" {
                ResearchNote(text: "Looks again \(ResearchWords.dayName(next).inASentence).")
            }
            // A run that read its pages and found no answer says so here too: that is no fault.
            if let error = run.error, !error.isEmpty { ResearchNote(text: error, tone: run.status == "failed" ? SR.error : SR.inkSecondary) }
            ForEach(run.goals, id: \.self) { ResearchNote(text: "Goal: \($0)") }
            if let parent = run.parent {
                NavigationLink(value: ResearchRunRef(id: parent.id)) {
                    Text("Follows on from: \(parent.topic)")
                        .font(SR.Text.secondary())
                        .foregroundStyle(SR.accentInk)
                        .multilineTextAlignment(.leading)
                        .frame(minHeight: SR.tapTarget, alignment: .leading)
                }
                .buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder
    private func controls(_ run: ResearchRun) -> some View {
        if let can = run.can, can.pause || can.resume || can.stop {
            VStack(spacing: 8) {
                if can.pause { SRButton(title: "Pause", disabled: store.busy) { Task { await store.control("pause") } } }
                if can.resume { SRButton(title: "Resume", filled: true, disabled: store.busy) { Task { await store.control("resume") } } }
                if can.stop { SRButton(title: "Stop", disabled: store.busy) { stopping = true } }
            }
        }
    }

    @ViewBuilder
    private func answer(_ run: ResearchRun) -> some View {
        let words = run.report.map { $0.answer.isEmpty ? $0.summary : $0.answer } ?? ""
        if !words.isEmpty {
            SRSectionLabel(text: "Answer").padding(.top, 8)
            ResearchProse(markdown: words, refs: run.refs) { open($0) }
                .researchCard()
            if !run.refs.isEmpty {
                SRChipStrip(chips: run.refs.map { SRChip(id: String($0.number), title: "\($0.number)  \($0.publisher ?? $0.title)") },
                            identifier: "research-cited") { open(Int($0.id) ?? 0) }
                    .padding(.horizontal, -SR.gutter)
            }
        } else if !run.live {
            ResearchNote(text: "Nothing was written up.")
        } else {
            ResearchNote(text: "The answer is written when it has read enough.")
        }
    }

    @ViewBuilder
    private func sure(_ run: ResearchRun) -> some View {
        if !run.standings.isEmpty {
            SRSectionLabel(text: "How sure").padding(.top, 8)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(run.standings) { one in
                    NavigationLink(value: ResearchListRef(runId: run.id, what: .findings, standing: one.id, canDismiss: run.can?.dismiss ?? true)) {
                        SRRow(title: one.label.isEmpty ? ResearchWords.standing(one.id) ?? one.id : one.label,
                              icon: one.id == "agreed" ? "checkmark.circle" : one.id == "single" ? "1.circle" : "exclamationmark.circle") {
                            Text("\(one.n)").font(SR.Text.title()).foregroundStyle(SR.ink)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .combine)
                }
            }
            .researchCard()
        }
    }

    @ViewBuilder
    private func sections(_ run: ResearchRun, _ report: ResearchReport) -> some View {
        ForEach(Array(report.sections.enumerated()), id: \.offset) { _, section in
            SRSectionLabel(text: section.title).padding(.top, 8)
            ResearchProse(markdown: section.markdown, refs: run.refs) { open($0) }
                .researchCard()
        }
        // A table as one entry under another: columns do not fit a phone, and
        // not at all at large text.
        ForEach(Array(report.tables.enumerated()), id: \.offset) { _, table in
            SRSectionLabel(text: table.title).padding(.top, 8)
            VStack(alignment: .leading, spacing: 12) {
                ForEach(Array(table.rows.enumerated()), id: \.offset) { _, row in
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(Array(row.enumerated()), id: \.offset) { column, cell in
                            Text(column < table.columns.count ? "\(table.columns[column]): \(cell)" : cell)
                                .font(column == 0 ? SR.Text.bodyMedium() : SR.Text.body())
                                .foregroundStyle(SR.ink)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .researchCard()
        }
    }

    @ViewBuilder
    private func unsettled(_ run: ResearchRun, _ report: ResearchReport) -> some View {
        if !report.disputes.isEmpty {
            SRSectionLabel(text: "Disputed").padding(.top, 8)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(report.disputes.enumerated()), id: \.offset) { _, dispute in
                    NavigationLink(value: ResearchListRef(runId: run.id, what: .findings, findings: dispute.factIds,
                                                           canDismiss: run.can?.dismiss ?? true)) {
                        SRRow(title: dispute.headline, icon: "arrow.left.arrow.right", tone: SR.warn)
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .combine)
                }
            }
            .researchCard()
        }
        if !report.openQuestions.isEmpty {
            SRSectionLabel(text: "Open questions").padding(.top, 8)
            VStack(alignment: .leading, spacing: 12) {
                ForEach(report.openQuestions, id: \.self) { open in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(open).font(SR.Text.body()).foregroundStyle(SR.ink).fixedSize(horizontal: false, vertical: true)
                        if run.can?.followUp == true {
                            SRButton(title: "Look into this", disabled: store.busy) { followUp(open) }
                                .accessibilityLabel("Look into this: \(open)")
                        }
                    }
                }
            }
            .researchCard()
        }
        if !report.wouldChange.isEmpty {
            SRSectionLabel(text: "What would change the answer").padding(.top, 8)
            VStack(alignment: .leading, spacing: 8) {
                ForEach(report.wouldChange, id: \.self) {
                    Text($0).font(SR.Text.body()).foregroundStyle(SR.ink).fixedSize(horizontal: false, vertical: true)
                }
            }
            .researchCard()
        }
    }

    private func followUp(_ words: String, typed: Bool = false) {
        Task {
            let got = await store.follow(up: words)
            // A question that was refused stays in the box.
            if typed && got.taken { question = "" }
            if let id = got.newRun { router.pushFromHere(ResearchRunRef(id: id)) }
        }
    }

    @ViewBuilder
    private func news(_ run: ResearchRun) -> some View {
        if !store.updates.isEmpty {
            SRSectionLabel(text: "What's new").padding(.top, 8)
            ForEach(ResearchWords.byDay(store.updates)) { day in
                VStack(alignment: .leading, spacing: 10) {
                    Text(day.id).font(SR.Text.label()).foregroundStyle(SR.inkMuted).accessibilityAddTraits(.isHeader)
                    ForEach(day.items) { update in
                        VStack(alignment: .leading, spacing: 2) {
                            if update.isNew { Text("New").font(SR.Text.label()).foregroundStyle(SR.accentInk) }
                            Text(update.headline).font(SR.Text.bodyMedium()).foregroundStyle(SR.ink)
                            if !update.body.isEmpty { ResearchNote(text: update.body) }
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityElement(children: .combine)
                    }
                }
                .researchCard()
            }
        }
    }

    @ViewBuilder
    private func adding(_ run: ResearchRun) -> some View {
        if run.can?.add == true {
            SRSectionLabel(text: "Add a link or a question").padding(.top, 8)
            VStack(alignment: .leading, spacing: 8) {
                TextField("A web address, or a question for the next round", text: $link, axis: .vertical)
                    .lineLimit(1...5)
                    .textInputAutocapitalization(.never)
                    .researchBox()
                    .accessibilityIdentifier("research-add")
                SRButton(title: "Add", disabled: store.busy || link.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) {
                    Task {
                        if await store.add(link) { link = "" }
                    }
                }
            }
            .researchCard()
        }
        if run.can?.followUp == true {
            SRSectionLabel(text: "Follow-up").padding(.top, 8)
            VStack(alignment: .leading, spacing: 8) {
                TextField("Ask something that follows from this", text: $question, axis: .vertical)
                    .lineLimit(1...5)
                    .researchBox()
                    .accessibilityIdentifier("research-follow-up")
                SRButton(title: "Ask", disabled: store.busy || question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) {
                    followUp(question, typed: true)
                }
            }
            .researchCard()
        }
    }

    @ViewBuilder
    private func watches(_ run: ResearchRun) -> some View {
        if !run.watches.isEmpty {
            SRSectionLabel(text: "Watched pages").padding(.top, 8)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(run.watches) { watch in
                    let words = watched(watch)
                    if let sourceId = watch.sourceId {
                        ResearchDoor(title: watch.title, detail: words, icon: "eye", value: ResearchSourceRef(runId: run.id, sourceId: sourceId))
                    } else {
                        SRRow(title: watch.title, subtitle: words, icon: "eye")
                    }
                }
            }
            .researchCard()
        }
    }

    private func watched(_ watch: ResearchWatch) -> String {
        if let error = watch.error { return error }
        if let changed = watch.lastChangedAt { return "Changed \(ResearchWords.ago(changed))" }
        if let looked = watch.lastCheckedAt { return "Looked at \(ResearchWords.ago(looked))" }
        return "Not looked at yet"
    }

    @ViewBuilder
    private func ran(_ run: ResearchRun) -> some View {
        if let ran = run.ran {
            DisclosureGroup(isExpanded: $howItRan) {
                VStack(alignment: .leading, spacing: 8) {
                    ResearchNote(text: [ResearchWords.count(ran.rounds, "round"), ResearchWords.count(ran.documents, "page") + " read",
                                        run.elapsedMs > 0 ? ResearchWords.duration(ms: run.elapsedMs) : ""]
                        .filter { !$0.isEmpty }.joined(separator: " · "))
                    if let used = ran.used {
                        ResearchNote(text: "\(ResearchWords.count(used.paidSearches, "paid search", "paid searches")), \(ResearchWords.count(used.modelCalls, "model call")).")
                    }
                    if let limits = ran.limits {
                        ResearchNote(text: "At most \(limits.paidPerRun) paid searches, \(limits.modelCallsPerRun) model calls, \(limits.maxDocuments) pages and \(limits.maxRounds) rounds.")
                    }
                    ForEach(Array(ran.searches.enumerated()), id: \.offset) { _, search in
                        ResearchNote(text: "Searched: \(search.query)", tone: SR.inkSecondary)
                    }
                    ForEach(Array(ran.steps.enumerated()), id: \.offset) { _, step in
                        ResearchNote(text: step.note, tone: step.status == "failed" ? SR.error : SR.inkSecondary)
                    }
                }
                .padding(.top, 8)
            } label: {
                Text("How it ran").font(SR.Text.title()).foregroundStyle(SR.ink).frame(minHeight: SR.tapTarget)
            }
            .tint(SR.accent)
            .researchCard()
        }
    }
}

private extension String {
    /// A day's name in the middle of a sentence: "today", "on Tuesday".
    var inASentence: String {
        ["Today", "Yesterday", "Tomorrow"].contains(self) ? lowercased() : "on \(self)"
    }
}

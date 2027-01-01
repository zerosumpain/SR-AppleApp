import SwiftUI

// MARK: - Today

/// Three rings in one — Move (read here), Recovery and Readiness (from the
/// phone) — and the line out of them, as on the phone: today's session, the
/// figures /health leads with, then a way to start a question.
struct WatchTodayPage: View {
    @EnvironmentObject private var model: WatchModel
    @EnvironmentObject private var move: WatchMove

    private var snapshot: WatchSnapshot { model.snapshot }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 10) {
                    WatchRings(shares: [(move.reading?.fraction, WatchInk.move), (snapshot.recovery?.fraction, WatchInk.recovery), (snapshot.readiness?.fraction, WatchInk.readiness)])
                        .frame(width: 78, height: 78)
                    VStack(alignment: .leading, spacing: -3) {
                        Text(snapshot.readiness?.display ?? "—")
                            .font(.system(size: 46, weight: .black, design: .rounded)).foregroundStyle(WatchInk.cream)
                        Text(snapshot.readiness?.label ?? "No reading yet")
                            .font(.system(.subheadline, design: .rounded, weight: .heavy)).foregroundStyle(WatchInk.readiness)
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    Spacer(minLength: 0)
                }
                .accessibilityElement(children: .combine)
                WatchLineFall(from: 39, tint: WatchInk.readiness, tall: 18)
                let stops = self.stops
                ForEach(Array(stops.enumerated()), id: \.offset) { i, stop in
                    row(stop, last: i == stops.count - 1, next: i + 1 < stops.count ? stops[i + 1].tint : stop.tint)
                }

                if move.needsPermission {
                    Button("Show my Move ring") {
                        Task { await move.requestPermission() }
                    }
                    .font(WatchInk.mono(12))
                }

                if snapshot.canAsk {
                    // Dictated here, sent to the phone's composer UNSENT: a turn
                    // sent where you cannot watch it go wrong is not sent for you.
                    TextFieldLink(prompt: Text("Ask jkai")) {
                        Label("Ask jkai", systemImage: "sparkle")
                            .font(WatchInk.mono(13))
                    } onSubmit: { question in
                        model.send(.ask(question: question), key: "ask")
                    }
                    .tint(WatchInk.accent)
                    // Answered here, read-only, into the Quick answers thread.
                    TextFieldLink(prompt: Text("Quick answer")) {
                        Label("Quick answer", systemImage: "waveform")
                            .font(WatchInk.mono(13))
                    } onSubmit: { question in
                        model.send(.askAloud(question: question), key: "askAloud")
                    }
                    .tint(WatchInk.accent)
                }

                Text(freshness)
                    .font(WatchInk.mono(11))
                    .foregroundStyle(model.isStale ? WatchInk.warn : WatchInk.creamFaint)
            }
            .padding(.horizontal, 4)
        }
        .navigationTitle("Today")
    }

    private struct Stop {
        let symbol: String
        let tint: Color
        let title: String
        var detail: String?
        var figure: String?
        var unit: String?
        var session: WristSession?
    }

    /// Today's session first: it's the one thing here that can be done.
    private var stops: [Stop] {
        var out: [Stop] = []
        if let plan = snapshot.workouts, plan.isFor(Date()) {
            if let session = plan.sessions.first(where: { $0.id == "today" }) {
                out.append(Stop(symbol: WristSport(coach: session.sport).symbol, tint: WatchInk.warn, title: plan.word, detail: session.summary, session: session))
            } else {
                out.append(Stop(symbol: plan.stop ? "exclamationmark" : "moon.fill", tint: plan.stop ? WatchInk.bad : WatchInk.warn, title: plan.word, detail: "Your coach, today"))
            }
        }
        if let move = move.reading {
            out.append(Stop(symbol: "flame.fill", tint: WatchInk.move, title: "Move", figure: "\(Int(move.value.rounded()))", unit: "of \(Int(move.goal.rounded()))"))
        }
        if let recovery = snapshot.recovery {
            out.append(Stop(symbol: "battery.75percent", tint: WatchInk.recovery, title: recovery.label, figure: recovery.display, unit: recovery.unit))
        }
        let symbols = ["hrv": "waveform.path.ecg", "rhr": "heart.fill", "sleep": "bed.double.fill"]
        for figure in snapshot.figures {
            out.append(Stop(symbol: symbols[figure.key] ?? "circle.fill", tint: WatchInk.accent, title: figure.label, figure: figure.display, unit: figure.unit))
        }
        return out
    }

    @ViewBuilder private func row(_ stop: Stop, last: Bool, next: Color) -> some View {
        let line = WatchLineRow(mark: .symbol(stop.symbol, stop.tint), below: last ? .none : .solid, tintAbove: stop.tint, tintBelow: next, tall: stop.session == nil ? 36 : 46) {
            HStack(spacing: 4) {
                WatchStopWords(title: stop.title, detail: stop.detail, figure: stop.figure, unit: stop.unit, strong: stop.session != nil)
                if stop.session != nil { Image(systemName: "play.fill").font(.footnote.weight(.bold)).foregroundStyle(stop.tint) }
            }
        }
        if let session = stop.session, let plan = snapshot.workouts {
            NavigationLink { WorkoutPlannedPage(session: session, plan: plan) } label: { line.contentShape(Rectangle()) }.buttonStyle(.plain)
        } else {
            line
        }
    }

    private var freshness: String {
        if snapshot.generatedAt == .distantPast { return "Open the iPhone app to connect" }
        return "From iPhone · \(watchAgo(snapshot.generatedAt)) ago"
    }
}

/// Three goals, one inside another.
private struct WatchRings: View {
    let shares: [(share: Double?, tint: Color)]

    var body: some View {
        ZStack {
            ForEach(Array(shares.enumerated()), id: \.offset) { i, ring in
                let inset = 4.5 + CGFloat(i) * 11
                Circle().stroke(ring.tint.opacity(0.2), lineWidth: 9).padding(inset)
                Circle().trim(from: 0, to: max(0, min(1, ring.share ?? 0)))
                    .stroke(ring.tint, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .padding(inset)
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Alerts

/// Today's uncleared alerts. Swipe to mark read or clear; the phone does it.
struct WatchAlertsPage: View {
    @EnvironmentObject private var model: WatchModel

    var body: some View {
        List {
            if model.snapshot.connectionNeedsFixing {
                Label("A connection needs fixing on your iPhone", systemImage: "key.slash")
                    .font(WatchInk.mono(12))
                    .foregroundStyle(WatchInk.bad)
            }
            if model.snapshot.alerts.isEmpty {
                Text("Nothing to report.")
                    .font(WatchInk.mono(13))
                    .foregroundStyle(WatchInk.creamFaint)
            }
            ForEach(model.snapshot.alerts) { alert in
                HStack(alignment: .top, spacing: 6) {
                    Circle().fill(WatchInk.severity(alert.severity)).frame(width: 6, height: 6).padding(.top, 5)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(alert.title)
                            .font(.system(.footnote))
                            .foregroundStyle(WatchInk.cream)
                            .lineLimit(3)
                        Text(watchAgo(alert.createdAt))
                            .font(WatchInk.mono(11))
                            .foregroundStyle(WatchInk.creamFaint)
                    }
                }
                .swipeActions(edge: .trailing) {
                    Button { model.clear(alert) } label: { Label("Clear", systemImage: "xmark") }
                        .tint(WatchInk.creamFaint)
                    Button { model.markRead(alert) } label: { Label("Read", systemImage: "checkmark") }
                        .tint(WatchInk.good)
                }
            }
        }
        .navigationTitle(model.snapshot.unread > 0 ? "Alerts · \(model.snapshot.unread)" : "Alerts")
    }
}

// MARK: - Pinned workflows

/// Up to three workflows the owner pinned on the phone. Each run asks first:
/// a tap on a wrist is too easy to make by accident for a side effect.
struct WatchFlowsPage: View {
    @EnvironmentObject private var model: WatchModel
    @State private var confirming: WatchSnapshot.PinnedFlow?

    var body: some View {
        List(model.snapshot.pinnedFlows) { flow in
            Button {
                confirming = flow
            } label: {
                HStack {
                    Text(flow.title)
                        .font(.system(.footnote))
                        .foregroundStyle(WatchInk.cream)
                        .lineLimit(2)
                    Spacer(minLength: 4)
                    if model.busy.contains("run-\(flow.slug)") {
                        ProgressView()
                    } else {
                        Image(systemName: "play.fill").foregroundStyle(WatchInk.accent)
                    }
                }
            }
            .disabled(model.busy.contains("run-\(flow.slug)"))
        }
        .navigationTitle("Workflows")
        .confirmationDialog(
            confirming.map { "Run \($0.title)?" } ?? "",
            isPresented: Binding(get: { confirming != nil }, set: { if !$0 { confirming = nil } }),
            titleVisibility: .visible
        ) {
            if let flow = confirming {
                Button("Run") { model.send(.runFlow(slug: flow.slug), key: "run-\(flow.slug)") }
            }
            Button("Cancel", role: .cancel) {}
        }
    }
}

// MARK: - Status

/// "An app that switches its own sensor off has to be watchable." The upload
/// queue, the last upload, the motion gate, and Sync now.
struct WatchStatusPage: View {
    @EnvironmentObject private var model: WatchModel

    private var sync: WatchSnapshot.Sync { model.snapshot.sync }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                row("QUEUED", sync.queued == 0 ? "Nothing" : "\(sync.queued)")
                row("LAST UPLOAD", sync.lastUpload.map { "\(watchAgo($0)) ago" } ?? "—")
                row("LOCATION", gateLine)

                Button {
                    model.send(.syncNow, key: "sync")
                } label: {
                    if model.busy.contains("sync") {
                        ProgressView()
                    } else {
                        Label("Sync now", systemImage: "arrow.triangle.2.circlepath")
                    }
                }
                .disabled(model.busy.contains("sync"))
                .padding(.top, 4)
            }
            .padding(.horizontal, 4)
        }
        .navigationTitle("iPhone")
    }

    private var gateLine: String {
        guard let gate = sync.gate else { return "Off" }
        switch gate {
        case "tracking": return "Tracking"
        case "armed": return "Asleep until you move"
        default: return gate.capitalized
        }
    }

    private func row(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label).font(WatchInk.label(10)).foregroundStyle(WatchInk.creamFaint)
            Text(value).font(WatchInk.mono(14)).foregroundStyle(WatchInk.cream)
        }
        .accessibilityElement(children: .combine)
    }
}

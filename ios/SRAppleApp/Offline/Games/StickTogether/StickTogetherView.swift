import SwiftUI

/// Stick Together on one phone: the level, whole, with everybody in it; who
/// is who; and three big buttons.
///
/// The level is one `Canvas` in a `TimelineView` that runs only while a
/// level is being played with the app in front. What it draws comes from
/// `StickTogetherEngine`, which runs the host's world on between views, so
/// this phone's blob answers its buttons at once.
struct StickTogetherView: View {
    let context: OfflineGameContext<StickTogetherRules>
    @StateObject private var engine = StickTogetherEngine()
    @State private var burstToken = 0
    /// The level this phone last got to, offered at the start of the next game.
    @AppStorage("stick-together.level.v1") private var reached = 0
    @Environment(\.scenePhase) private var scenePhase

    private var view: StickTogetherRules.PlayerView { context.view }
    private var plan: StickTogetherLevel { view.world.plan }
    private var isPlaying: Bool { view.phase == .playing }

    var body: some View {
        listening
            .onChange(of: view.phase) { _, new in settled(new) }
            .onChange(of: view.world.level) { _, new in
                if new > 0, view.seat != nil { reached = new }
            }
            .onChange(of: view.world.keyHolder) { old, new in
                if old < 0 && new >= 0 { SRHaptic.select() }
            }
            .onChange(of: view.world.doorOpen) { _, open in
                if open && view.world.steps > 0 { SRHaptic.ok() }
            }
    }

    /// The page, kept up with the host, and the host kept up with it.
    private var listening: some View {
        page
            .onAppear { follow() }
            .onDisappear { engine.touch(0) }
            .onChange(of: view) { _, _ in follow() }
            .onChange(of: context.clock) { _, new in engine.set(clock: new) }
            .onChange(of: scenePhase) { _, new in
                if new != .active { engine.touch(0) }
            }
            .task(id: scenePhase) { await sayStillHere() }
    }

    private var page: some View {
        VStack(spacing: 10) {
            StickTogetherHeader(context: context)
            StickTogetherCrew(view: view, names: names)
            carryOn
            Spacer(minLength: 0)
            stage
            Spacer(minLength: 0)
            controls
        }
        .padding(.horizontal, 10)
        .padding(.top, 6)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .srGround(.warm)
    }

    @ViewBuilder
    private var carryOn: some View {
        if view.seat != nil, isPlaying, view.world.level == 0, view.cleared == 0, view.skipped == 0,
           reached > 0, reached < StickTogetherLevel.all.count {
            Button {
                SRHaptic.tap()
                context.send(.carryOn(level: reached))
            } label: {
                SRButtonLabel(title: "Carry on from level \(reached + 1)", icon: "arrow.right")
            }
            .srButton(.regular)
            .accessibilityIdentifier("stick-together-carry-on")
        }
    }

    /// The players of this match by seat: they were the first in the room
    /// when it started, and nobody who started it gives up their place.
    private var names: [String] {
        view.world.blobs.indices.map { seat in
            context.players.indices.contains(seat) ? context.players[seat].name : "Someone"
        }
    }

    private func follow() {
        engine.hear(view, clock: context.clock, send: context.send)
    }

    /// While the app is in front, a word to the host every second or so. A
    /// phone that stops saying it is taken out of the level until it is back.
    @MainActor
    private func sayStillHere() async {
        guard scenePhase == .active else { return }
        engine.stillHere()
        while !Task.isCancelled {
            try? await Task.sleep(nanoseconds: UInt64(StickTogetherRules.stillHere * 1_000_000_000))
            if Task.isCancelled { return }
            engine.stillHere()
        }
    }

    private func settled(_ phase: StickTogetherRules.Phase) {
        guard phase == .cleared || phase == .finished else { return }
        // All done: the next game starts from the beginning.
        if phase == .finished { reached = 0 }
        SRHaptic.ok()
        burstToken += 1
    }

    // MARK: - The level

    private var stage: some View {
        let shape = RoundedRectangle(cornerRadius: SR.Glass.innerRadius, style: .continuous)
        return StickTogetherStage(engine: engine, plan: plan, me: view.seat, names: names,
                                  running: isPlaying && scenePhase == .active)
            .aspectRatio(CGFloat(StickTogetherLevel.columns) / CGFloat(plan.rows), contentMode: .fit)
            .background(shape.fill(SR.surface))
            .clipShape(shape)
            .overlay { shape.strokeBorder(SR.line, lineWidth: 1) }
            .overlay { endCard }
            .overlay { NearbyPlayBurst(token: burstToken) }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Level \(view.world.level + 1), \(plan.name). \(plan.hint)")
            .accessibilityIdentifier("stick-together-stage")
    }

    @ViewBuilder
    private var endCard: some View {
        switch view.phase {
        case .playing:
            EmptyView()
        case .cleared:
            StickTogetherEndCard(title: "Level cleared!", line: "Everybody made it.")
        case .finished, .over:
            StickTogetherEndCard(title: "That's all of them!", line: "\(view.cleared) of \(StickTogetherLevel.all.count) levels, together.")
        }
    }

    @ViewBuilder
    private var controls: some View {
        if view.seat == nil {
            Text("You're watching this one. You'll be in the next game.")
                .font(SR.Text.secondary())
                .foregroundStyle(SR.inkSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: 60)
        } else {
            StickTogetherPadView(engine: engine)
                .frame(height: 108)
        }
    }
}

// MARK: - The stage

/// The level itself, drawn each frame while it is running.
struct StickTogetherStage: View {
    let engine: StickTogetherEngine
    let plan: StickTogetherLevel
    let me: Int?
    let names: [String]
    let running: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: nil, paused: !running)) { timeline in
            canvas(time: timeline.date.timeIntervalSinceReferenceDate)
        }
    }

    private func canvas(time: Double) -> some View {
        let picture = engine.picture()
        return Canvas { context, size in
            guard let picture, picture.world.level == planIndex else { return }
            let painter = StickTogetherPainter(picture: picture, plan: plan, me: me, names: names, time: time,
                                               unit: size.width / CGFloat(StickTogetherLevel.columns))
            painter.draw(in: &context, size: size)
        }
    }

    /// The level this stage is shaped for. For the instant between a new
    /// level arriving and the engine hearing of it, nothing is drawn.
    private var planIndex: Int {
        StickTogetherLevel.all.firstIndex { $0.name == plan.name } ?? 0
    }
}

struct StickTogetherEndCard: View {
    let title: String
    let line: String

    var body: some View {
        VStack(spacing: 4) {
            Text(title)
                .font(SR.Text.display(24))
                .foregroundStyle(SR.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(line)
                .font(SR.Text.secondary())
                .foregroundStyle(SR.inkSecondary)
                .multilineTextAlignment(.center)
        }
        .padding(SR.cardPadding)
        .srGlassCard(.paper)
        .padding(.horizontal, 24)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - The top

/// Which level, its idea in a line, the time so far, and the way out of a
/// level that has gone wrong.
struct StickTogetherHeader: View {
    let context: OfflineGameContext<StickTogetherRules>

    private var view: StickTogetherRules.PlayerView { context.view }
    private var plan: StickTogetherLevel { view.world.plan }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 10) {
                words
                Spacer(minLength: 6)
                Text(StickTogetherRules.clock(steps: view.before + view.world.steps))
                    .font(SR.Text.mono(14))
                    .foregroundStyle(SR.inkSecondary)
                    .fixedSize()
                if view.seat != nil {
                    StickTogetherStuckMenu(level: view.world.level, canSkip: view.canSkip, vote: { ballot in vote(ballot) })
                        .equatable()
                }
            }
            votes
        }
        .padding(.horizontal, 6)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("LEVEL \(view.world.level + 1) OF \(StickTogetherLevel.all.count)")
                .font(SR.Text.label())
                .foregroundStyle(SR.accent)
                .lineLimit(1)
            Text(plan.name)
                .font(SR.Text.title())
                .foregroundStyle(SR.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(plan.hint)
                .font(SR.Text.secondary())
                .foregroundStyle(SR.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func vote(_ ballot: StickTogetherRules.Ballot?) {
        SRHaptic.tap()
        context.send(.vote(ballot, level: view.world.level))
    }

    // MARK: Votes

    private func count(_ ballot: StickTogetherRules.Ballot) -> Int {
        view.votes.filter { $0 == ballot }.count
    }

    private var mine: StickTogetherRules.Ballot? {
        guard let seat = view.seat, view.votes.indices.contains(seat) else { return nil }
        return view.votes[seat]
    }

    @ViewBuilder
    private var votes: some View {
        if view.phase == .playing {
            if count(.skip) > 0 {
                voteRow(.skip, title: "Skip this level?")
            } else if count(.restart) > 0 {
                voteRow(.restart, title: "Start it again?")
            }
        }
    }

    private func voteRow(_ ballot: StickTogetherRules.Ballot, title: String) -> some View {
        let needed = StickTogetherRules.votesNeeded(view.world.team)
        let agreed = mine == ballot
        return HStack(spacing: 10) {
            Text("\(title) \(count(ballot)) of \(needed)")
                .font(SR.Text.bodyMedium(15))
                .foregroundStyle(SR.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Spacer(minLength: 6)
            if view.seat != nil {
                Button {
                    vote(agreed ? nil : ballot)
                } label: {
                    SRButtonLabel(title: agreed ? "Never mind" : "Yes")
                }
                .srButton(.regular)
            }
        }
    }
}

/// Start again, or skip. Compared by what it offers, so the ten views a
/// second that redraw the page around it leave an open menu alone.
struct StickTogetherStuckMenu: View, Equatable {
    let level: Int
    let canSkip: Bool
    let vote: (StickTogetherRules.Ballot?) -> Void

    static func == (a: StickTogetherStuckMenu, b: StickTogetherStuckMenu) -> Bool {
        a.level == b.level && a.canSkip == b.canSkip
    }

    var body: some View {
        Menu {
            Button("Start this level again") { vote(.restart) }
            if canSkip {
                Button("Skip this level") { vote(.skip) }
            }
        } label: {
            Image(systemName: "arrow.counterclockwise")
                .font(SR.Text.title(17))
                .foregroundStyle(SR.ink)
                .frame(width: SR.tapTarget, height: SR.tapTarget)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("Stuck?")
        .accessibilityIdentifier("stick-together-stuck")
    }
}

// MARK: - Who is who

/// Everybody's colour and name in one row, faded while their phone is quiet.
struct StickTogetherCrew: View {
    let view: StickTogetherRules.PlayerView
    let names: [String]

    var body: some View {
        HStack(spacing: 8) {
            ForEach(view.world.blobs.indices, id: \.self) { seat in
                chip(seat)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 6)
    }

    private func chip(_ seat: Int) -> some View {
        let away = view.world.blobs[seat].away
        let name = names.indices.contains(seat) ? names[seat] : "Someone"
        let shown = seat == view.seat ? "You" : name
        return HStack(spacing: 4) {
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(OfflineSeatColour.of(seat))
                .frame(width: 12, height: 13)
            Text(shown)
                .font(SR.Text.mono(13))
                .foregroundStyle(SR.ink)
                .strikethrough(away)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .opacity(away ? 0.4 : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(away ? "\(shown), away" : shown)
    }
}

// MARK: - The buttons

/// Left, right and jump. The pictures are SwiftUI's; the fingers are read by
/// one UIKit layer over all three, because holding an arrow while tapping
/// jump takes two at once.
struct StickTogetherPadView: View {
    @ObservedObject var engine: StickTogetherEngine

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            ZStack {
                keys(width: width)
                CarSplitTouchPad { points in
                    engine.touch(StickTogetherPad.buttons(at: points.map { Double($0.x) }, width: Double(width)))
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Left, right and jump buttons")
        .accessibilityIdentifier("stick-together-pad")
    }

    private func keys(width: CGFloat) -> some View {
        let gap = CGFloat(StickTogetherPad.gap)
        let arrow = max(0, width * CGFloat(StickTogetherPad.arrowShare) - gap)
        return HStack(spacing: gap) {
            key("arrow.left", lit: engine.buttons & StickTogetherWorld.left != 0)
                .frame(width: arrow)
            key("arrow.right", lit: engine.buttons & StickTogetherWorld.right != 0)
                .frame(width: arrow)
            key("arrow.up", lit: engine.buttons & StickTogetherWorld.jump != 0)
        }
    }

    private func key(_ symbol: String, lit: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return Image(systemName: symbol)
            .font(.system(size: 30, weight: .bold))
            .foregroundStyle(lit ? SR.paper : SR.ink)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(shape.fill(lit ? SR.accentDeep : SR.surface))
            .overlay { shape.strokeBorder(SR.line, lineWidth: 1) }
    }
}

import SwiftUI

// MARK: - What to do

/// The coach's poster for today, the other ways of doing it on a line under it,
/// then everything else a Watch can record. Everybody has the last part.
struct WatchTrainPage: View {
    @EnvironmentObject private var model: WatchModel

    /// Yesterday's plan is no plan: nothing is offered until today's arrives.
    private var plan: WristPlan? { model.snapshot.workouts.flatMap { $0.isFor(Date()) ? $0 : nil } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if let plan { today(plan) }
                Text(plan == nil ? "Record" : "Something else")
                    .font(.system(.footnote, design: .rounded, weight: .bold)).foregroundStyle(WatchInk.creamFaint)
                    .padding(.top, plan == nil ? 0 : 14).padding(.bottom, 6).padding(.leading, 4)
                sports
                NavigationLink { WorkoutSettingsPage() } label: { Label("Voice", systemImage: "speaker.wave.2.fill") }
                    .buttonStyle(WatchBlock(ink: WatchInk.creamSoft, ground: WatchInk.ground, filled: false, tall: 38))
                    .padding(.top, 12)
            }
            .padding(.horizontal, 2)
        }
        .defaultScrollAnchor(WorkoutDemo.name == "train-foot" ? .bottom : .top)
        .navigationTitle("Train")
    }

    @ViewBuilder private func today(_ plan: WristPlan) -> some View {
        let first = plan.sessions.first { $0.id == "today" }
        WatchBill(plan: plan, session: first)
        let others = plan.sessions.filter { $0.id != "today" }
        ForEach(Array(others.enumerated()), id: \.element.id) { i, session in
            NavigationLink { WorkoutPlannedPage(session: session, plan: plan) } label: {
                WatchLineRow(mark: session.sport == "strength" ? .symbol("dumbbell.fill", WatchInk.accent) : .ring(WatchInk.accent),
                             above: .solid, below: i == others.count - 1 ? .none : .solid) {
                    WatchStopWords(title: session.label ?? session.title, detail: session.summary)
                }
            }
            .buttonStyle(.plain)
        }
    }

    private var sports: some View {
        let all = WristSport.allCases
        return Grid(horizontalSpacing: 4, verticalSpacing: 9) {
            ForEach(Array(stride(from: 0, to: all.count, by: 3)), id: \.self) { from in
                GridRow {
                    ForEach(all[from..<min(from + 3, all.count)]) { sport in
                        NavigationLink { WorkoutFreePage(sport: sport, heart: plan?.heart) } label: {
                            VStack(spacing: 3) {
                                Image(systemName: sport.symbol)
                                    .font(.system(size: 20, weight: .bold))
                                    .foregroundStyle(WatchInk.ground)
                                    .frame(width: 42, height: 42)
                                    .background(Circle().fill(WatchInk.accent))
                                Text(sport.short).font(.system(size: 11, weight: .bold, design: .rounded)).foregroundStyle(WatchInk.creamSoft).lineLimit(1).minimumScaleFactor(0.7)
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(sport.name)
                    }
                }
            }
        }
    }
}

/// The coach's word for the day, as big as it goes. Tapped, it's the session.
struct WatchBill: View {
    let plan: WristPlan
    let session: WristSession?

    var body: some View {
        if let session {
            NavigationLink { WorkoutPlannedPage(session: session, plan: plan) } label: { bill(session.summary, goes: true) }.buttonStyle(.plain)
        } else {
            bill(plan.line, goes: false)
        }
    }

    private func bill(_ line: String, goes: Bool) -> some View {
        let poster = WatchPoster(plan.ground)
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Today")
                Spacer()
                if goes { Image(systemName: "arrow.right") }
            }
            .font(.system(.caption, design: .rounded, weight: .bold))
            WatchWord(text: plan.word, size: 56, stacked: false)
            Text(line).font(.system(.footnote, design: .rounded, weight: .bold)).lineLimit(goes ? 1 : 5).minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .foregroundStyle(poster.words)
        .background(RoundedRectangle(cornerRadius: 14).fill(poster.ground))
        .contentShape(Rectangle())
    }
}

extension WristSport {
    /// Under a symbol, where there's no room for the whole of it.
    var short: String {
        switch self {
        case .trailRun: return "Trail"
        case .mtb: return "Mountain"
        case .hiit: return "Intervals"
        case .other: return "Other"
        default: return name
        }
    }
}

extension WristSession {
    /// "40 min · under 148"
    var summary: String {
        var parts = ["\(Int(minutes.rounded())) min"]
        let hard = steps.filter { $0.kind == .work }
        if hard.count > 1, let first = hard.first {
            parts.append("\(hard.count) × \(WorkoutWords.clock(first.seconds))")
        } else if let target = (hard.first ?? steps.first { $0.kind != .warm })?.target {
            parts.append(target)
        }
        if !lifts.isEmpty { parts.append("\(lifts.count) lifts") }
        return parts.joined(separator: " · ")
    }
}

/// Outside or in, where it could be either: it decides the map and how the
/// distance is measured.
private struct WorkoutStartButtons: View {
    let sport: WristSport
    let poster: WatchPoster
    let make: (Bool) -> WorkoutChoice
    @EnvironmentObject private var recorder: WorkoutRecorder

    var body: some View {
        VStack(spacing: 6) {
            Button { recorder.start(make(false)) } label: { Label(sport.canBeIndoors ? "Start outside" : "Start", systemImage: "play.fill") }
                .buttonStyle(WatchBlock(ink: poster.words, ground: poster.ground, tall: 50))
            if sport.canBeIndoors {
                Button(sport.isRide ? "Indoors" : "On a treadmill") { recorder.start(make(true)) }
                    .buttonStyle(WatchBlock(ink: poster.words, ground: poster.ground, filled: false, tall: 38))
            }
        }
    }
}

/// The session as a poster, and under the button the line it will run down.
struct WorkoutPlannedPage: View {
    let session: WristSession
    let plan: WristPlan

    private var poster: WatchPoster { session.id == "today" ? WatchPoster(plan.ground).full : session.sport == "strength" ? .olive : .petrol }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                WatchWord(text: session.id == "today" ? plan.word : session.title, size: 70)
                Text(session.summary).font(.system(.subheadline, design: .rounded, weight: .heavy))
                if let first = session.first { Text(first).font(.system(.footnote, design: .rounded, weight: .bold)) }
                WorkoutStartButtons(sport: WristSport(coach: session.sport), poster: poster) { .planned(session, heart: plan.heart, indoors: $0) }
                    .padding(.vertical, 4)
                Text(session.how).font(.system(.footnote, design: .rounded, weight: .semibold))
                if !rows.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(Array(rows.enumerated()), id: \.offset) { i, row in
                            WatchLineRow(mark: row.hard ? .dot(poster.words) : .ring(poster.words),
                                         above: i == 0 ? .none : .dotted, below: i == rows.count - 1 ? .none : .dotted,
                                         tintAbove: poster.words, tintBelow: poster.words, behind: poster.ground, tall: 38) {
                                WatchStopWords(title: row.title, detail: row.detail, figure: row.figure, ink: poster.words)
                            }
                        }
                    }
                }
            }
            .foregroundStyle(poster.words)
            .padding(.horizontal, 6)
        }
        .defaultScrollAnchor(WorkoutDemo.name == "session-foot" ? .bottom : .top)
        .background(poster.ground.ignoresSafeArea())
    }

    private var rows: [(title: String, detail: String?, figure: String?, hard: Bool)] {
        if !session.lifts.isEmpty {
            return session.lifts.map { lift in
                let parts = lift.split(separator: ",", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
                return (parts.first ?? lift, parts.count > 1 ? parts[1] : nil, nil, false)
            }
        }
        guard session.steps.count > 1 else { return [] }
        return session.steps.map { ($0.name, $0.target, WorkoutWords.clock($0.seconds), $0.kind == .work) }
    }
}

struct WorkoutFreePage: View {
    let sport: WristSport
    let heart: WristPlan.Heart?
    /// None is until it's ended.
    @State private var minutes = 0
    @State private var easy = false

    private static let times = [10, 15, 20, 25, 30, 35, 40, 45, 50, 60, 75, 90, 105, 120, 150, 180, 240]
    private var canBeEasy: Bool { sport.travels && heart?.easy != nil }
    private let poster = WatchPoster.petrol

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                WatchWord(text: sport.short, size: 70, stacked: false)
                WorkoutStartButtons(sport: sport, poster: poster) {
                    .free(sport, indoors: $0, minutes: minutes > 0 ? Double(minutes) : nil, easy: easy && canBeEasy, heart: heart)
                }
                Picker("Tell me after", selection: $minutes) {
                    Text("No time set").tag(0)
                    ForEach(Self.times, id: \.self) { Text(WorkoutWords.spell(Double($0) * 60)).tag($0) }
                }
                .pickerStyle(.navigationLink)
                if canBeEasy, let top = heart?.easy?.last {
                    Toggle(isOn: $easy) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Keep it easy")
                            Text("Under \(Int(top)) bpm").font(.system(.caption2, design: .rounded, weight: .medium)).opacity(0.75)
                        }
                    }
                }
            }
            .font(.system(.body, design: .rounded, weight: .bold))
            .foregroundStyle(poster.words)
            .padding(.horizontal, 6)
        }
        .background(poster.ground.ignoresSafeArea())
    }
}

struct WorkoutSettingsPage: View {
    @AppStorage(WorkoutSetting.voice) private var voice = VoiceFrom.auto.rawValue
    @AppStorage(WorkoutSetting.corrections) private var corrections = true
    @AppStorage(WorkoutSetting.splits) private var splits = true

    var body: some View {
        List {
            Section {
                Picker("Speak from", selection: $voice) {
                    ForEach(VoiceFrom.allCases) { Text($0.name).tag($0.rawValue) }
                }
                Button("Try it") { WatchVoice.shared.say("This is how you’ll hear me. Slow down a little.") }
            } footer: {
                Text("Automatic speaks through your iPhone over whatever is playing there, and from your Watch when nothing is.")
            }
            Section {
                Toggle("Slow down, speed up", isOn: $corrections)
                Toggle("Each kilometre", isOn: $splits)
            }
        }
        .navigationTitle("Voice")
    }
}

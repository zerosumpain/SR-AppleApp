import SwiftUI

// MARK: - What to do

/// The coach's session first, its other ways of doing today, then everything
/// else a Watch can record. Everybody has the last part.
struct WatchTrainPage: View {
    @EnvironmentObject private var model: WatchModel

    /// Yesterday's plan is no plan: nothing is offered until today's arrives.
    private var plan: WristPlan? { model.snapshot.workouts.flatMap { $0.isFor(Date()) ? $0 : nil } }

    var body: some View {
        List {
            if let plan {
                Section {
                    if plan.stop || plan.sessions.isEmpty {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(plan.word).font(WatchInk.figure(17)).foregroundStyle(plan.stop ? WatchInk.bad : WatchInk.cream)
                            Text(plan.line).font(WatchInk.mono(13)).foregroundStyle(WatchInk.creamSoft)
                        }
                        .listRowBackground(Color.clear)
                    }
                    ForEach(plan.sessions) { session in
                        NavigationLink {
                            WorkoutPlannedPage(session: session, heart: plan.heart)
                        } label: {
                            WorkoutRow(symbol: WristSport(coach: session.sport).symbol, title: session.title, line: session.summary,
                                       tint: session.id == plan.sessions.first?.id ? WatchInk.accent : WatchInk.creamSoft)
                        }
                    }
                } header: { Text("Today’s plan") }
            }
            Section {
                ForEach(WristSport.allCases) { sport in
                    NavigationLink {
                        WorkoutFreePage(sport: sport, heart: plan?.heart)
                    } label: {
                        WorkoutRow(symbol: sport.symbol, title: sport.name, line: nil, tint: WatchInk.creamSoft)
                    }
                }
            } header: { Text(plan == nil ? "Record" : "Something else") }
            NavigationLink { WorkoutSettingsPage() } label: {
                WorkoutRow(symbol: "speaker.wave.2.fill", title: "Voice", line: nil, tint: WatchInk.creamSoft)
            }
        }
        .navigationTitle("Train")
    }
}

extension WristSession {
    /// "40 min · under 148"
    var summary: String {
        var parts = ["\(Int(minutes.rounded())) min"]
        let hard = steps.filter { $0.kind == .work }
        if hard.count > 1, let first = hard.first {
            parts.append("\(hard.count) × \(WorkoutWords.clock(first.seconds))")
        } else if let band = steps.first(where: { $0.bpm != nil && $0.kind != .warm })?.bpm {
            parts.append(hard.isEmpty ? "under \(Int(band[1]))" : "\(Int(band[0]))–\(Int(band[1])) bpm")
        } else if let pace = hard.first?.pace ?? steps.first?.pace {
            parts.append("\(WorkoutWords.pace(pace[0]))–\(WorkoutWords.pace(pace[1])) /km")
        }
        if !lifts.isEmpty { parts.append("\(lifts.count) lifts") }
        return parts.joined(separator: " · ")
    }
}

private struct WorkoutRow: View {
    let symbol: String
    let title: String
    let line: String?
    let tint: Color

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: symbol).font(.body.weight(.semibold)).foregroundStyle(tint).frame(width: 24)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(.body, design: .rounded, weight: .semibold)).foregroundStyle(WatchInk.cream).lineLimit(2)
                if let line { Text(line).font(WatchInk.mono(12)).foregroundStyle(WatchInk.creamFaint).lineLimit(2) }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Outside or in, where it could be either: it decides the map and how the
/// distance is measured.
private struct WorkoutStartButtons: View {
    let sport: WristSport
    let make: (Bool) -> WorkoutChoice
    @EnvironmentObject private var recorder: WorkoutRecorder

    var body: some View {
        VStack(spacing: 6) {
            Button { recorder.start(make(false)) } label: {
                Label(sport.canBeIndoors ? "Start outside" : "Start", systemImage: "play.fill").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(WatchInk.accent)
            .foregroundStyle(WatchInk.ground)
            if sport.canBeIndoors {
                Button { recorder.start(make(true)) } label: {
                    Text(sport.isRide ? "Start indoors" : "Start on a treadmill").frame(maxWidth: .infinity)
                }
            }
        }
        .font(.system(.body, design: .rounded, weight: .semibold))
    }
}

struct WorkoutPlannedPage: View {
    let session: WristSession
    let heart: WristPlan.Heart

    private var sport: WristSport { WristSport(coach: session.sport) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text(session.title).font(.system(.title3, design: .rounded, weight: .heavy)).foregroundStyle(WatchInk.cream)
                Text(session.summary).font(WatchInk.mono(13)).foregroundStyle(WatchInk.accent)
                if let first = session.first {
                    Text(first).font(WatchInk.mono(13)).foregroundStyle(WatchInk.warn)
                }
                WorkoutStartButtons(sport: sport) { .planned(session, heart: heart, indoors: $0) }
                Text(session.how).font(WatchInk.mono(13)).foregroundStyle(WatchInk.creamSoft)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4)
        }
        .background(WatchInk.ground)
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

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text(sport.name).font(.system(.title3, design: .rounded, weight: .heavy)).foregroundStyle(WatchInk.cream)
                WorkoutStartButtons(sport: sport) {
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
                            Text("Under \(Int(top)) bpm").font(WatchInk.mono(12)).foregroundStyle(WatchInk.creamFaint)
                        }
                    }
                }
            }
            .padding(.horizontal, 4)
        }
        .background(WatchInk.ground)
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

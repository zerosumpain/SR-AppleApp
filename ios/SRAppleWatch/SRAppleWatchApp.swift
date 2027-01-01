import SwiftUI
import UserNotifications
import WatchKit

/// The Watch app: a glance, a few verbs, and a workout recorder. See docs/WATCH.md.
///
/// Areas, side by side: Today, Train, a spoken note, then the alerts and the pinned
/// workflows when this person has them, then the phone's sync status. Across is
/// always another area, and up and down always more of this one. Every
/// number comes from the iPhone's last snapshot, except the Move ring, which is
/// read here, and a workout's, which are measured here. A workout has the screen
/// to itself until it is over.
@main
struct SRAppleWatchApp: App {
    @StateObject private var model = WatchModel.shared
    @StateObject private var move = WatchMove()
    @StateObject private var recorder = WorkoutRecorder.shared
    @StateObject private var notes = WatchNotes.shared
    @WKApplicationDelegateAdaptor(WatchDelegate.self) private var delegate

    init() {
        WatchModel.shared.start()
        #if DEBUG
        WorkoutDemo.begin()
        #endif
        UNUserNotificationCenter.current().delegate = WatchNotices.shared
    }

    var body: some Scene {
        WindowGroup {
            WatchRoot()
                .environmentObject(model)
                .environmentObject(move)
                .environmentObject(recorder)
                .environmentObject(notes)
        }
    }
}

final class WatchDelegate: NSObject, WKApplicationDelegate {
    /// Opened again by watchOS with a workout still going: carry on with it.
    func handleActiveWorkoutRecovery() {
        Task { @MainActor in WorkoutRecorder.shared.recover() }
    }
}

/// Approve, pressed on the wrist, on a notification the iPhone passed on.
///
/// It is the one button that opens an app (`AlertActions.approve`), and from a
/// wrist the app that opens is this one. The site takes that yes only with a
/// signature Face ID opened on the iPhone, so nothing has been approved, and
/// this says so. Every other button goes to the phone and never comes here.
final class WatchNotices: NSObject, UNUserNotificationCenterDelegate {
    static let shared = WatchNotices()

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler done: @escaping () -> Void) {
        if response.actionIdentifier == "sr.gate.approve" {
            Task { @MainActor in
                WatchModel.shared.toast = WatchReply(ok: false, text: "Not approved yet. Do it on your iPhone, where Face ID can check it is you.")
            }
        }
        done()
    }
}

struct WatchRoot: View {
    @EnvironmentObject private var model: WatchModel
    @EnvironmentObject private var move: WatchMove
    @EnvironmentObject private var recorder: WorkoutRecorder
    @EnvironmentObject private var notes: WatchNotes
    @State private var page = WatchRoot.opensOn
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            if recorder.isOn {
                WorkoutScreen()
            } else if notes.isOn {
                WatchNoteScreen()
            } else if ["session", "session-foot", "free", "voice"].contains(WorkoutDemo.name ?? "") {
                NavigationStack { demoPage }
            } else {
                pages
            }
        }
        .tint(WatchInk.accent)
        // A new palette from the phone: every page redrawn in it, including
        // the parts whose own inputs did not change.
        .id(model.snapshot.palette ?? .daylight)
        .overlay(alignment: .bottom) {
            if let toast = model.toast {
                Text(toast.text)
                    .font(WatchInk.mono(12))
                    .foregroundStyle(WatchInk.ground)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(toast.ok ? WatchInk.cream : WatchInk.bad, in: Capsule())
                    .padding(.bottom, 4)
                    .transition(.opacity)
                    .task(id: toast.text) {
                        // Long enough to read.
                        let words = toast.text.split(separator: " ").count
                        try? await Task.sleep(for: .seconds(min(12, max(2.5, Double(words) / 3))))
                        withAnimation { model.toast = nil }
                    }
            }
        }
        .task { move.start() }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            move.start()
            if model.isStale { model.requestRefresh() }
        }
    }

    private static var opensOn: WatchArea { WorkoutDemo.name?.split(separator: "-").first.flatMap { WatchArea(rawValue: String($0)) } ?? .today }

    private var areas: [WatchArea] {
        let snapshot = model.snapshot
        return WatchArea.allCases.filter {
            switch $0 {
            case .today, .train, .status: return true
            case .note: return snapshot.notesWaiting != nil
            case .alerts: return snapshot.showsAlerts
            case .flows: return !snapshot.pinnedFlows.isEmpty
            }
        }
    }

    private var pages: some View {
        NavigationStack {
            VStack(spacing: 0) {
                TabView(selection: $page) {
                    ForEach(areas) { area in
                        Group {
                            switch area {
                            case .today: WatchTodayPage()
                            case .train: WatchTrainPage()
                            case .note: WatchNotePage()
                            case .alerts: WatchAlertsPage()
                            case .flows: WatchFlowsPage()
                            case .status: WatchStatusPage()
                            }
                        }
                        .tag(area)
                    }
                }
                // Its own dots are laid over the words; the line below isn't.
                .tabViewStyle(.page(indexDisplayMode: .never))
                WatchAreas(areas: areas, page: $page)
            }
            .ignoresSafeArea(.container, edges: .bottom)
            .background(WatchInk.ground)
            .navigationTitle(page == .alerts && model.snapshot.unread > 0 ? "Alerts · \(model.snapshot.unread)" : page.title)
            .navigationBarTitleDisplayMode(.inline)
        }
        // The area he was on can go: a workflow unpinned, another person's phone.
        .onChange(of: areas) { _, areas in if !areas.contains(page) { page = .today } }
    }

    @ViewBuilder private var demoPage: some View {
        if let plan = model.snapshot.workouts, let first = plan.sessions.first {
            switch WorkoutDemo.name {
            case "session", "session-foot": WorkoutPlannedPage(session: first, plan: plan)
            case "free": WorkoutFreePage(sport: .ride, heart: plan.heart)
            default: WorkoutSettingsPage()
            }
        }
    }
}

enum WatchArea: String, CaseIterable, Identifiable {
    case today, train, note, alerts, flows, status

    var id: Self { self }

    var title: String {
        switch self {
        case .today: return "Today"
        case .train: return "Train"
        case .note: return "Note"
        case .alerts: return "Alerts"
        case .flows: return "Workflows"
        case .status: return "iPhone"
        }
    }

    var symbol: String {
        switch self {
        case .today: return "sun.max.fill"
        case .train: return "figure.run"
        case .note: return "mic.fill"
        case .alerts: return "bell.fill"
        case .flows: return "play.fill"
        case .status: return "iphone"
        }
    }
}

/// The phone's line lying along the foot of the screen, a stop for each area:
/// where he is, and that there is more to either side. A tap goes straight there.
private struct WatchAreas: View {
    let areas: [WatchArea]
    @Binding var page: WatchArea

    var body: some View {
        HStack(spacing: 0) {
            ForEach(areas) { area in
                let here = area == page
                Image(systemName: area.symbol)
                    .font(.system(size: here ? 12 : 10, weight: .bold))
                    .foregroundStyle(here ? WatchInk.ground : WatchInk.creamSoft)
                    .frame(width: here ? 24 : 20, height: here ? 24 : 20)
                    .background(Circle().fill(here ? WatchInk.accent : WatchInk.ground))
                    .frame(width: 26, height: 30)
                    .contentShape(Rectangle())
                    .onTapGesture { withAnimation(.snappy) { page = area } }
                if area != areas.last {
                    Capsule().fill(WatchInk.accent.opacity(0.45)).frame(maxWidth: 14).frame(height: 3.5)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .animation(.snappy, value: page)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Area")
        .accessibilityValue(page.title)
        .accessibilityAdjustableAction { direction in
            guard let i = areas.firstIndex(of: page) else { return }
            page = areas[max(0, min(areas.count - 1, i + (direction == .increment ? 1 : -1)))]
        }
    }
}

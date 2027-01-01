import SwiftUI
import UserNotifications
import WatchKit

/// The Watch app: a glance, a few verbs, and a workout recorder. See docs/WATCH.md.
///
/// Pages, top to bottom, by the crown: Today, Train, then the alerts and the pinned
/// workflows when this person has them, then the phone's sync status. Every
/// number comes from the iPhone's last snapshot, except the Move ring, which is
/// read here, and a workout's, which are measured here. A workout has the screen
/// to itself until it is over.
@main
struct SRAppleWatchApp: App {
    @StateObject private var model = WatchModel.shared
    @StateObject private var move = WatchMove()
    @StateObject private var recorder = WorkoutRecorder.shared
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
    @State private var page = WatchRoot.opensOn
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            if recorder.isOn {
                WorkoutScreen()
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
                        // Long enough to read: a quick answer is a few sentences.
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

    private enum Page: Hashable { case today, train, alerts, flows, status }

    private static var opensOn: Page { WorkoutDemo.name?.hasPrefix("train") == true ? .train : .today }

    private var pages: some View {
        NavigationStack {
            TabView(selection: $page) {
                WatchTodayPage().tag(Page.today)
                WatchTrainPage().tag(Page.train)
                if model.snapshot.showsAlerts { WatchAlertsPage().tag(Page.alerts) }
                if !model.snapshot.pinnedFlows.isEmpty { WatchFlowsPage().tag(Page.flows) }
                WatchStatusPage().tag(Page.status)
            }
            .tabViewStyle(.verticalPage)
            .background(WatchInk.ground)
        }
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

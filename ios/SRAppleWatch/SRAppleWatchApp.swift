import SwiftUI
import UserNotifications

/// The Watch app: a glance and a few verbs. See docs/WATCH.md.
///
/// Pages, top to bottom, by the crown: Today, then the alerts and the pinned
/// workflows when this person has them, then the phone's sync status. Every
/// number comes from the iPhone's last snapshot, except the Move ring, which is
/// read here.
@main
struct SRAppleWatchApp: App {
    @StateObject private var model = WatchModel.shared
    @StateObject private var move = WatchMove()

    init() {
        WatchModel.shared.start()
        UNUserNotificationCenter.current().delegate = WatchNotices.shared
    }

    var body: some Scene {
        WindowGroup {
            WatchRoot()
                .environmentObject(model)
                .environmentObject(move)
        }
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
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        NavigationStack {
            TabView {
                WatchTodayPage()
                if model.snapshot.showsAlerts { WatchAlertsPage() }
                if !model.snapshot.pinnedFlows.isEmpty { WatchFlowsPage() }
                WatchStatusPage()
            }
            .tabViewStyle(.verticalPage)
            .background(WatchInk.ground)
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
}

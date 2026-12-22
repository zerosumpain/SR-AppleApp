import CoreLocation
import SwiftUI
import UIKit

// What part of the day it is for Daylight, and when a phone may be repainted
// for it.
//
// New colours mean new screens (`SRPaletteStore.epoch`), and a new screen has
// forgotten what was typed in it and the game that was half played. So the
// hour is read in two places and nowhere else: when the app starts, and when
// it comes back to the front having been left at rest. Never on a timer: a
// page that turned to dusk in somebody's hand would be the app changing its
// mind while they used it. Left open all afternoon, it stays as it was, and
// catches up the next time it is opened.

enum SRDayClock {
    /// Where the sun is now, over the phone's last known place.
    static func phase(at date: Date = Date()) -> SRDayPhase {
        #if DEBUG
        // The pictures CI takes are of one hour, whatever time it runs.
        if SRDemo.isShowcase {
            let args = ProcessInfo.processInfo.arguments
            guard let at = args.firstIndex(of: "-SRPhase"), at + 1 < args.count else { return .dusk }
            return SRDayPhase(rawValue: args[at + 1]) ?? .dusk
        }
        #endif
        return SRDayPhase.at(date, place)
    }

    /// Read from a throwaway manager: no permission asked for, no GPS switched
    /// on. A phone that has never shared where it is gets the middle of
    /// England's sun. An old fix will do: the sun is not in a hurry.
    private static var place: SRSun.Place {
        guard !SRDemo.isOn, let fix = CLLocationManager().location?.coordinate, CLLocationCoordinate2DIsValid(fix) else { return .middle }
        return SRSun.Place(latitude: fix.latitude, longitude: fix.longitude)
    }

    /// When the app went to the back; nil when it has not been to the front.
    @MainActor private static var left: Date?

    @MainActor static func wentAway() { left = Date() }

    /// Back at the front: catch up with the sun, if nothing would be lost. Only
    /// from a page nobody was in the middle of (`Router.atRest`), and only after
    /// a couple of minutes away, so a glance at another app and back never
    /// comes back to a different room. Otherwise it waits for the next time.
    @MainActor static func cameBack(_ router: Router) {
        if let left, Date().timeIntervalSince(left) < 120 { return }
        guard router.atRest else { return }
        SRPaletteStore.shared.turn(to: phase())
    }
}

extension Router {
    /// Every tab on its first page, and no sheet of ours over them.
    var onFirstPages: Bool {
        sheet == nil && [today, chat, health, family, games, news, flows].allSatisfy(\.isEmpty)
    }

    /// And nothing else over them, nothing being typed and nothing being
    /// recorded: every screen could be built again and nobody would know.
    @MainActor var atRest: Bool {
        guard onFirstPages, !CaptureRecorder.shared.recording else { return false }
        return UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows).allSatisfy {
            $0.rootViewController?.presentedViewController == nil && !$0.srIsTyping
        }
    }
}

extension View {
    /// Daylight keeps up with the sun from here (`SRDayClock`): once, at the root.
    func srKeepsTime(_ router: Router) -> some View {
        self
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in SRDayClock.wentAway() }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in SRDayClock.cameBack(router) }
    }
}

private extension UIView {
    /// Whether a field in here has the keyboard.
    var srIsTyping: Bool {
        (isFirstResponder && self is UITextInput) || subviews.contains(where: \.srIsTyping)
    }
}

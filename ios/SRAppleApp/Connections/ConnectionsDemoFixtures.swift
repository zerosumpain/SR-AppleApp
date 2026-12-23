import Foundation

// MARK: - Demo connections
//
// `-SRDemo` answers `/api/native/connections` with ONE lapsed Gmail — the case
// the whole feature exists for — so the CI screenshots show the banner on every
// tab, and with `-SRDemoKeys` a calendar password as well. Synthetic: the
// repository is public.

extension SRDemoFixtures {

    static func demoConnectionItem(_ clock: DemoClock) -> String {
        """
        {"id": "gmail:2", "label": "Gmail", "group": "Google", "status": "auth_expired",
         "detail": "Google stopped accepting the site's sign-in, so mail steps are paused.",
         "fixHint": "Sign in to Google again from the site. It takes about a minute.",
         "fixUrl": "https://strangeramblings.com/admin/connections",
         "since": \(s(clock.iso(minutesAgo: 60 * 26))),
         "fix": {"web": {"url": "https://strangeramblings.com/api/gmail/connect", "label": "Sign in to Google"},
                 "note": "Sign in with the same address. It takes about a minute."}}
        """
    }

    static let demoCalendarId = "integration:apple-calendar:3"

    /// `-SRDemoKeys`: as SR-Main sends it (`fixFor`).
    static func demoCalendarItem(_ clock: DemoClock) -> String {
        """
        {"id": "\(demoCalendarId)", "label": "Apple Calendar", "group": "Integrations", "status": "auth_expired",
         "detail": "Apple turned down the password the site reads your calendars with.",
         "fixHint": null, "fixUrl": "https://strangeramblings.com/admin/connections",
         "since": \(s(clock.iso(minutesAgo: 95))),
         "fix": {"form": {"id": "\(demoCalendarId)", "connection": "\(demoCalendarId)",
           "title": "New Apple Calendar password",
           "why": "Apple has stopped accepting the password the site reads your calendars with. That happens to every one of these when your Apple password changes.",
           "where": "caldav.icloud.com",
           "fields": [
             {"name": "password", "label": "App-specific password", "secret": true, "hint": "Sixteen letters in four groups. Not your normal Apple password."},
             {"name": "username", "label": "Apple ID", "secret": false, "hint": "Leave empty to keep the one it uses now.", "optional": true}
           ],
           "note": "Make a new one on Apple’s site under Sign-In and Security. It is tried with Apple before it is saved.",
           "link": "https://support.apple.com/en-us/102654"}}}
        """
    }

    /// None at all for the App Store screenshots (`-SRStoreShots`): the
    /// banner would sit across every shot.
    private static func demoConnections(_ clock: DemoClock) -> [String] {
        if SRDemo.isStoreShots { return [] }
        let calendar = SRDemo.isKeysShot && !SRDemoSession.shared.isRepaired(demoCalendarId)
        return (calendar ? [demoCalendarItem(clock)] : []) + [demoConnectionItem(clock)]
    }

    static func connectionsFeed(_ clock: DemoClock) -> String {
        """
        {"needsAttention": [\(demoConnections(clock).joined(separator: ", "))], "checkedAt": \(s(clock.iso(minutesAgo: 2)))}
        """
    }

    /// The `connections` block on `/api/native/today`.
    static func todayConnections(_ clock: DemoClock) -> String {
        let items = demoConnections(clock)
        return """
        {"needsAttention": \(items.count), "items": [\(items.joined(separator: ", "))]}
        """
    }
}

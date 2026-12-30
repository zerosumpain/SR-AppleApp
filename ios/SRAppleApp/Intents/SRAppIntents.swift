import AppIntents
import Foundation

/// Siri, Shortcuts and the Action button.
///
/// These are the capability a web page cannot have at all: the phone answering
/// a question about you without being opened, and a sentence you say becoming a
/// thread. They live in the app target: they need the app's own client and
/// stores, and an intent there needs no profile of its own. (The widgets, Live
/// Activities and the share extension are targets of their own, with profiles
/// CI mints — the bat phone and capture intents are compiled into the widget
/// extension too, with no-op performs, for their buttons.)

/// What an intent says when it belongs to a feature this person was not given.
///
/// App Shortcuts are declared statically — the phrases are compiled into the
/// app and cannot be withdrawn per person on every iOS this runs on — so the
/// gate is here, at `perform()`: a phrase for something hidden answers
/// politely and opens nothing.
struct AccessRefusal: Error, CustomLocalizedStringResourceConvertible {
    let localizedStringResource: LocalizedStringResource
    static let unavailable = AccessRefusal(localizedStringResource: "That isn't available on this iPhone.")
}

/// "Open research": the app, on Research.
struct OpenResearchIntent: AppIntent {
    static var title: LocalizedStringResource = "Open research"
    static var description = IntentDescription("Open your research, to ask something or read what was found.")
    static var openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        guard AccessStore.shared.research else { throw AccessRefusal.unavailable }
        AppDelegate.pending.research = ResearchLink()
        NotificationCenter.default.post(name: PendingEntry.changed, object: nil)
        return .result()
    }
}

/// "How am I doing?"
struct HealthTodayIntent: AppIntent {
    static var title: LocalizedStringResource = "Health today"
    static var description = IntentDescription(
        "Today's readiness, recovery, HRV, resting heart rate and sleep, read out."
    )

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        // The site's /health figures are the owner's.
        guard AccessStore.shared.current.owner else { throw AccessRefusal.unavailable }
        guard SiteClient.shared.isPaired else {
            return .result(dialog: IntentDialog(
                LocalizedStringResource(stringLiteral: "Connect this iPhone to Strange Ramblings first.")
            ))
        }
        let summary: HealthSummary = try await SiteClient.shared.send("api/native/health/summary")

        var parts: [String] = []
        if let readiness = summary.readiness {
            parts.append("Readiness \(Int(readiness.score.rounded())), \(readiness.label).")
        }
        // Spoken, so the unit is said rather than printed: "fifty two ms" is
        // not a sentence anybody says.
        for figure in summary.figures {
            switch figure.key {
            case "recovery": parts.append("Recovery \(figure.display) percent.")
            case "hrv": parts.append("HRV \(figure.display) milliseconds.")
            case "rhr": parts.append("Resting heart rate \(figure.display).")
            case "sleep": parts.append("Slept \(figure.display).")
            default: break
            }
        }
        if summary.isMock { parts.append("These are demonstration figures, not measurements.") }

        let sentence = parts.isEmpty ? "No health figures yet." : parts.joined(separator: " ")
        return .result(dialog: IntentDialog(LocalizedStringResource(stringLiteral: sentence)))
    }
}

/// "Ask jkai ‹something›" — opens the app on chat with the question waiting.
///
/// It deliberately does NOT send. A turn sent with no transcript in front of
/// you is a turn you cannot see go wrong, and chat here can open gates the
/// phone is unable to answer. The question lands in the composer and a thumb
/// sends it. The one exception is `QuickAnswerIntent`: unlocked only, and
/// read-only on the server (every gate auto-denied), so there is nothing in
/// it to go wrong out of sight.
struct AskJkaiIntent: AppIntent {
    static var title: LocalizedStringResource = "Ask jkai"
    static var description = IntentDescription("Open jkai with a question ready to send.")
    static var openAppWhenRun: Bool = true

    @Parameter(title: "Question", requestValueDialog: "What would you like to ask?")
    var question: String

    @MainActor
    func perform() async throws -> some IntentResult {
        // Without chat there is no tab to open and no composer to fill.
        // `openAppWhenRun` has already brought the app forward; it stays on
        // Today.
        guard AccessStore.shared.allows(.chat) else {
            AppDelegate.pending.tab = .today
            throw AccessRefusal.unavailable
        }
        AppDelegate.pending.question = question
        AppDelegate.pending.tab = .chat
        return .result()
    }
}

/// "Sync my health" — push whatever is queued, now.
struct SyncNowIntent: AppIntent {
    static var title: LocalizedStringResource = "Sync now"
    static var description = IntentDescription("Upload anything this phone has collected and not yet sent.")

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        AppDelegate.pending.sync = true
        AppDelegate.pending.tab = .today
        return .result(dialog: IntentDialog(
            LocalizedStringResource(stringLiteral: "Syncing in the background.")
        ))
    }
}

/// The phrases Siri listens for, and the tiles the Shortcuts app offers.
struct SRShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: NewCaptureIntent(),
            phrases: [
                "New capture in \(.applicationName)",
                "Start a capture in \(.applicationName)",
                "Capture this in \(.applicationName)",
            ],
            shortTitle: "New capture",
            systemImageName: "waveform.badge.mic"
        )
        AppShortcut(
            intent: HealthTodayIntent(),
            phrases: [
                "How am I doing in \(.applicationName)",
                "My health in \(.applicationName)",
            ],
            shortTitle: "Health today",
            systemImageName: "heart.text.square"
        )
        AppShortcut(
            intent: AskJkaiIntent(),
            phrases: [
                "Ask \(.applicationName)",
                "Ask jkai in \(.applicationName)",
            ],
            shortTitle: "Ask jkai",
            systemImageName: "bubble.left.and.text.bubble.right"
        )
        AppShortcut(
            intent: QuickAnswerIntent(),
            phrases: [
                "Quick answer from \(.applicationName)",
                "Ask \(.applicationName) for a quick answer",
            ],
            shortTitle: "Quick answer",
            systemImageName: "waveform.and.mic"
        )
        AppShortcut(
            intent: SyncNowIntent(),
            phrases: ["Sync \(.applicationName)"],
            shortTitle: "Sync now",
            systemImageName: "arrow.triangle.2.circlepath"
        )
        AppShortcut(
            intent: UploadToDriveIntent(),
            phrases: [
                "Upload to Drive in \(.applicationName)",
                "Save to my \(.applicationName) Drive",
            ],
            shortTitle: "Upload to Drive",
            systemImageName: "arrow.up.doc"
        )
        AppShortcut(
            intent: OpenDriveIntent(),
            phrases: [
                "Open Drive in \(.applicationName)",
                "Open my \(.applicationName) Drive",
            ],
            shortTitle: "Open Drive",
            systemImageName: "externaldrive"
        )
        AppShortcut(
            intent: OpenResearchIntent(),
            phrases: [
                "Open research in \(.applicationName)",
                "Open my \(.applicationName) research",
            ],
            shortTitle: "Open research",
            systemImageName: "doc.text.magnifyingglass"
        )
    }
}

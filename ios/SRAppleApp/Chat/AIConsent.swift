import SwiftUI

/// Permission to send what somebody writes to outside AI companies (App Store
/// guideline 5.1.2(i): say where personal data goes, third-party AI included,
/// and ask first).
///
/// jkai runs on John's server, but the models that write its answers are other
/// companies'. So the first time a person opens a jkai thread or Captures, the
/// app says who gets what and waits for a yes. Nothing goes to jkai without
/// one: the screens are not built (`AIConsentGate`), and the calls refuse
/// (`ChatStore.send`, `QuickAnswerRunner`, `CaptureStore.drain`).
///
/// The yes is this phone's, for whoever is signed in: signing out, deleting
/// the account, and entering or leaving the review demo all ask again.
/// Settings → AI and your data takes it back.
///
/// Changing WHO gets the data: edit `providers`, raise `version` so everybody
/// is asked again, and change /privacy on the site to match.
@MainActor
final class AIConsent: ObservableObject {
    static let shared = AIConsent()

    struct Provider: Equatable, Identifiable {
        let name: String
        let role: String
        var id: String { name }
    }

    nonisolated static let providers = [
        Provider(name: "OpenRouter", role: "passes it to the company whose model is answering"),
        Provider(name: "OpenAI", role: "answers with its own models"),
        Provider(name: "OpenCode", role: "passes it to the company whose model is answering"),
        Provider(name: "ElevenLabs", role: "makes the audio when you ask for some"),
    ]
    nonisolated static let version = 1
    nonisolated static let key = "ai-consent.version"
    nonisolated static let refusal = "Open Chat in SR first and say whether jkai may use outside AI companies."

    @Published private(set) var granted: Bool
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        granted = defaults.integer(forKey: Self.key) >= Self.version
    }

    /// The screenshot harness has nobody to ask. The review demo does ask, so
    /// that a reviewer sees it.
    var allowed: Bool { granted || SRDemo.isShowcase }

    func allow() {
        defaults.set(Self.version, forKey: Self.key)
        granted = true
    }

    func withdraw() {
        defaults.removeObject(forKey: Self.key)
        granted = false
    }
}

/// What it guards is not built until the answer is yes, so nothing on it can
/// send first. A question handed in by Siri waits in the router meanwhile.
struct AIConsentGate<Content: View>: View {
    @ObservedObject private var consent = AIConsent.shared
    @ViewBuilder let content: () -> Content

    var body: some View {
        if consent.allowed { content() } else { AIConsentAsk() }
    }
}

/// The question itself.
struct AIConsentAsk: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Can jkai use outside AI companies?")
                    .font(SR.Text.title(24))
                    .foregroundStyle(SR.ink)
                    .accessibilityAddTraits(.isHeader)
                AIConsentFacts()
            }
            .padding(SR.gutter)
        }
        .srGround(.quiet)
        // Both answers stay in view, whatever the text size.
        .safeAreaInset(edge: .bottom, spacing: 0) {
            HStack(spacing: 12) {
                Button { dismiss() } label: {
                    SRButtonLabel(title: "Not now", fill: true)
                }
                .srButton(.regular)
                .accessibilityIdentifier("ai-consent-decline")
                Button {
                    SRHaptic.ok()
                    AIConsent.shared.allow()
                } label: {
                    SRButtonLabel(title: "Allow", icon: "checkmark", fill: true)
                }
                .srButton(.prominent)
                .accessibilityIdentifier("ai-consent-allow")
            }
            .padding(.horizontal, SR.gutter)
            .padding(.vertical, 12)
            .background(SR.paper)
        }
        .navigationTitle("AI and your data")
        .navigationBarTitleDisplayMode(.inline)
        // A container, or its id replaces the two buttons' own.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("ai-consent")
    }
}

/// Who gets what, said the same way in the question and in Settings.
struct AIConsentFacts: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            paragraph("What is sent", "What you write or say to jkai, the photos and files you attach, your captures, and whatever jkai looks up to answer you. That can include your health figures, calendar, places, family messages and other family details.")
            VStack(alignment: .leading, spacing: 6) {
                heading("Who it goes to")
                Text("John's server first, then one or more of these companies:")
                    .font(SR.Text.body())
                    .foregroundStyle(SR.inkSecondary)
                ForEach(AIConsent.providers) { provider in
                    (Text(provider.name).bold() + Text(", which \(provider.role)."))
                        .font(SR.Text.body())
                        .foregroundStyle(SR.inkSecondary)
                }
            }
            paragraph("Why", "Only to answer you and do what you ask. It isn't used for advertising.")
            paragraph("Your choice", "The rest of the app works without it. You can change your mind in Settings, under AI and your data.")
            Link("Privacy policy", destination: SiteClient.shared.webURL("privacy"))
                .font(SR.Text.body())
                .foregroundStyle(SR.accent)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func heading(_ text: String) -> some View {
        Text(text).font(SR.Text.title(16)).foregroundStyle(SR.ink).accessibilityAddTraits(.isHeader)
    }

    private func paragraph(_ title: String, _ words: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            heading(title)
            Text(words).font(SR.Text.body()).foregroundStyle(SR.inkSecondary)
        }
    }
}

/// Settings → AI and your data.
struct AIConsentSettingsScreen: View {
    @ObservedObject private var consent = AIConsent.shared

    var body: some View {
        List {
            Section {
                Toggle("Let jkai use outside AI companies", isOn: Binding(
                    get: { consent.granted },
                    set: { $0 ? consent.allow() : consent.withdraw() }
                ))
                .srGlassRow()
                .accessibilityIdentifier("ai-consent-toggle")
            } footer: {
                Text("Off means this phone sends nothing more to jkai. What was already sent is not recalled.")
            }
            Section { AIConsentFacts().padding(.vertical, 6).srGlassRow() }
        }
        .listStyle(.insetGrouped)
        .srPaper()
        .navigationTitle("AI and your data")
        .navigationBarTitleDisplayMode(.inline)
    }
}

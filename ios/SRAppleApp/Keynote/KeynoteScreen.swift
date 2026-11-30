import SwiftUI
import UIKit

/// Keynote mode (John, 2026-11-30: "control the view of an active keynote as
/// well as present the slide notes to the screen … full screen simple and
/// bold … black screen white writing … only two buttons, forward and
/// backward").
///
/// It drives whatever keynote is being given in Casebook: the presenter view
/// on the laptop is the talk's one truth (Casebook `server/live.ts`), and this
/// screen only sends Next and Back, as Casebook's web remote does, then shows
/// where the talk really went. No list to pick from: open the presenter view
/// and this follows it. The site relays it (`/api/native/keynote`), owner only.
struct KeynoteRef: Hashable {}

@MainActor
final class KeynoteStore: ObservableObject {
    /// nil until the first answer.
    @Published private(set) var talk: KeynoteTalk?
    @Published private(set) var problem: String?
    private var loop: Task<Void, Never>?

    func start() {
        guard loop == nil else { return }
        loop = Task { [weak self] in await self?.run() }
    }

    func stop() {
        loop?.cancel()
        loop = nil
    }

    /// Long-polls: with a talk on, the site holds the request until it moves
    /// (or ~12 s); with none, it answers at once and this asks again shortly.
    private func run() async {
        while !Task.isCancelled {
            do {
                let since = talk.flatMap { $0.live ? "?since=\($0.seq)" : nil } ?? ""
                let next: KeynoteTalk = try await SiteClient.shared.send("api/native/keynote\(since)", timeout: 30)
                if Task.isCancelled { return }
                talk = next
                problem = nil
                if !next.live { try? await Task.sleep(nanoseconds: 3_000_000_000) }
            } catch {
                if Task.isCancelled { return }
                problem = (error as? LocalizedError)?.errorDescription ?? "Can't reach the talk. Trying again."
                try? await Task.sleep(nanoseconds: 2_000_000_000)
            }
        }
    }

    /// Next or Back. The poll above shows where the talk went.
    func press(next: Bool) async {
        guard let t = talk, t.live else { return }
        let body = try? JSONSerialization.data(withJSONObject: ["slug": t.slug, "deck": t.deck, "cmd": next ? "next" : "back"])
        do {
            _ = try await SiteClient.shared.post("api/native/keynote", body: body ?? Data())
        } catch {
            problem = (error as? LocalizedError)?.errorDescription ?? "That press didn't reach the talk."
        }
    }
}

struct KeynoteScreen: View {
    @StateObject private var store = KeynoteStore()
    @Environment(\.dismiss) private var dismiss
    @State private var presses = 0

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 0) {
                header
                content
                if store.talk?.live == true { buttons }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 12)
        }
        .foregroundStyle(.white)
        .preferredColorScheme(.dark)
        .toolbar(.hidden, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .sensoryFeedback(.impact(weight: .heavy), trigger: presses)
        .onAppear {
            store.start()
            // The screen stays on for the length of the talk.
            UIApplication.shared.isIdleTimerDisabled = true
        }
        .onDisappear {
            store.stop()
            // Back to whatever KeepAwake holds for its own jobs.
            UIApplication.shared.isIdleTimerDisabled = KeepAwake.shared.holding
        }
        .accessibilityIdentifier("keynote-screen")
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 16) {
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 18, weight: .bold))
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Close keynote mode")
            if let t = store.talk, t.live {
                Text(KeynoteWords.place(t).uppercased())
                    .font(SR.mono(15))
                    .foregroundStyle(.white.opacity(0.65))
                Spacer(minLength: 8)
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    Text(KeynoteWords.clock(t, now: ctx.date))
                        .font(SR.mono(15))
                        .foregroundStyle(.white.opacity(0.65))
                }
            } else {
                Spacer()
            }
        }
        .frame(height: 52)
    }

    @ViewBuilder private var content: some View {
        if let t = store.talk, t.live {
            ScrollView {
                let shown = KeynoteWords.body(t)
                VStack(alignment: .leading, spacing: 24) {
                    Text(shown.text)
                        .font(SR.bodyBold(KeynoteWords.noteSize(shown.text)))
                        .lineSpacing(6)
                        .foregroundStyle(.white.opacity(shown.isNotes ? 1 : 0.6))
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if !t.cues.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(t.cues, id: \.self) { cue in
                                Text("• " + cue).font(SR.bodyMedium(24))
                            }
                        }
                        .accessibilityLabel("From practice: " + t.cues.joined(separator: ". "))
                    }
                }
                .padding(.vertical, 20)
                .id(t.seq)
            }
            .frame(maxHeight: .infinity)
        } else {
            VStack(spacing: 14) {
                Spacer()
                if store.talk == nil && store.problem == nil {
                    ProgressView().tint(.white)
                } else if store.talk != nil {
                    Text("No talk running.").font(SR.bodyBold(32))
                    Text("Open the presenter view for your keynote in Casebook. This screen follows it.")
                        .font(SR.body(20))
                        .foregroundStyle(.white.opacity(0.65))
                        .multilineTextAlignment(.center)
                }
                if let problem = store.problem {
                    Text(problem).font(SR.body(18)).foregroundStyle(.white.opacity(0.65)).multilineTextAlignment(.center)
                }
                Spacer()
            }
            .frame(maxWidth: .infinity)
        }
    }

    private var buttons: some View {
        let t = store.talk
        return HStack(spacing: 12) {
            pad("Back", symbol: "arrow.left", filled: false, enabled: t?.canBack == true) { await store.press(next: false) }
                .accessibilityIdentifier("keynote-back")
            pad("Next", symbol: "arrow.right", filled: true, enabled: t?.canNext == true) { await store.press(next: true) }
                .accessibilityIdentifier("keynote-next")
        }
        .frame(height: 132)
        .overlay(alignment: .top) {
            if let problem = store.problem {
                Text(problem).font(SR.body(14)).foregroundStyle(.white.opacity(0.65)).offset(y: -28)
            }
        }
    }

    private func pad(_ title: String, symbol: String, filled: Bool, enabled: Bool, _ action: @escaping () async -> Void) -> some View {
        Button {
            presses += 1
            Task { await action() }
        } label: {
            VStack(spacing: 8) {
                Image(systemName: symbol).font(.system(size: 34, weight: .bold))
                Text(title).font(SR.bodyBold(24))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .foregroundStyle(filled ? Color.black : Color.white)
            .background(filled ? Color.white : Color.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.3)
    }
}

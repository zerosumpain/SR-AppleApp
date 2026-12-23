import SwiftUI

/// One daydream note, as a stop on Insights: the title (a link to the note on
/// the site), the body, and the three answers. Every control is its own plain
/// button, so a thumbs-up does not also open the note.
struct NoticedNoteRow: View {
    let note: DaydreamNote
    @ObservedObject private var feedback = NoticedFeedback.shared
    @Environment(\.openURL) private var openURL
    @Environment(\.srPoster) private var poster
    @State private var expanded = false

    var body: some View {
        SRLineRow(mark: .symbol(note.channel.icon, .daydream), tint: SR.Hue.daydream.onPage, alignment: .top) {
            words
        }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button {
                SRHaptic.tap()
                openURL(link)
            } label: {
                Text(note.title)
                    .font(SRType.rounded(17, .bold, .headline))
                    .foregroundStyle(SR.ink)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens the note on the website")
            .accessibilityIdentifier("noticed-title")

            Text([note.outcome.label, shortAgo(note.createdAt)].filter { !$0.isEmpty }.joined(separator: ", "))
                .font(SR.Text.secondary(14))
                .foregroundStyle(SR.inkMuted)

            if !note.body.isEmpty {
                Text(note.body)
                    .font(SR.Text.secondary(14))
                    .foregroundStyle(SR.inkSecondary)
                    .lineSpacing(2)
                    .lineLimit(expanded ? nil : 3)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        withAnimation(.easeInOut(duration: 0.2)) { expanded.toggle() }
                    }
                    .accessibilityAddTraits(.isButton)
                    .accessibilityHint(expanded ? "Shows less" : "Shows all of it")
            }

            actions
        }
        .padding(.top, 4)
        .padding(.bottom, 10)
    }

    // MARK: - Parts

    private var actions: some View {
        let current = feedback.verdict(for: note)
        return HStack(spacing: 6) {
            if current == .never {
                Image(systemName: "nosign")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(SR.inkMuted)
                Text("Won't show this kind again")
                    .font(SR.Text.mono())
                    .foregroundStyle(SR.inkMuted)
            } else {
                verdictButton(.useful, icon: "hand.thumbsup", label: "Useful", id: "noticed-useful", current: current)
                verdictButton(.notUseful, icon: "hand.thumbsdown", label: "Not useful", id: "noticed-not-useful", current: current)
                Menu {
                    Button(role: .destructive) {
                        send(.never)
                    } label: {
                        Label("Never show this kind", systemImage: "nosign")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(SR.inkMuted)
                        .frame(width: 40, height: 34)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("More")
                .accessibilityIdentifier("noticed-more")
            }
            Spacer(minLength: 4)
            if feedback.didFail(note) {
                Text("Not saved. Try again.")
                    .font(SR.Text.mono())
                    .foregroundStyle(poster?.drawn(SR.error) ?? SR.error)
            } else if let status = statusLine(current) {
                Text(status)
                    .font(SR.Text.mono())
                    .foregroundStyle(SR.inkMuted)
            }
        }
    }

    private func verdictButton(_ verdict: DaydreamVerdict, icon: String, label: String, id: String,
                               current: DaydreamVerdict?) -> some View {
        let on = current == verdict
        return Button {
            send(verdict)
        } label: {
            Image(systemName: on ? "\(icon).fill" : icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(on ? own : SR.inkMuted)
                .frame(width: 40, height: 34)
                .background(on ? own.opacity(0.14) : Color.clear, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(on ? AccessibilityTraits.isSelected : [])
        .accessibilityIdentifier(id)
    }

    private var own: Color { poster?.mark ?? SR.Hue.daydream.onPage }

    private func statusLine(_ verdict: DaydreamVerdict?) -> String? {
        switch verdict {
        case .useful: return "Useful"
        case .notUseful: return "Noted"
        case .never, .none: return nil
        }
    }

    private func send(_ verdict: DaydreamVerdict) {
        SRHaptic.tap()
        let note = self.note
        Task { await feedback.record(verdict, for: note) }
    }

    /// The note on the site. A path goes through the paired origin, as every
    /// other site link does; an absolute https address is taken as sent.
    private var link: URL {
        if note.url.hasPrefix("https://"), let absolute = URL(string: note.url) { return absolute }
        return SiteClient.shared.webURL(note.url)
    }
}

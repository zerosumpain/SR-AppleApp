import SwiftUI

/// A thing jkai wants to do, laid out in full, waiting on a yes or a no.
///
/// Used in the thread it stopped and in Waiting on you, so the same question
/// always looks the same. Approve asks for Face ID, every time; Reject needs
/// nothing, because stopping something is always safe.
struct ApprovalCard: View {
    let gate: ApprovalGate
    let answering: Bool
    /// Why the last try did not go through, under the buttons.
    var trouble: String? = nil
    let answer: (_ yes: Bool) -> Void
    @ObservedObject private var presence = Presence.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(gate.title)
                .font(SR.Text.display(20))
                .foregroundStyle(SR.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)

            if !gate.rows.isEmpty { ApprovalRows(rows: gate.rows) }
            if let note = gate.note {
                Text(note)
                    .font(SR.Text.secondary())
                    .foregroundStyle(SR.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            SRFlowLayout(spacing: 10) {
                Button {
                    SRHaptic.tap()
                    answer(true)
                } label: {
                    SRAnswer(title: "Approve", icon: "faceid", ink: SR.paper, fill: SR.accent)
                }
                .accessibilityHint("Asks for Face ID")
                .accessibilityIdentifier("approval-approve")

                Button {
                    SRHaptic.select()
                    answer(false)
                } label: {
                    SRAnswer(title: "Reject", ink: SR.error, fill: SR.paper)
                }
                .accessibilityIdentifier("approval-reject")
            }
            .buttonStyle(SRPressStyle())
            .disabled(answering)
            .opacity(answering ? 0.45 : 1)

            if let line = trouble ?? standing {
                Text(line)
                    .font(SR.Text.secondary())
                    .foregroundStyle(trouble == nil ? SR.inkMuted : SR.error)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .srGlassCard(.paper)
        .overlay(
            RoundedRectangle(cornerRadius: SR.Glass.radius, style: .continuous)
                .strokeBorder(SR.accent.opacity(0.55), lineWidth: 1)
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("approval-card")
    }

    /// Said before he tries, when this iPhone could not approve it.
    private var standing: String? {
        switch presence.standing {
        case .pairAgain, .noPasscode: return presence.standing.sentence
        case .unknown, .ready: return nil
        }
    }
}

/// Everything that is being said yes to, a labelled line each. Waiting on you
/// lays a build or an idea out the same way.
struct ApprovalRows: View {
    let rows: [ApprovalGate.Row]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                if index > 0 { Rectangle().fill(SR.ink.opacity(0.1)).frame(height: 1) }
                ApprovalRow(row: row)
            }
        }
    }
}

/// One fact on the card. Short ones sit beside their label; the rest go under
/// it, at full width, and a very long one opens on a tap rather than pushing
/// the buttons off the screen.
private struct ApprovalRow: View {
    let row: ApprovalGate.Row
    @State private var open = false
    private static let shown = 12

    var body: some View {
        Group {
            if row.isLong {
                VStack(alignment: .leading, spacing: 4) {
                    label
                    // Cut only where there is a way to see the rest.
                    value.lineLimit(open || !clipped ? nil : Self.shown)
                    if clipped {
                        Button { withAnimation(.snappy) { open.toggle() } } label: {
                            Text(open ? "Show less" : "Show all of it")
                                .font(SR.Text.label(13))
                                .foregroundStyle(SR.accentInk)
                                .frame(minHeight: SR.tapTarget, alignment: .leading)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 14) {
                    label
                    Spacer(minLength: 0)
                    value.multilineTextAlignment(.trailing)
                }
            }
        }
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: clipped ? .contain : .combine)
    }

    private var label: some View {
        Text(row.label)
            .font(SR.Text.label(13))
            .foregroundStyle(SR.inkMuted)
    }

    private var value: some View {
        Text(verbatim: row.value)
            .font(SR.Text.body(15))
            .foregroundStyle(SR.ink)
            .fixedSize(horizontal: false, vertical: true)
            .textSelection(.enabled)
    }

    /// About twelve lines of a phone's width.
    private var clipped: Bool {
        row.value.count > 520 || row.value.components(separatedBy: "\n").count > Self.shown
    }
}

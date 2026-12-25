import SwiftUI

// MARK: - The gates the phone answers
//
// A turn can stop and ask for a plan approval, an answer to a question, or a
// yes to something it wants to do (`Approval.swift`). All three used to show
// "Needs the website". They are answered here, through the same
// `PATCH /api/workflows/orchestrator/chat` the web uses (`plan_ack`,
// `clarify_ack`, `confirm_ack`).
//
// A `confirm` sends, deletes, unlocks or spends, and stayed on the desk until
// 2026-12 because an app that could approve one was one stolen phone from
// running anything. Now that yes needs Face ID and the site checks it
// (`Site/Presence.swift`), so a phone without its owner still cannot.
//
// The stream is still dropped the moment a gate opens — that is what lets the
// site's WhatsApp escalation fire if nobody answers (see `ChatStore.handle`).
// Answering picks the same job back up from its last event.

/// A plan, waiting on a yes.
struct PlanCard: View {
    let plan: PlanGate
    let answering: Bool
    let answer: (_ decision: String, _ adjustment: String?) -> Void
    @State private var adjusting = false
    @State private var adjustment = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SRLabel(text: "Plan")
            if let summary = plan.summary, !summary.isEmpty {
                Text(summary)
                    .font(SR.Text.bodyMedium(15))
                    .foregroundStyle(SR.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(plan.steps.enumerated()), id: \.element.id) { index, step in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text("\(index + 1)")
                            .font(SR.Text.mono())
                            .foregroundStyle(SR.accent)
                            .frame(minWidth: 16, alignment: .trailing)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(step.title)
                                .font(SR.Text.body(15))
                                .foregroundStyle(SR.ink)
                            if !step.detail.isEmpty {
                                Text(step.detail)
                                    .font(SR.Text.secondary())
                                    .foregroundStyle(SR.inkMuted)
                                    .lineLimit(3)
                            }
                        }
                    }
                }
            }
            if !plan.files.isEmpty {
                Text(plan.files.prefix(6).joined(separator: "\n") + (plan.files.count > 6 ? "\n+\(plan.files.count - 6) more" : ""))
                    .font(SR.Text.mono())
                    .foregroundStyle(SR.inkMuted)
            }

            SRFlowLayout(spacing: 10) {
                Button {
                    SRHaptic.ok()
                    answer("approved", nil)
                } label: {
                    SRAnswer(title: "Approve", icon: "checkmark", ink: SR.paper, fill: SR.accent)
                }

                Menu {
                    Button { adjusting = true } label: { Label("Suggest a change", systemImage: "pencil") }
                    Button(role: .destructive) { answer("rejected", nil) } label: { Label("Reject", systemImage: "xmark") }
                } label: {
                    SRAnswer(title: "Other", icon: "ellipsis", fill: SR.paper)
                }
            }
            .buttonStyle(SRPressStyle())
            .opacity(answering ? 0.45 : 1)
            .disabled(answering)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .srGlassCard(.paper)
        .overlay(
            RoundedRectangle(cornerRadius: SR.Glass.radius, style: .continuous)
                .strokeBorder(SR.accent.opacity(0.55), lineWidth: 1)
        )
        .alert("Suggest a change", isPresented: $adjusting) {
            TextField("What should be different?", text: $adjustment)
            Button("Cancel", role: .cancel) { adjustment = "" }
            Button("Send") {
                let text = adjustment.trimmingCharacters(in: .whitespacesAndNewlines)
                adjustment = ""
                if !text.isEmpty { answer("adjusted", text) }
            }
        }
    }
}

/// Questions back from jkai, answered in place: its options as buttons, the one
/// it would pick first, and always room for something else. A single question
/// is answered by the press; several are answered together.
struct ClarifyCard: View {
    let gate: ClarifyGate
    let answering: Bool
    let answer: ([String: String]) -> Void
    @State private var picked: [String: Picked] = [:]

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            SRLabel(text: gate.questions.count == 1 ? "Your call" : "\(gate.questions.count) questions")
            ForEach(gate.questions) { ask($0) }
            if showsSend {
                Button {
                    SRHaptic.ok()
                    send()
                } label: {
                    SRAnswer(title: "Send", icon: "arrow.up", ink: SR.paper, fill: SR.accent)
                }
                .buttonStyle(SRPressStyle())
                .disabled(answering || !complete)
                .opacity(answering || !complete ? 0.45 : 1)
                .accessibilityIdentifier("clarify-send")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .srGlassCard(.paper)
        .overlay(
            RoundedRectangle(cornerRadius: SR.Glass.radius, style: .continuous)
                .strokeBorder(SR.accent.opacity(0.55), lineWidth: 1)
        )
    }

    private func ask(_ question: ClarifyGate.Question) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(question.text)
                .font(SR.Text.title(16))
                .foregroundStyle(SR.ink)
                .fixedSize(horizontal: false, vertical: true)
            if question.multiple {
                Text("Choose as many as you like.")
                    .font(SR.Text.secondary())
                    .foregroundStyle(SR.inkMuted)
            }
            ForEach(question.options, id: \.label) { option(of: question, $0) }
            TextField(question.options.isEmpty ? "Your answer" : "Something else", text: own(question), axis: .vertical)
                .font(SR.Text.body())
                .foregroundStyle(SR.ink)
                .lineLimit(1...4)
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(SR.ink.opacity(0.05)))
                .disabled(answering)
                .accessibilityIdentifier("clarify-own-\(question.id)")
        }
    }

    private func option(of question: ClarifyGate.Question, _ option: ClarifyGate.Option) -> some View {
        let on = picked[question.id]?.labels.contains(option.label) ?? false
        return Button {
            SRHaptic.select()
            picked[question.id, default: Picked()].press(option.label, multiple: question.multiple)
            if gate.answersOnPress { send() }
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(option.label)
                        .font(SR.Text.title(15))
                        .foregroundStyle(SR.ink)
                        .multilineTextAlignment(.leading)
                    if option.recommended {
                        Text("Recommended")
                            .font(SR.Text.label())
                            .foregroundStyle(SR.accent)
                            .fixedSize()
                    }
                    Spacer(minLength: 0)
                    if question.multiple {
                        Image(systemName: on ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(on ? SR.accent : SR.inkMuted)
                            .accessibilityHidden(true)
                    }
                }
                if let detail = option.detail, !detail.isEmpty {
                    Text(detail)
                        .font(SR.Text.secondary())
                        .foregroundStyle(SR.inkSecondary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .frame(maxWidth: .infinity, minHeight: SR.tapTarget, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(SR.surface))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(on ? SR.accent : SR.line, lineWidth: on ? 2 : 1))
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(SRPressStyle())
        .disabled(answering)
        .opacity(answering ? 0.45 : 1)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("clarify-option")
    }

    /// With one question, Send is only for words typed: a press has gone already.
    private var showsSend: Bool {
        !gate.answersOnPress || !(picked[gate.questions[0].id]?.own ?? "").isEmpty
    }

    private var complete: Bool {
        gate.questions.allSatisfy { !(picked[$0.id]?.answer ?? "").isEmpty }
    }

    private func send() {
        guard complete, !answering else { return }
        answer(Dictionary(uniqueKeysWithValues: gate.questions.map { ($0.id, picked[$0.id]?.answer ?? "") }))
    }

    private func own(_ question: ClarifyGate.Question) -> Binding<String> {
        Binding(
            get: { picked[question.id]?.own ?? "" },
            set: { picked[question.id, default: Picked()].type($0, multiple: question.multiple) }
        )
    }
}

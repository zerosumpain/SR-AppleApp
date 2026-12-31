import SwiftUI

/// The tile menu (§9.5), from a long press or a bubble on the map: what it
/// is, one sentence, and at most three keys — help it, clear it away, and
/// More, which unfolds who is here, what they want and the land value.
struct InspectorSheet: View {
    @ObservedObject var store: HometownsStore
    let card: HometownsInspect
    let openBuild: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var more = false
    @State private var detent: PresentationDetent = .medium

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SR.cardGap) {
                header
                if let sentence {
                    Text(sentence)
                        .font(SR.Text.bodyMedium(17))
                        .foregroundStyle(SR.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                keys
                if more { details }
            }
            .padding(.horizontal, SR.gutter)
            .padding(.top, 24)
            .padding(.bottom, 12)
        }
        .srGround(.warm)
        .presentationDetents([.medium, .large], selection: $detent)
        .presentationDragIndicator(.visible)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("hometowns-inspector")
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            badge
            Text(card.title)
                .font(SR.Text.display(22))
                .foregroundStyle(SR.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(SR.Text.title(16))
                    .foregroundStyle(SR.inkMuted)
                    .frame(minWidth: SR.tapTarget, minHeight: SR.tapTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(SRPressStyle())
            .accessibilityLabel("Close")
        }
    }

    /// A bubble's title already says it all.
    private var sentence: String? {
        if card.kind == "want" { return hasPlan ? "Here is a good place to start." : nil }
        return card.sentence
    }

    private var hasPlan: Bool { !(card.growPlan ?? []).isEmpty }
    private var hasDetails: Bool { card.who != nil || card.mood != nil || !card.wants.isEmpty || card.landValue != nil }

    @ViewBuilder
    private var keys: some View {
        if let plan = card.growPlan, !plan.isEmpty {
            key(card.kind == "want" ? "Find a spot" : "Help it grow", "wand.and.stars", id: "grow") { show(plan) }
                .srButton(.prominent)
        } else if card.kind == "land" || card.kind == "want" {
            key("Build", "hammer.fill", id: "build") {
                openBuild()
                dismiss()
            }
            .srButton(.prominent)
        }
        if let plan = card.clearPlan {
            key("Clear it away", "xmark.bin.fill", id: "clear") { show(plan) }
                .srButton(.regular)
        }
        if hasDetails, card.kind != "want" {
            key(more ? "Less" : "More about this", more ? "chevron.up" : "chevron.down", id: "more") {
                withAnimation(.snappy) {
                    more.toggle()
                    if more { detent = .large }
                }
            }
            .srButton(.regular)
        }
    }

    private func key(_ title: String, _ icon: String, id: String, action: @escaping () -> Void) -> some View {
        Button {
            SRHaptic.tap()
            action()
        } label: {
            HometownsBigLabel(title: title, icon: icon, fill: true)
        }
        .accessibilityIdentifier("hometowns-inspect-\(id)")
    }

    /// Onto the map as a plan: nothing happens until the mayor says so there.
    private func show(_ plan: [Any]) {
        store.dropGhost(plan)
        dismiss()
    }

    @ViewBuilder
    private var details: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let who = card.who { fact(who, "person.2.fill") }
            if let mood = card.mood { fact(mood, "face.smiling") }
            ForEach(card.wants, id: \.self) { fact($0, "bubble.left.fill") }
        }
        if let value = card.landValue { landValue(value) }
    }

    private func fact(_ text: String, _ icon: String) -> some View {
        Label(text, systemImage: icon)
            .font(SR.Text.secondary())
            .foregroundStyle(SR.ink)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// The zone this is, from the page's title ("Homes, level 2"), or nil.
    private var zone: String? {
        guard card.kind == "zone" else { return nil }
        return HometownsCatalogue.zones.map(\.id).first { card.title.lowercased().hasPrefix($0) }
    }

    private var badge: some View {
        let icon: String
        switch card.kind {
        case "zone": icon = HometownsZoneStyle.icon(zone ?? "homes")
        case "road", "rail": icon = "road.lanes"
        case "want": icon = "bubble.left.fill"
        case "land", "locked": icon = "leaf.fill"
        default: icon = "building.2.fill"
        }
        return Image(systemName: icon)
            .font(SR.Text.title(20))
            .foregroundStyle(Color.white)
            .frame(width: 48, height: 48)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(zone.map(HometownsZoneStyle.colour) ?? SR.accent))
            .accessibilityHidden(true)
    }

    private func landValue(_ value: Double) -> some View {
        VStack(alignment: .leading, spacing: SR.cardGap) {
            SRSectionLabel(text: store.level == .kid ? "Why the land costs this" : "Land value",
                           trailing: HometownsNumber.group(HometownsNumber.round(value)))
            VStack(spacing: 0) {
                ForEach(Array(card.landTerms.enumerated()), id: \.offset) { index, term in
                    if index > 0 { Divider().overlay(SR.divider) }
                    HStack {
                        Image(systemName: term.1 >= 0 ? "arrow.up" : "arrow.down")
                            .foregroundStyle(term.1 >= 0 ? SR.good : SR.warn)
                            .accessibilityHidden(true)
                        Text(term.0)
                            .font(SR.Text.secondary())
                            .foregroundStyle(SR.ink)
                        Spacer(minLength: 8)
                        if store.level == .adult {
                            Text(HometownsNumber.signed(term.1))
                                .font(SR.Text.mono())
                                .foregroundStyle(SR.inkSecondary)
                        }
                    }
                    .frame(minHeight: 36)
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.horizontal, SR.cardPadding)
            .padding(.vertical, 4)
            .srGlassCard(.paper)
        }
    }
}

import SwiftUI

// A bill, as posted on a wall: one flat colour from edge to edge, and one thing
// said on it as big as it goes. The coach and the goals are made of them, as
// they are on the website, where they came from the poster studio.
//
// They are the same in every look. The rest of Health is a line to be read
// down; this is the part of it that tells you what to do, and it should not be
// possible to take one for the other.

struct BillInk: Equatable {
    let poster: SRPoster

    init(_ poster: SRPoster) { self.poster = poster }

    var ground: Color { SRRGB.color(poster.ground) }
    var words: Color { SRRGB.color(poster.words) }
    var quiet: Color { SRRGB.color(poster.quiet) }
}

private struct BillInkKey: EnvironmentKey { static let defaultValue = BillInk(.cream) }
private struct CoachCardsKey: EnvironmentKey { static let defaultValue: [String: CoachCard] = [:] }

extension EnvironmentValues {
    /// The colours of the bill this is on.
    var bill: BillInk {
        get { self[BillInkKey.self] }
        set { self[BillInkKey.self] = newValue }
    }

    /// The studies the page came with, by id.
    var coachCards: [String: CoachCard] {
        get { self[CoachCardsKey.self] }
        set { self[CoachCardsKey.self] = newValue }
    }
}

struct Bill<Content: View>: View {
    let ground: String
    var label: String? = nil
    /// A few words more beside the label: the day, what it is for.
    var aside: String? = nil
    @ViewBuilder let content: Content

    var body: some View {
        let poster = CoachWords.poster(ground), ink = BillInk(poster)
        VStack(alignment: .leading, spacing: 18) {
            if let label { BillLabel(text: label, aside: aside) }
            content
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
        .padding(.bottom, 28)
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(ink.words)
        .background(ink.ground)
        .tint(ink.words)
        .environment(\.bill, ink)
        .environment(\.srPoster, SRPosterInk(poster))
        .environment(\.colorScheme, poster.dark ? .dark : .light)
    }
}

/// What a bill is about, over it.
struct BillLabel: View {
    let text: String
    var aside: String? = nil
    @Environment(\.bill) private var ink

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(text)
                .font(SR.Text.title(17))
                .foregroundStyle(ink.words)
                .accessibilityAddTraits(.isHeader)
            if let aside {
                Text(aside.heldTogether)
                    .font(SR.Text.secondary(14))
                    .foregroundStyle(ink.quiet)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel(aside)
            }
        }
    }
}

/// The one word, across the whole width whatever its length.
struct BillWord: View {
    let text: String
    var size: CGFloat = 108

    var body: some View {
        Text(text.uppercased())
            .font(SRType.rounded(size, .black, .largeTitle))
            .tracking(-size * 0.04)
            .lineLimit(1)
            .minimumScaleFactor(0.15)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityLabel(text)
    }
}

/// What it comes to, under the word.
struct BillSays: View {
    let text: String
    var size: CGFloat = 20

    var body: some View {
        Text(text.heldTogether)
            .font(SRType.plain(size, .semibold, .title3))
            .lineSpacing(2)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityLabel(text)
    }
}

/// Quieter words, to be read after.
struct BillNote: View {
    let text: String
    @Environment(\.bill) private var ink

    var body: some View {
        Text(text.heldTogether)
            .font(SR.Text.body(15))
            .foregroundStyle(ink.quiet)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityLabel(text)
    }
}

struct BillRule: View {
    var thin = false
    @Environment(\.bill) private var ink

    var body: some View {
        Rectangle()
            .fill(ink.words.opacity(thin ? 0.28 : 1))
            .frame(height: thin ? 1.5 : 4)
            .accessibilityHidden(true)
    }
}

/// Figures side by side, each over what it is.
struct BillFacts: View {
    let facts: [CoachFact]
    var size: CGFloat = 27
    @Environment(\.bill) private var ink

    var body: some View {
        if !facts.isEmpty {
            SRFlowLayout(spacing: 22) {
                ForEach(facts, id: \.self) { fact in
                    VStack(alignment: .leading, spacing: 0) {
                        Text(fact.value)
                            .font(SRType.rounded(size, .heavy, .title2).monospacedDigit())
                            .minimumScaleFactor(0.6)
                        Text(fact.label)
                            .font(SR.Text.secondary(13))
                            .foregroundStyle(ink.quiet)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(fact.label), \(fact.value)")
                }
            }
        }
    }
}

/// The study behind a sentence: its name, and on a tap what it found, who was
/// in it, why to doubt it and where to read it. Nothing where there is none.
struct BillStudy: View {
    let study: String?
    @State private var open = false
    @Environment(\.coachCards) private var cards
    @Environment(\.bill) private var ink

    init(_ study: String?) { self.study = study }

    var body: some View {
        if let card = study.flatMap({ cards[$0] }) {
            VStack(alignment: .leading, spacing: 6) {
                Button {
                    SRHaptic.tap()
                    withAnimation(.easeOut(duration: 0.2)) { open.toggle() }
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "text.book.closed.fill")
                        Text(card.title).underline()
                        Image(systemName: open ? "chevron.up" : "chevron.down")
                    }
                    .font(SR.Text.title(14))
                    .frame(minHeight: SR.tapTarget)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("The study: \(card.title)")
                .accessibilityValue(open ? "Open" : "Closed")
                .accessibilityIdentifier("coach-study-\(card.id)")
                if open { finding(card) }
            }
        }
    }

    private func finding(_ card: CoachCard) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(card.means).font(SR.Text.bodyMedium(15))
            Text("\(CoachWords.strength(card)). \(card.who).").font(SR.Text.body(15))
            Text(card.careful).font(SR.Text.body(15))
            if let url = URL(string: card.url) {
                Link(destination: url) {
                    Text("Read it: \(card.source)")
                        .underline()
                        .font(SR.Text.title(14))
                        .frame(minHeight: SR.tapTarget, alignment: .leading)
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(Rectangle().strokeBorder(ink.words, lineWidth: 2))
    }
}

// MARK: - What there is to tap

/// A button's words on a bill: filled in, or only outlined.
struct BillKey: View {
    let title: String
    var icon: String? = nil
    var filled = true
    var busy = false
    var wide = false
    @Environment(\.bill) private var ink
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        HStack(spacing: 8) {
            if let icon { Image(systemName: icon).accessibilityHidden(true) }
            Text(title)
        }
        .font(SR.Text.title(16))
        .foregroundStyle(filled ? ink.ground : ink.words)
        .opacity(busy ? 0 : 1)
        .overlay { if busy { ProgressView().tint(filled ? ink.ground : ink.words) } }
        .padding(.horizontal, 18)
        .padding(.vertical, 8)
        .frame(maxWidth: wide ? .infinity : nil, minHeight: 48)
        .background(filled ? ink.words : .clear)
        .overlay(Rectangle().strokeBorder(ink.words, lineWidth: 2))
        .opacity(enabled ? 1 : 0.5)
        .contentShape(Rectangle())
    }
}

/// Some things to choose from, the chosen filled in.
struct BillChips: View {
    let label: String
    let choices: [CoachWords.Choice]
    let picked: Set<String>
    /// Ones that cannot be chosen just now.
    var off: Set<String> = []
    let identifier: String
    let pick: (String) -> Void

    var body: some View {
        SRFlowLayout(spacing: 8) {
            ForEach(choices) { choice in
                let on = picked.contains(choice.id)
                Button {
                    SRHaptic.select()
                    pick(choice.id)
                } label: {
                    BillCell(text: choice.label, on: on)
                }
                .buttonStyle(.plain)
                .disabled(off.contains(choice.id))
                .opacity(off.contains(choice.id) ? 0.5 : 1)
                .accessibilityLabel("\(label), \(choice.label)")
                .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
                .accessibilityIdentifier("\(identifier)-\(choice.id)")
            }
        }
    }
}

struct BillCell: View {
    let text: String
    let on: Bool
    var wide = false
    @Environment(\.bill) private var ink

    var body: some View {
        Text(text)
            .font(SR.Text.title(15).monospacedDigit())
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .foregroundStyle(on ? ink.ground : ink.words)
            .padding(.horizontal, wide ? 2 : 14)
            .frame(maxWidth: wide ? .infinity : nil, minHeight: SR.tapTarget)
            .background(on ? ink.words : .clear)
            .overlay(Rectangle().strokeBorder(ink.words, lineWidth: 2))
            .contentShape(Rectangle())
    }
}

/// A number out of so many, by tapping it.
struct BillScale: View {
    let label: String
    let range: ClosedRange<Int>
    /// What each end means. Nil for a plain count.
    var low: String? = nil
    var high: String? = nil
    let value: Int?
    let identifier: String
    let pick: (Int) -> Void
    @Environment(\.bill) private var ink

    var body: some View {
        let rows = CoachWords.rows(range), wide = rows.first?.count ?? 1
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(label).font(SR.Text.title(16))
                Spacer(minLength: 8)
                if let low, let high {
                    Text("\(range.lowerBound) \(CoachWords.within(low)), \(range.upperBound) \(CoachWords.within(high))")
                        .font(SR.Text.secondary(13))
                        .foregroundStyle(ink.quiet)
                        .multilineTextAlignment(.trailing)
                }
            }
            .accessibilityElement(children: .combine)
            Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                ForEach(rows, id: \.self) { row in
                    GridRow {
                        ForEach(row, id: \.self) { number($0) }
                        if row.count < wide { Color.clear.frame(height: 1).gridCellColumns(wide - row.count).accessibilityHidden(true) }
                    }
                }
            }
        }
    }

    private func number(_ n: Int) -> some View {
        Button {
            SRHaptic.select()
            pick(n)
        } label: {
            BillCell(text: "\(n)", on: n == value, wide: true)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(label), \(n) out of \(range.upperBound)")
        .accessibilityAddTraits(n == value ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("\(identifier)-\(n)")
    }
}

/// How far along, as a bar.
struct BillBar: View {
    let share: Double
    var height: CGFloat = 16
    var going = false
    @Environment(\.bill) private var ink

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Rectangle().fill(ink.words.opacity(0.22))
                Rectangle()
                    .fill(ink.words.opacity(going ? 0.6 : 1))
                    .frame(width: max(4, geo.size.width * min(1, max(0, share))))
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

// MARK: - The page

/// A page of bills, one under another with nothing between.
struct BillPage<Content: View>: View {
    let title: String
    let identifier: String
    /// What the page runs on into where it is pulled past its ends.
    let top: String
    let foot: String
    let refresh: @MainActor () async -> Void
    @ViewBuilder let content: Content
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityIdentifier(identifier)
        .srRefreshable(refresh)
        .background {
            VStack(spacing: 0) {
                BillInk(CoachWords.poster(top)).ground
                BillInk(CoachWords.poster(foot)).ground
            }
            .ignoresSafeArea()
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        // The title and the back button are in the phone's own mode, which a
        // bill going by under them may not be.
        .toolbarBackground(SR.paper, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        // Said outright: over a pale bill the bar otherwise takes itself for a
        // light one and writes in black on the dark.
        .toolbarColorScheme(scheme, for: .navigationBar)
    }
}

/// Until it has been answered, or why it was not.
struct BillWaiting: View {
    let state: TrailLoad
    let what: String
    let retry: () -> Void

    var body: some View {
        switch state {
        case .idle, .loading, .loaded:
            Bill(ground: "sky") {
                ProgressView().controlSize(.large)
                BillSays(text: "Working it out")
            }
            .accessibilityIdentifier("bill-waiting")
        case .missing:
            Bill(ground: "ink") { BillSays(text: "\(what) isn\u{2019}t on the website yet.") }
        case .unavailable:
            refused("Health is not answering. Nothing is lost.")
        case .failed(let message):
            refused(message)
        }
    }

    private func refused(_ message: String) -> some View {
        Bill(ground: "ink") {
            BillSays(text: message)
            Button(action: retry) { BillKey(title: "Try again") }
                .buttonStyle(SRPressStyle())
                .accessibilityIdentifier("bill-retry")
        }
    }
}

import SwiftUI

// What the research screens are made of: a card, cited words, a run in a list.

extension View {
    /// A block of a research page on the app's glass.
    func researchCard() -> some View {
        padding(SR.cardPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .srGlassCard(.paper)
    }

    /// A box to type in.
    func researchBox() -> some View {
        font(SR.Text.body())
            .foregroundStyle(SR.ink)
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: SR.tapTarget, alignment: .leading)
            .background(SR.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(SR.line, lineWidth: 1))
    }

    /// Links in words the site wrote or quoted: a citation opens its source,
    /// a web page leaves the app, and nothing else is followed.
    func researchLinks(_ cite: @escaping (Int) -> Void) -> some View {
        environment(\.openURL, OpenURLAction { url in
            if let number = ResearchCitations.number(from: url) {
                cite(number)
                return .handled
            }
            return ResearchCitations.mayLeave(url) ? .systemAction : .discarded
        })
    }
}

/// Quiet words: a date, a count, a line of explanation.
struct ResearchNote: View {
    let text: String
    var tone: Color = SR.inkMuted

    var body: some View {
        Text(text)
            .font(SR.Text.secondary())
            .foregroundStyle(tone)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Markdown with its citations. Each [n] is a link, and VoiceOver is offered
/// each one by name as an action on its paragraph.
struct ResearchProse: View {
    let markdown: String
    var refs: [ResearchCitationRef] = []
    /// Opens the source a number names.
    var cite: (Int) -> Void = { _ in }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(ResearchCitations.blocks(markdown)) { block in
                row(block)
            }
        }
    }

    private var known: Set<Int> { Set(refs.map(\.number)) }

    @ViewBuilder
    private func row(_ block: ResearchBlock) -> some View {
        switch block.kind {
        case .heading:
            words(block.text, SR.Text.title())
                .accessibilityAddTraits(.isHeader)
        case .paragraph:
            words(block.text, SR.Text.body())
        case .item(let mark):
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(mark).font(SR.Text.body()).foregroundStyle(SR.inkMuted)
                words(block.text, SR.Text.body())
            }
        case .code:
            Text(verbatim: block.text)
                .font(SR.code())
                .foregroundStyle(SR.ink)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func words(_ text: String, _ font: Font) -> some View {
        let cited = ResearchCitations.cited(text, known: known)
        let shown = Text(attributed(text))
            .font(font)
            .foregroundStyle(SR.ink)
            .tint(SR.accentInk)
            .lineSpacing(3)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
        // One named action a citation, since a paragraph is one element.
        return cited.reduce(AnyView(shown)) { view, number in
            AnyView(view.accessibilityAction(named: Text("Open source \(number), \(title(number))")) { cite(number) })
        }
    }

    private func title(_ number: Int) -> String { refs.first { $0.number == number }?.title ?? "" }

    private func attributed(_ text: String) -> AttributedString {
        let linked = ResearchCitations.linked(text, known: known)
        let options = AttributedString.MarkdownParsingOptions(
            interpretedSyntax: .inlineOnlyPreservingWhitespace,
            failurePolicy: .returnPartiallyParsedIfPossible
        )
        return (try? AttributedString(markdown: linked, options: options)) ?? AttributedString(text)
    }
}

/// A run in a list.
struct ResearchRowView: View {
    let row: ResearchRow

    var body: some View {
        NavigationLink(value: ResearchRunRef(id: row.id)) {
            VStack(alignment: .leading, spacing: 4) {
                if row.newCount > 0 {
                    Text("\(row.newCount) new").font(SR.Text.label()).foregroundStyle(SR.accentInk)
                }
                Text(row.topic).font(SR.Text.title()).foregroundStyle(SR.ink).lineLimit(4)
                ResearchNote(text: [row.way, ResearchWords.ago(row.createdAt)].filter { !$0.isEmpty }.joined(separator: " · "))
                if !row.summary.isEmpty {
                    Text(row.summary).font(SR.Text.secondary()).foregroundStyle(SR.inkSecondary).lineLimit(3)
                }
                ResearchNote(text: [row.live ? ResearchWords.statusWords(row.status) : "", row.sentence].filter { !$0.isEmpty }.joined(separator: " · "),
                             tone: row.live ? SR.accentInk : SR.inkMuted)
            }
            .multilineTextAlignment(.leading)
            .researchCard()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("research-row-\(row.id)")
    }
}

/// A line that goes somewhere.
struct ResearchDoor<Value: Hashable>: View {
    let title: String
    let detail: String
    let icon: String
    let value: Value

    var body: some View {
        NavigationLink(value: value) {
            SRRow(title: title, subtitle: detail, icon: icon) {
                Image(systemName: "chevron.right")
                    .font(SR.Text.label())
                    .foregroundStyle(SR.inkMuted)
                    .accessibilityHidden(true)
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }
}

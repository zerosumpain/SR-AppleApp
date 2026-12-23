import SwiftUI

/// Two measures that go together, opened from either's page. `subject` is the
/// one whose page it was; or "Pace", of outings, where the link's own title
/// says which ("Walks by temperature").
struct ReadLinkRef: Hashable {
    let subject: String
    let link: ReadLink

    var title: String { link.title.contains(" by ") ? link.title : "\(subject) and \(link.title.lowercasedFirst)" }

    static func == (a: ReadLinkRef, b: ReadLinkRef) -> Bool { a.subject == b.subject && a.link.key == b.link.key && a.link.days == b.link.days }

    func hash(into hasher: inout Hasher) {
        hasher.combine(subject)
        hasher.combine(link.key)
    }
}

/// How the two go together: a dot a day, the average across each third of them,
/// and what to make of it. Never that one makes the other so.
struct ReadLinkScreen: View {
    let ref: ReadLinkRef
    @EnvironmentObject private var router: Router

    var body: some View {
        let link = ref.link, hue = ReadMark.hue(link.key), chart = ReadScatter(link)
        ReadPage(title: ref.title, ramp: [hue.onPage], identifier: "health-link") {
            VStack(alignment: .leading, spacing: 0) {
                ReadTop(sentence: LineSentence(runs: [.init(ref.subject, .strong), .init(" is \(link.detail.lowercasedFirst).")]), identifier: "health-link-sentence")
                ReadScatterView(chart: chart, link: link, colour: hue.onPage, ramp: [hue.onPage])
                    .srLampHere()
                    .padding(.horizontal, SRLine.trailing)
                Text(link.x.label)
                    .font(SR.mono(12))
                    .foregroundStyle(SR.inkMuted)
                    .padding(.leading, SRLine.trailing + 38)
                    .accessibilityHidden(true)
                Color.clear.frame(height: ReadDraw.sweep)
            }
            .srPoster(0)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(link.thirds.enumerated()), id: \.offset) { index, third in
                    SRStopRow(stop: SRStop(mark: .dot(hue.onPage), title: third.label.uppercasedFirst,
                                           detail: "The average of \(third.days) days", figure: third.figure, titleLines: 3, tint: hue.onPage))
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(ReadWords.spoken(third.label.uppercasedFirst, third.figure, "The average of \(third.days) days"))
                        .accessibilityIdentifier("health-link-third-\(index)")
                }
                ReadSays(text: "Each figure is against your own normal around that day, so a good season and a poor one do not hide it.")
            }
            .srPoster(1, room: 10, foot: 8)
            VStack(alignment: .leading, spacing: 0) {
                SRLineHeading(text: "What to make of it")
                ForEach(Array((link.words + [chart.note].compactMap { $0 }).enumerated()), id: \.offset) { _, words in ReadSays(text: words) }
                if let opens = link.opens, ReadMark.measures.contains(opens) {
                    ReadDoor(title: ReadMark.title(opens), detail: "Its own page", symbol: ReadMark.symbol(opens), hue: ReadMark.hue(opens),
                             identifier: "health-link-opens") {
                        router.push(HealthRoute.measure(opens), on: .health)
                    }
                }
            }
            .srPoster(2, foot: 8)
        }
    }
}

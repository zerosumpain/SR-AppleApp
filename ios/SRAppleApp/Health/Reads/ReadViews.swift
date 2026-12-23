import SwiftUI

// What every health page behind the front one is made of: the front page's own
// shape (`SRLine.swift`), a sentence and one line down through the stops.
//
// They all run the same way, so a page is learnt once: where you are now; how
// the last few weeks and then the last year have gone; what goes with it; and
// where it is heading, reached dotted because it has not happened.

/// What each measure, and each thing asked about beside one, is drawn as.
/// Colour is whose it is: sleep is the same violet wherever it turns up.
enum ReadMark {
    static func hue(_ key: String) -> SR.Hue {
        switch root(key) {
        case "sleep", "slept", "deep", "bed", "wake": return .daydream
        case "steps", "daylight": return .steps
        case "strain", "load": return .rings
        case "breathing", "hour", "lastend": return .trips
        case "temperature", "heat": return .alerts
        case "climb": return .wildmind
        case "gap": return .flows
        default: return .health
        }
    }

    static func symbol(_ key: String) -> String {
        switch root(key) {
        case "recovery": return "battery.75percent"
        case "hrv": return "waveform.path"
        case "rhr", "heartrate", "heart", "hr": return "heart.fill"
        case "sleep", "slept": return "bed.double.fill"
        case "deep": return "moon.zzz.fill"
        case "bed": return "moon.fill"
        case "wake": return "sunrise.fill"
        case "strain", "load": return "bolt.fill"
        case "steps": return "figure.walk"
        case "breathing": return "lungs.fill"
        case "vo2max": return "wind"
        case "minutes", "distance", "week", "km": return "figure.run"
        case "daylight": return "sun.max.fill"
        case "hour", "lastend": return "clock.fill"
        case "temperature", "heat": return "thermometer.medium"
        case "climb": return "mountain.2.fill"
        case "gap": return "calendar"
        case "pace": return "speedometer"
        default: return "circle.fill"
        }
    }

    /// The kinds of stop every page has, whatever it is about; nil for one that
    /// is the page's own.
    static func stop(_ key: String) -> String? {
        switch key.prefix(while: { $0 != ":" }) {
        case "week", "lately": return "calendar"
        case "ends": return "arrow.up.arrow.down"
        case "run": return "flame.fill"
        case "month": return "calendar.circle.fill"
        case "quarter": return "calendar.badge.clock"
        case "year", "year-ago": return "clock.arrow.circlepath"
        case "months": return "chart.bar.fill"
        case "weekdays": return "calendar.day.timeline.left"
        case "longest", "best", "standing": return "trophy.fill"
        case "climb", "climbing": return "mountain.2.fill"
        case "since": return "hourglass"
        case "first": return "flag.fill"
        case "form": return "arrow.up.right"
        case "busiest": return "repeat"
        case "efforts", "most": return "repeat"
        default: return nil
        }
    }

    /// Of "slept-before", "slept"; of "walk-heart", a walk's own, "heart".
    private static func root(_ key: String) -> String {
        let own = key.hasSuffix("-before") ? String(key.dropLast("-before".count)) : key
        return own.split(separator: "-").last.map(String.init) ?? own
    }

    static func title(_ key: String) -> String {
        switch key {
        case "recovery": return "Recovery"
        case "hrv": return "HRV"
        case "rhr": return "Resting heart rate"
        case "sleep": return "Sleep"
        case "strain": return "Strain"
        case "steps": return "Steps"
        case "breathing": return "Breathing rate"
        case "vo2max": return "VO₂max"
        default: return "Health"
        }
    }

    /// The measures there is a page about.
    static let measures: Set<String> = ["recovery", "hrv", "rhr", "sleep", "strain", "steps", "breathing", "vo2max"]
}

extension ReadStop {
    /// As it is drawn. `later` has not happened: a ring, reached dotted.
    func drawn(_ hue: SR.Hue, symbol: String, later: Bool = false) -> SRStop {
        let ahead = SR.Hue.trips.onPage, colour = tone == .plain ? hue.onPage : tone.tone.colour
        return SRStop(mark: later ? .ring(ahead) : .symbol(ReadMark.stop(key) ?? symbol, hue), title: title, detail: detail, figure: figure,
                      figureColour: tone == .plain ? SR.ink : colour, trend: line, trendColour: colour, titleLines: 2, detailLines: 12,
                      later: later, tint: later ? ahead : hue.onPage)
    }
}

/// One of the site's stops, on the line. Not a button: most of them open
/// nothing, and one that does is wrapped by its page.
struct ReadStopRow: View {
    let stop: ReadStop
    let hue: SR.Hue
    let symbol: String
    var later = false

    var body: some View {
        SRStopRow(stop: stop.drawn(hue, symbol: symbol, later: later))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(stop.spoken)
            .accessibilityIdentifier("read-\(stop.key)")
    }
}

/// Quiet words beside the line.
struct ReadSays: View {
    let text: String
    var identifier = "read-says"

    var body: some View {
        SRLineRow(mark: nil) {
            Text(text.heldTogether)
                .font(SR.Text.secondary(14))
                .foregroundStyle(SR.inkMuted)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityLabel(text)
        }
        .accessibilityIdentifier(identifier)
    }
}

/// A stop that holds a picture: its words, then whatever it is, on the line.
struct ReadPicture<Content: View>: View {
    let symbol: String
    let hue: SR.Hue
    let title: String
    var detail: String? = nil
    var figure: String? = nil
    var later = false
    @ViewBuilder let content: Content
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let ahead = SR.Hue.trips.onPage, large = typeSize.isAccessibilitySize
        // No room beside the words at the largest sizes: under them, as a
        // stop's is.
        let head = large
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 1))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 13))
        SRLineRow(mark: later ? .ring(ahead) : .symbol(symbol, hue), later: later, tint: later ? ahead : hue.onPage, alignment: .top) {
            VStack(alignment: .leading, spacing: 10) {
                head {
                    SRStopWords(title: title, detail: detail, titleLines: 2, detailLines: 12)
                    if !large { Spacer(minLength: 0) }
                    if let figure {
                        Text(figure)
                            .font(SRType.rounded(18, .heavy, .headline).monospacedDigit())
                            .foregroundStyle(SR.ink)
                            .fixedSize()
                    }
                }
                .accessibilityElement(children: .combine)
                content
            }
            .padding(.top, 4)
        }
        .padding(.vertical, 6)
    }
}

/// A value a month, or a day of the week, on the line. The words over it are
/// the site's until a finger is on a column, and that column's then.
struct ReadColumnsStop: View {
    let stop: ReadStop
    let columns: ReadColumns
    let hue: SR.Hue
    @State private var touched: String?

    var body: some View {
        let lit = columns.columns.first { $0.id == touched }
        ReadPicture(symbol: ReadMark.stop(stop.key) ?? "chart.bar.fill", hue: hue, title: stop.title,
                    detail: lit.map { columns.spoken($0) } ?? stop.detail) {
            ReadColumnsView(columns: columns, colour: hue.onPage, touched: $touched)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(stop.spoken)
        .accessibilityValue(columns.spoken)
        .accessibilityIdentifier("read-\(stop.key)")
    }
}

/// Something that goes with the page's measure, opening the page about the two
/// of them.
struct ReadLinkStop: View {
    let link: ReadLink
    /// "Recovery": what the page is about.
    let subject: String
    @EnvironmentObject private var router: Router

    var body: some View {
        let hue = ReadMark.hue(link.key)
        Button {
            SRHaptic.tap()
            router.push(ReadLinkRef(subject: subject, link: link), on: .health)
        } label: {
            SRStopRow(stop: SRStop(mark: .symbol(ReadMark.symbol(link.key), hue), title: link.title, detail: link.detail, figure: link.figure,
                                   trend: .days(link.thirds.map(\.value)), trendColour: hue.onPage, titleLines: 2, detailLines: 12, tint: hue.onPage))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(link.spoken)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("read-link-\(link.key)")
    }
}

/// What goes with it, and what was tried and did not.
struct ReadLinks: View {
    let links: [ReadLink]
    let unlinked: String?
    let subject: String
    var heading = "What goes with it"

    var body: some View {
        if !links.isEmpty || unlinked != nil {
            SRLineHeading(text: heading)
            ForEach(links) { ReadLinkStop(link: $0, subject: subject) }
            if let unlinked { ReadSays(text: unlinked, identifier: "read-unlinked") }
        }
    }
}

/// What opens something is a button, and what opens nothing is not one: a
/// button switched off is drawn faded, with the line showing through it.
struct ReadTap<Content: View>: View {
    let open: (() -> Void)?
    @ViewBuilder let content: Content

    var body: some View {
        if let open {
            Button {
                SRHaptic.tap()
                open()
            } label: { content }
            .buttonStyle(.plain)
        } else {
            content
        }
    }
}

/// A page further in, as a stop.
struct ReadDoor: View {
    let title: String
    let detail: String
    let symbol: String
    let hue: SR.Hue
    var figure: String? = nil
    let identifier: String
    let open: () -> Void

    var body: some View {
        Button {
            SRHaptic.tap()
            open()
        } label: {
            SRStopRow(stop: SRStop(mark: .symbol(symbol, hue), title: title, detail: detail, figure: figure, detailLines: 2, tint: hue.onPage))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(ReadWords.spoken(title, figure, detail))
        .accessibilityIdentifier(identifier)
    }
}

// MARK: - The page

/// A page behind Health's front one: its line, its ground, and pull to refresh.
/// Its sections say which poster each stands on (`srPoster`), as the front
/// page's do.
struct ReadPage<Content: View>: View {
    let title: String
    let ramp: [Color]
    let identifier: String
    /// Which day it is from, when that is not today: its top says so.
    var asOf: String? = nil
    /// Nil for a page drawn from what another already holds.
    var refresh: (@MainActor () async -> Void)? = nil
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) { content }
                .padding(.bottom, 32)
                .frame(maxWidth: .infinity, alignment: .leading)
                .srLine(ramp)
        }
        .accessibilityIdentifier(identifier)
        .environment(\.readAsOf, asOf)
        .modifier(ReadPull(refresh: refresh))
        .srGround(.vital, page: .health)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct ReadPull: ViewModifier {
    let refresh: (@MainActor () async -> Void)?

    func body(content: Content) -> some View {
        if let refresh { content.srRefreshable(refresh) } else { content }
    }
}

private struct ReadAsOfKey: EnvironmentKey {
    static let defaultValue: String? = nil
}

extension EnvironmentValues {
    /// "Tue 22 Dec at 22:14", for a page drawn from another day's answer.
    var readAsOf: String? {
        get { self[ReadAsOfKey.self] }
        set { self[ReadAsOfKey.self] = newValue }
    }
}

/// The top of one: its sentence, inside the margins; and over it, where the
/// site has not answered today, which day it is about.
struct ReadTop: View {
    let sentence: LineSentence
    let identifier: String
    @Environment(\.readAsOf) private var asOf

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let asOf {
                Label("As it was on \(asOf)", systemImage: "clock.arrow.circlepath")
                    .font(SR.Text.label(13))
                    .foregroundStyle(SR.inkMuted)
                    .accessibilityIdentifier("read-as-of")
            }
            SRLead(sentence: sentence, identifier: identifier)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, SRLine.trailing)
        .padding(.top, 10)
        .padding(.bottom, 14)
    }
}

/// Where the page goes until it has been answered: its shape while it is being
/// asked, and what went wrong if it was refused.
struct ReadWaiting<Answers: View>: View {
    let state: TrailLoad
    /// "This segment": what did not come.
    let what: String
    let retry: () -> Void
    /// What can be done before any of it has come, under the sentence.
    @ViewBuilder let answers: Answers

    var body: some View {
        switch state {
        case .idle, .loading, .loaded:
            VStack(alignment: .leading, spacing: 0) {
                ReadTop(sentence: LineSentence(runs: [.init("Recovery has averaged 53% this week, level with the month before.")]), identifier: "read-waiting")
                    .redacted(reason: .placeholder)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Loading")
                answers
                VStack(alignment: .leading, spacing: 0) {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(SR.line)
                        .frame(height: ReadDraw.tall)
                        .padding(.horizontal, SRLine.trailing)
                        .padding(.bottom, 40)
                    ForEach(0..<3, id: \.self) { _ in
                        SRStopRow(stop: SRStop(mark: .ring(SR.inkGhost), title: "This morning", detail: "9 below your normal", figure: "45%"))
                    }
                }
                .redacted(reason: .placeholder)
                .accessibilityHidden(true)
            }
        case .unavailable:
            refused([.init("Health is not answering.", .bad), .init(" Nothing is lost. Try again in a moment.")], again: true)
        case .missing:
            refused([.init("\(what) isn\u{2019}t there.", .strong), .init(" It may have been merged or deleted on the website.")], again: false)
        case .failed(let message):
            refused([.init("\(what) didn\u{2019}t come.", .bad), .init(" \(message)")], again: true)
        }
    }

    private func refused(_ runs: [LineSentence.Run], again: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ReadTop(sentence: LineSentence(runs: runs), identifier: "read-refused")
            if again {
                Button("Try again", action: retry)
                    .srButton()
                    .padding(.horizontal, SRLine.trailing)
                    .accessibilityIdentifier("read-retry")
            }
        }
    }
}

extension ReadWaiting where Answers == EmptyView {
    init(state: TrailLoad, what: String, retry: @escaping () -> Void) {
        self.init(state: state, what: what, retry: retry) { EmptyView() }
    }
}

/// What a page does once something it asked for is done: goes back, or on. Only
/// while it is in front. An answer can take a while, and somebody who has gone
/// on to another page by then must not be moved off that one: it waits for them
/// to come back to this.
struct ReadThen<Value: Equatable>: ViewModifier {
    @Binding var done: Value?
    let go: (Value) -> Void
    @State private var showing = false

    func body(content: Content) -> some View {
        content
            .onAppear {
                showing = true
                act()
            }
            .onDisappear { showing = false }
            .onChange(of: done) { if showing { act() } }
    }

    private func act() {
        guard let value = done else { return }
        done = nil
        go(value)
    }
}

extension View {
    func readThen<Value: Equatable>(_ done: Binding<Value?>, go: @escaping (Value) -> Void) -> some View {
        modifier(ReadThen(done: done, go: go))
    }
}

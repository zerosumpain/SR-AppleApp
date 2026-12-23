import SwiftUI

// The pages behind Insights: what each is, in a sentence, and then all of it on
// the line. They draw what the hub already holds, so there is nothing to wait
// for and nothing to pull.

// MARK: - Instruments

/// Each dial the site keeps on the last few weeks: which way it reads, over how
/// long, and what that means.
struct InstrumentsScreen: View {
    let hub: HubDigest

    var body: some View {
        let watch = hub.instruments.filter { $0.tone == .watch || $0.tone == .bad }, good = hub.instruments.filter { $0.tone == .good }
        let rest = hub.instruments.filter { $0.tone == .none }
        ReadPage(title: "Instruments", ramp: [SR.Hue.health.onPage], identifier: "instruments", asOf: hub.asOf) {
            VStack(alignment: .leading, spacing: 0) {
                ReadTop(sentence: InsightsWords.instruments(watch: watch.count, good: good.count, of: hub.instruments.count), identifier: "instruments-sentence")
                if !hub.instruments.isEmpty {
                    ReadRing(parts: [.init(name: "worth watching", count: watch.count, shade: .watch),
                                     .init(name: "where they should be", count: good.count, shade: .good),
                                     .init(name: "only for information", count: rest.count, shade: .level)],
                             counts: "instruments", hue: .health, identifier: "instruments-ring")
                        .padding(.bottom, 34)
                }
            }
            .srPoster(0)
            group("Worth watching", watch).srPoster(1, room: watch.isEmpty ? 0 : 10, foot: watch.isEmpty ? 0 : 8)
            group("Where they should be", good).srPoster(2, foot: good.isEmpty ? 0 : 8)
            VStack(alignment: .leading, spacing: 0) {
                group("Only for information", rest)
                ReadSays(text: "Each reads only the days it needs. A dash is no reading, and never a nought.", identifier: "instruments-note")
            }
            .srPoster(3, foot: 8)
        }
    }

    @ViewBuilder
    private func group(_ name: String, _ instruments: [HubDigest.Instrument]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if !instruments.isEmpty {
                SRLineHeading(text: name)
                ForEach(instruments) { InstrumentStop(instrument: $0) }
            }
        }
    }
}

/// One of them, opening the page about what it is read from.
struct InstrumentStop: View {
    let instrument: HubDigest.Instrument
    @EnvironmentObject private var router: Router

    private var colour: Color {
        switch instrument.tone {
        case .good: return SR.good
        case .watch: return SR.warn
        case .bad: return SR.error
        case .none: return SR.ink
        }
    }

    var body: some View {
        let to = InsightsWords.reads(instrument.key), title = InsightsWords.name(instrument.label)
        let figure = InsightsWords.figure(instrument.display, instrument.unit), detail = InsightsWords.instrument(instrument.reading, instrument.window, instrument.meaning)
        let hue = to?.hue ?? .health
        ReadTap(open: to.map { to in { router.push(to.route, on: .health) } }) {
            SRStopRow(stop: SRStop(mark: .symbol(to?.symbol ?? "gauge.with.dots.needle.33percent", hue), title: title, detail: detail, figure: figure, figureColour: colour,
                                   titleLines: 2, detailLines: 12, long: true, tint: hue.onPage))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(ReadWords.spoken(title, figure, detail))
        .accessibilityAddTraits(to == nil ? [] : .isButton)
        .accessibilityIdentifier("instrument-\(instrument.key)")
    }
}

extension InsightsWords.Watches {
    var symbol: String {
        switch self {
        case .measure(let key): return ReadMark.symbol(key)
        case .activities: return "figure.run"
        case .segments: return "flag.checkered"
        }
    }

    var hue: SR.Hue {
        switch self {
        case .measure(let key): return ReadMark.hue(key)
        case .activities: return .health
        case .segments: return .steps
        }
    }
}

// MARK: - Tripwires

/// Every line agreed in advance, and how near each is to being crossed.
struct TripwiresScreen: View {
    let hub: HubDigest

    var body: some View {
        // Good news that has come in is not a thing gone wrong, nor one that is
        // clear: it is told apart from the rest.
        let good = hub.tripwires.filter { $0.tripped && InsightsWords.welcome($0.key) }, wires = hub.tripwires.filter { !good.contains($0) }
        let tripped = wires.filter(\.tripped), close = wires.filter(\.close)
        let clear = wires.filter { $0.state == "clear" }, unread = wires.filter { !$0.live && $0.state != "clear" }
        let none = tripped.isEmpty && close.isEmpty && good.isEmpty
        ReadPage(title: "Tripwires", ramp: [SR.Hue.health.onPage], identifier: "tripwires", asOf: hub.asOf) {
            VStack(alignment: .leading, spacing: 0) {
                ReadTop(sentence: InsightsWords.tripwires(tripped: tripped.count, close: close.count, clear: clear.count, unread: unread.count),
                        identifier: "tripwires-sentence")
                if !wires.isEmpty {
                    ReadRing(parts: [.init(name: "tripped", count: tripped.count, shade: .bad), .init(name: "close", count: close.count, shade: .watch),
                                     .init(name: "clear", count: clear.count, shade: .good),
                                     .init(name: "no reading yet", count: unread.count, shade: .level)].filter { $0.count > 0 || $0.shade == .good },
                             counts: "tripwires", hue: .health, note: good.isEmpty ? nil : "And a best within reach", identifier: "tripwires-ring")
                        .padding(.bottom, 34)
                }
            }
            .srPoster(0)
            VStack(alignment: .leading, spacing: 0) {
                group("Tripped", tripped)
                group("Close", close)
                group("Within reach", good)
            }
            .srPoster(1, room: none ? 0 : 10, foot: none ? 0 : 8)
            group("Clear", clear).srPoster(2, foot: clear.isEmpty ? 0 : 8)
            VStack(alignment: .leading, spacing: 0) {
                group("No reading yet", unread)
                ReadSays(text: "A tripwire is a line agreed in advance. Tripped means it was crossed, and close means it is within reach.", identifier: "tripwires-note")
            }
            .srPoster(3, foot: 8)
        }
    }

    @ViewBuilder
    private func group(_ name: String, _ tripwires: [HubDigest.Tripwire]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if !tripwires.isEmpty {
                SRLineHeading(text: name)
                ForEach(tripwires) { TripwireStop(tripwire: $0) }
            }
        }
    }
}

// MARK: - Moves

/// Everything the site would change, the most for the least first.
struct MovesScreen: View {
    let hub: HubDigest

    var body: some View {
        ReadPage(title: "Moves", ramp: [SR.Hue.flows.onPage], identifier: "moves", asOf: hub.asOf) {
            VStack(alignment: .leading, spacing: 0) {
                ReadTop(sentence: InsightsWords.moves(hub.moves.first?.title), identifier: "moves-sentence")
                ForEach(hub.moves.prefix(1)) { MoveStop(move: $0, whole: true).accessibilityIdentifier("move-\($0.rank)") }
            }
            .srPoster(0, foot: 8)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(hub.moves.dropFirst()) { MoveStop(move: $0, whole: true).accessibilityIdentifier("move-\($0.rank)") }
                ReadSays(text: "The score is leverage out of five, which is how much a move would shift for what it costs.", identifier: "moves-note")
            }
            .srPoster(1, room: 10, foot: 8)
        }
    }
}

// MARK: - Experiments

/// What is being tried, and what is waiting its turn, reached dotted.
struct ExperimentsScreen: View {
    let hub: HubDigest

    var body: some View {
        let live = hub.experiments.filter(\.live), queued = hub.experiments.filter { !$0.live }
        ReadPage(title: "Experiments", ramp: [SR.Hue.wildmind.onPage], identifier: "experiments", asOf: hub.asOf) {
            VStack(alignment: .leading, spacing: 0) {
                ReadTop(sentence: InsightsWords.experiments(live: live.first.map { InsightsWords.counter($0.counter)?.words ?? "" }, queued: queued.count), identifier: "experiments-sentence")
                ForEach(live) { ExperimentStop(experiment: $0) }
            }
            .srPoster(0, foot: 8)
            VStack(alignment: .leading, spacing: 0) {
                if !queued.isEmpty { SRLineHeading(text: "Waiting") }
                ForEach(queued) { ExperimentStop(experiment: $0) }
            }
            .srPoster(1, room: queued.isEmpty ? 0 : 10, foot: queued.isEmpty ? 0 : 8)
        }
    }
}

struct ExperimentStop: View {
    let experiment: HubDigest.Experiment

    var body: some View {
        let hue = SR.Hue.wildmind, trips = SR.Hue.trips.onPage, counter = InsightsWords.counter(experiment.counter)
        SRLineRow(mark: experiment.live ? .symbol("testtube.2", hue) : .ring(trips), later: !experiment.live, tint: experiment.live ? hue.onPage : trips, alignment: .top) {
            VStack(alignment: .leading, spacing: 10) {
                SRStopWords(title: InsightsWords.eased(experiment.title), detail: counter?.words, titleLines: 3, detailLines: 2)
                if experiment.live, let share = counter?.share { ReadBar(share: share, colour: hue.onPage) }
                field("Change", experiment.change)
                field("Hold still", experiment.hold)
                field("Measure", experiment.measure)
                field("Stop when", experiment.stop)
            }
            .padding(.top, 4)
            .padding(.bottom, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("experiment-\(experiment.live ? "live" : "queued")")
    }

    @ViewBuilder
    private func field(_ label: String, _ text: String) -> some View {
        if !text.isEmpty {
            VStack(alignment: .leading, spacing: 1) {
                Text(label).font(SR.Text.label(13)).foregroundStyle(SR.inkMuted)
                Text(SleepWords.spaced(text).heldTogether).font(SR.Text.secondary(14)).foregroundStyle(SR.inkSecondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

// MARK: - The verdict

/// The site's last word on it all.
struct VerdictScreen: View {
    let verdict: HubDigest.Verdict
    let asOf: String?

    var body: some View {
        let hue = SR.Hue.daydream
        ReadPage(title: "The verdict", ramp: [hue.onPage], identifier: "verdict", asOf: asOf) {
            VStack(alignment: .leading, spacing: 0) {
                ReadTop(sentence: LineSentence(runs: [.init(InsightsWords.eased(verdict.headline.joined(separator: " ")), .strong)]), identifier: "verdict-sentence")
                ForEach(Array(verdict.body.enumerated()), id: \.offset) { _, paragraph in
                    row(.dot(hue.onPage), hue.onPage) {
                        Text(SleepWords.spaced(paragraph).heldTogether).font(SR.Text.body(17)).foregroundStyle(SR.ink).lineSpacing(4)
                    }
                }
            }
            .srPoster(0, foot: 8)
            VStack(alignment: .leading, spacing: 0) {
                if let quote = verdict.quote {
                    row(.symbol("quote.opening", hue), hue.onPage) {
                        Text(SleepWords.spaced(quote).heldTogether).font(SRType.rounded(20, .bold, .title3)).foregroundStyle(SR.ink).lineSpacing(3)
                    }
                    .accessibilityIdentifier("verdict-quote")
                }
                if let review = verdict.reviewOn.flatMap({ ReadWords.Day($0) }) {
                    SRStopRow(stop: SRStop(mark: .ring(SR.Hue.trips.onPage), title: "Looked at again", detail: "The first date set for it",
                                           figure: ReadWords.dayMonth(review), detailLines: 2, later: true, tint: SR.Hue.trips.onPage))
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("verdict-review")
                }
            }
            .srPoster(1, room: verdict.quote == nil && verdict.reviewOn == nil ? 0 : 10, foot: verdict.quote == nil && verdict.reviewOn == nil ? 0 : 8)
        }
    }

    private func row<Words: View>(_ mark: SRStopMark, _ tint: Color, @ViewBuilder words: () -> Words) -> some View {
        SRLineRow(mark: mark, tint: tint, alignment: .top) {
            words()
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 4)
                .padding(.bottom, 12)
        }
    }
}

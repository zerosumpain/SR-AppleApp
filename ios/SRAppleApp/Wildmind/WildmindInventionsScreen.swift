import SwiftUI

/// Inventions: what the two of them have made, under the problem each thing
/// solves.
///
/// It opens on the newest, drawn large, and the line runs down from it through
/// the problems in the order a life meets them: why each one matters in this
/// valley, and the three things made most to answer it. The strip at the top
/// opens one problem whole, with the ideas that were worked out and never made
/// kept apart at the end; search looks through all of them. Every row opens the
/// page that explains it (`WildmindInventionScreen`).
///
/// `GET api/native/wildmind/inventions` (`WildmindFeeds.inventions`), once a
/// minute. A valley that does not sort its inventions is one plain list, newest
/// first. The grouping and the words are `WildmindThings`'.
struct WildmindInventionsScreen: View {
    @ObservedObject private var feed = WildmindFeeds.inventions
    @Environment(\.scenePhase) private var scenePhase
    /// The problem that is open; nil shows a little of each.
    @State private var problem: String?
    @State private var typed = ""
    /// How many rows of a long list are drawn.
    @State private var shown = Self.page

    private static let page = 40
    private static let top = "wildmind-inventions-top"

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Color.clear.frame(height: 0).id(Self.top)
                    if feed.phase == .ready, let reply = feed.value {
                        panel(reply, proxy)
                    } else {
                        WildmindLaneStateView(phase: feed.phase, what: "Inventions", retry: retry)
                            .padding(.horizontal, SR.gutter)
                    }
                }
                .padding(.bottom, 28)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityIdentifier("wildmind-inventions-screen")
            .scrollDismissesKeyboard(.interactively)
            .srRefreshable {
                WildmindStills.shared.again()
                await feed.load()
            }
            .srPinnedStrip {
                if chips.count > 2 {
                    SRChipStrip(chips: chips, selected: problem ?? "all", identifier: "wildmind-needs") { chip in
                        choose(chip.id == "all" ? nil : chip.id, proxy)
                    }
                }
            }
        }
        .srGround(.wire)
        .navigationTitle("Inventions")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .principal) { SRBarMark() } }
        .searchable(text: $typed, prompt: "Search what they made")
        .onChange(of: typed) { _, _ in shown = Self.page }
        .task(id: scenePhase == .active) {
            guard scenePhase == .active else { return }
            await feed.poll(every: .seconds(60))
        }
    }

    private func retry() {
        Task { await feed.load() }
    }

    private func choose(_ next: String?, _ proxy: ScrollViewProxy) {
        problem = next
        shown = Self.page
        withAnimation(.easeOut(duration: 0.25)) { proxy.scrollTo(Self.top, anchor: .top) }
    }

    private var groups: [WildmindThings.Group] { feed.value.map(WildmindThings.groups) ?? [] }

    private var chips: [SRChip] {
        let each = groups.map { group in
            SRChip(id: group.id, title: WildmindThings.need(group.id)?.short ?? group.problem.label, icon: WildmindThings.symbol(group.id), count: group.all.count)
        }
        return [SRChip(id: "all", title: "All", icon: "square.grid.2x2.fill")] + each
    }

    private var searching: Bool { !typed.trimmingCharacters(in: .whitespaces).isEmpty }

    // MARK: - The panel

    @ViewBuilder
    private func panel(_ reply: WildmindInventions, _ proxy: ScrollViewProxy) -> some View {
        let groups = WildmindThings.groups(reply)
        let chosen = groups.first { $0.id == problem }
        if searching {
            found(reply, in: chosen)
        } else if let chosen {
            whole(chosen)
        } else {
            lead(WildmindThings.lead(reply))
            if let newest = reply.inventions.first {
                first(newest, groups)
                if groups.isEmpty {
                    plain(Array(reply.inventions.dropFirst()))
                } else {
                    ForEach(Array(groups.enumerated()), id: \.element.id) { index, group in
                        little(group, before: groups[max(0, index - 1)].id, last: index == groups.count - 1 && reply.refused.isEmpty, proxy)
                    }
                }
                refused(reply.refused)
            }
        }
    }

    private func lead(_ sentence: LineSentence) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SRLead(sentence: sentence, identifier: "wildmind-inventions-sentence")
            if feed.stale { WildmindStaleNote() }
        }
        .padding(.horizontal, SRLine.trailing)
        .padding(.top, 10)
        .padding(.bottom, 16)
    }

    /// The newest, large: the picture the line leaves from.
    private func first(_ entry: WildmindInventionEntry, _ groups: [WildmindThings.Group]) -> some View {
        let from = WildmindTone.drawn(WildmindTone.need(entry.solves))
        let to = WildmindTone.drawn(WildmindTone.need(groups.first?.id))
        return VStack(spacing: 0) {
            NavigationLink(value: WildmindPage.invention(entry.id)) {
                VStack(spacing: 10) {
                    VStack(spacing: 2) {
                        Text(entry.name)
                            .font(SRType.rounded(20, .heavy, .title3))
                            .foregroundStyle(SR.ink)
                        if let does = WildmindThings.does(entry) {
                            Text(does)
                                .font(SR.Text.secondary(15))
                                .foregroundStyle(SR.inkSecondary)
                                .lineLimit(3)
                        }
                    }
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, SRLine.trailing)
                    WildmindPlinth(id: entry.id, need: entry.solves, drawable: entry.picture)
                }
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(["The newest", entry.name, WildmindThings.does(entry), WildmindThings.credit(entry)].compactMap { $0 }.joined(separator: ". "))
            .accessibilityIdentifier("wildmind-newest")
            WildmindFall(colours: [from, to])
        }
    }

    // MARK: A little of each

    /// A problem, why it matters here, and what they make most to answer it.
    @ViewBuilder
    private func little(_ group: WildmindThings.Group, before: String?, last: Bool, _ proxy: ScrollViewProxy) -> some View {
        let few = Array(group.all.prefix(3))
        let more = group.all.count > few.count
        let colour = WildmindTone.drawn(WildmindTone.need(group.id))
        Button {
            SRHaptic.tap()
            choose(group.id, proxy)
        } label: {
            SRStopRow(stop: SRStop(mark: .symbol(WildmindThings.symbol(group.id), WildmindTone.need(group.id)), title: group.problem.label,
                                   detail: group.problem.why, figure: HomeBriefing.grouped(group.all.count), titleLines: 2, detailLines: 3))
                .padding(.top, 14)
        }
        .buttonStyle(.plain)
        .wildmindRail(from: WildmindTone.drawn(WildmindTone.need(before)), colour)
        .accessibilityLabel([group.problem.label, "\(group.all.count) inventions", group.problem.why].compactMap { $0 }.joined(separator: ". "))
        .accessibilityHint("Shows all of them")
        .accessibilityIdentifier("wildmind-need-\(group.id)")
        ForEach(few) { row($0, colour, last: last && !more && $0.id == few.last?.id) }
        if more {
            SRLineRow(mark: .ring(colour)) {
                Button {
                    SRHaptic.tap()
                    choose(group.id, proxy)
                } label: {
                    SRAnswer(title: "All \(HomeBriefing.grouped(group.all.count))")
                }
                .buttonStyle(.plain)
                .accessibilityLabel("All \(group.all.count) for \(group.problem.label.midSentence)")
                .accessibilityIdentifier("wildmind-all-\(group.id)")
                Spacer(minLength: 0)
            }
            .wildmindRail(from: colour, colour, after: !last)
        }
    }

    // MARK: One problem, whole

    @ViewBuilder
    private func whole(_ group: WildmindThings.Group) -> some View {
        let used = Array(group.used.prefix(shown))
        let unmade = Array(group.unmade.prefix(max(0, shown - group.used.count)))
        let left = group.all.count - used.count - unmade.count
        let colour = WildmindTone.drawn(WildmindTone.need(group.id))
        lead(WildmindThings.lead(group))
        if !used.isEmpty {
            SRLineHeading(text: "What they make most first")
            ForEach(used) { entry in
                row(entry, colour, first: entry.id == used.first?.id, last: unmade.isEmpty && left == 0 && entry.id == used.last?.id)
            }
        }
        if !unmade.isEmpty {
            // Nothing above it to carry on from when none of them was made.
            if used.isEmpty {
                SRLineHeading(text: "Worked out, and never made")
            } else {
                SRLineHeading(text: "Worked out, and never made")
                    .wildmindRail(from: colour, colour)
            }
            ForEach(unmade) { entry in
                row(entry, colour, first: used.isEmpty && entry.id == unmade.first?.id, last: left == 0 && entry.id == unmade.last?.id)
            }
        }
        more(left, colour)
    }

    // MARK: Search, and a valley that does not sort them

    @ViewBuilder
    private func found(_ reply: WildmindInventions, in chosen: WildmindThings.Group?) -> some View {
        let hits = (chosen?.all ?? reply.inventions).filter { WildmindThings.matches($0, typed) }
        if hits.isEmpty {
            SREmpty(title: "Nothing by that name", icon: "magnifyingglass",
                    message: chosen.map { "Nothing under \($0.problem.label.midSentence) says \u{201C}\(typed)\u{201D}." } ?? "Neither of them has made anything that says \u{201C}\(typed)\u{201D}.")
        } else {
            SRLineHeading(text: hits.count == 1 ? "One invention" : "\(HomeBriefing.grouped(hits.count)) inventions")
            list(hits, startsHere: true)
        }
    }

    private func plain(_ entries: [WildmindInventionEntry]) -> some View {
        list(entries, startsHere: false)
    }

    @ViewBuilder
    private func list(_ entries: [WildmindInventionEntry], startsHere: Bool) -> some View {
        let colour = WildmindTone.drawn(.wildmind)
        let few = Array(entries.prefix(shown))
        ForEach(few) { entry in
            row(entry, colour, first: startsHere && entry.id == few.first?.id, last: few.count == entries.count && entry.id == few.last?.id)
        }
        more(entries.count - few.count, colour)
    }

    // MARK: Rows

    private func row(_ entry: WildmindInventionEntry, _ colour: Color, first: Bool = false, last: Bool = false) -> some View {
        let credit = WildmindThings.credit(entry)
        return NavigationLink(value: WildmindPage.invention(entry.id)) {
            WildmindThingRow(id: entry.id, need: entry.solves, drawable: entry.picture) {
                VStack(alignment: .leading, spacing: 2) {
                    SRStopWords(title: entry.name, detail: WildmindThings.does(entry), titleLines: 2, detailLines: 2)
                    Text(credit)
                        .font(SR.Text.mono())
                        .foregroundStyle(SR.inkMuted)
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
            }
        }
        .buttonStyle(.plain)
        .wildmindRail(from: first ? nil : colour, colour, after: !last)
        .accessibilityLabel([entry.name, WildmindThings.does(entry), credit].compactMap { $0 }.joined(separator: ". "))
        .accessibilityIdentifier("wildmind-invention-\(entry.id)")
    }

    @ViewBuilder
    private func more(_ left: Int, _ colour: Color) -> some View {
        if left > 0 {
            SRLineRow(mark: .ring(colour)) {
                Button {
                    SRHaptic.tap()
                    shown += Self.page
                } label: {
                    SRAnswer(title: left > Self.page ? "Show \(Self.page) more" : "Show the last \(left)")
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("wildmind-more-inventions")
                Spacer(minLength: 0)
            }
            .wildmindRail(from: colour, colour, after: false)
        }
    }

    /// The ideas the valley would not have.
    @ViewBuilder
    private func refused(_ list: [WildmindRefusal]) -> some View {
        if !list.isEmpty {
            let colour = WildmindTone.drawn(.wildmind)
            let before = groups.last.map { WildmindTone.drawn(WildmindTone.need($0.id)) } ?? colour
            VStack(alignment: .leading, spacing: 0) {
                SRLineHeading(text: "Ideas the referee turned down lately")
                    .wildmindRail(from: before, colour)
                ForEach(Array(list.enumerated()), id: \.offset) { index, refusal in
                    SRStopRow(stop: SRStop(mark: .ring(SR.inkGhost), title: refusal.text, detail: refusal.when, titleLines: 3))
                        .wildmindRail(from: colour, colour, after: index < list.count - 1)
                        .accessibilityElement(children: .combine)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("wildmind-inventions-refused")
        }
    }
}

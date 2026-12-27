import SwiftUI
import UIKit

/// Navigation value for today's game, pushed on the Games stack.
struct DailyGameRef: Hashable {}

/// Today's word and the question about the family, a page each. The word
/// wears Wordle Race's own board and keyboard: the rules are the same, only
/// nobody is waiting for you.
struct DailyGameScreen: View {
    private enum Page: String, CaseIterable, Identifiable {
        case word, question
        var id: String { rawValue }
        var title: String { self == .word ? "The word" : "The question" }
    }

    @ObservedObject private var store = DailyGameStore.shared
    @State private var page: Page = .word
    @State private var flipRow: Int?
    @State private var flipped = true
    @State private var cheers = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        GeometryReader { full in
            let keyHeight: CGFloat = full.size.height < 640 ? 50 : 56
            let keys = keyHeight * 3 + WordleKeyboardView.rowGap * 2 + 20
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: SR.sectionGap) {
                        picker
                        if let day = store.day {
                            switch page {
                            case .word: word(day, side: side(day, in: full.size, keys: keys))
                            case .question: DailyQuestionPage(day: day, store: store)
                            }
                        } else {
                            waiting
                        }
                    }
                    .padding(.horizontal, SR.gutter)
                    .padding(.top, 4)
                    .padding(.bottom, 28)
                }
                if page == .word, store.canType, let day = store.day {
                    keyboard(day, keyHeight: keyHeight)
                }
            }
        }
        .srGround(.warm)
        .navigationTitle("Today’s game")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .accessibilityIdentifier("daily-screen")
        .task { await store.load() }
        .onChange(of: scenePhase) { _, now in
            if now == .active { Task { await store.load() } }
        }
        .onChange(of: store.shakes) { _, _ in
            if let problem = store.problem { UIAccessibility.post(notification: .announcement, argument: problem) }
        }
        .onChange(of: store.day) { old, new in
            guard let old, let new, old.date == new.date else { return }
            if new.word.guesses.count > old.word.guesses.count { flip(new.word.guesses.count - 1) }
            guard new.word.done, !old.word.done else { return }
            if new.word.solved { cheers += 1 }
            UIAccessibility.post(notification: .announcement, argument: DailyWords.finished(new))
        }
    }

    private var picker: some View {
        Picker("Part of today’s game", selection: $page) {
            ForEach(Page.allCases) { Text($0.title).tag($0) }
        }
        .pickerStyle(.segmented)
        .onChange(of: page) { _, _ in SRHaptic.select() }
        .accessibilityIdentifier("daily-page")
    }

    @ViewBuilder
    private var waiting: some View {
        if store.missing {
            SREmpty(title: "Not ready yet", icon: "calendar", message: "Today’s game isn’t on the site yet. Try again soon.")
                .frame(maxWidth: .infinity)
        } else if let problem = store.problem {
            SREmpty(title: "It didn’t load", icon: "wifi.exclamationmark", message: problem,
                    actionLabel: "Try again", action: { Task { await store.load() } })
                .frame(maxWidth: .infinity)
        } else {
            ProgressView().controlSize(.large).tint(SR.accent)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 60)
        }
    }

    // MARK: - The word

    /// Square tiles that leave the keyboard its room; once it has gone, the
    /// board stays a comfortable size with the results under it.
    private func side(_ day: DailyGame, in size: CGSize, keys: CGFloat) -> CGFloat {
        let room = day.word.done ? 380 : size.height - keys - 110
        return CGFloat(WordRoomLayout.wordleTileSide(width: Double(size.width - SR.gutter * 2), height: Double(room),
                                                     wordLength: day.word.length, maxGuesses: day.word.max))
    }

    private func word(_ day: DailyGame, side: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: SR.sectionGap) {
            VStack(spacing: 14) {
                WordleBoard(
                    rows: day.word.guesses,
                    typing: store.canType ? store.input : nil,
                    maxGuesses: day.word.max,
                    wordLength: day.word.length,
                    side: side,
                    shakes: reduceMotion ? 0 : store.shakes,
                    flipRow: flipRow,
                    flipped: flipped,
                    cheerRow: day.word.solved ? max(0, day.word.guesses.count - 1) : nil,
                    cheers: reduceMotion ? 0 : cheers
                )
                .frame(maxWidth: .infinity)
                .overlay { WordRoomBurst(token: cheers, colours: [SR.good, SR.warn, SR.accent]) }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("daily-board")
                status(day)
                    .frame(maxWidth: .infinity, minHeight: 36)
            }
            if day.word.done {
                if day.question.mine == nil {
                    Button {
                        SRHaptic.tap()
                        withAnimation(.snappy) { page = .question }
                    } label: {
                        SRButtonLabel(title: "Now the question", icon: "arrow.right", fill: true)
                            .frame(minHeight: 44)
                    }
                    .srButton(.prominent)
                    .controlSize(.large)
                    .accessibilityIdentifier("daily-next")
                }
                DailyResults(day: day)
            }
        }
    }

    @ViewBuilder
    private func status(_ day: DailyGame) -> some View {
        if let problem = store.problem {
            WordRoomPill(text: problem, icon: "exclamationmark.circle.fill", tone: SR.error)
                .accessibilityIdentifier("daily-problem")
        } else if day.word.done {
            WordRoomPill(text: DailyWords.finished(day), icon: day.word.solved ? "checkmark.seal.fill" : "text.magnifyingglass",
                         tone: day.word.solved ? SR.good : SR.inkMuted, filled: day.word.solved)
                .accessibilityIdentifier("daily-result")
        } else if store.working {
            WordRoomPill(text: "Checking…", icon: "ellipsis", tone: SR.inkMuted)
        } else {
            WordRoomPill(text: WordRoomText.wordleHint(typed: store.input.letters.count, length: day.word.length,
                                                       guessNumber: day.word.guesses.count + 1),
                         icon: store.input.isComplete ? "return" : "hand.point.up.left",
                         tone: store.input.isComplete ? SR.accentInk : SR.inkMuted)
        }
    }

    private func keyboard(_ day: DailyGame, keyHeight: CGFloat) -> some View {
        WordleKeyboardView(
            marks: WordleKeyboard.marks(server: [:], rows: day.word.guesses),
            enabled: !store.working,
            ready: store.input.isComplete,
            keyHeight: keyHeight,
            press: { store.press($0) },
            delete: { store.delete() },
            submit: { Task { await store.submit() } }
        )
        .padding(.horizontal, 4)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(
            SR.paper.opacity(0.94)
                .overlay(alignment: .top) { Rectangle().fill(SR.line).frame(height: 1) }
                .ignoresSafeArea(edges: .bottom)
        )
    }

    /// The new row turns edge-on at once, then each tile flips face up in turn.
    private func flip(_ row: Int) {
        guard !reduceMotion else { return }
        var still = Transaction()
        still.disablesAnimations = true
        withTransaction(still) {
            flipRow = row
            flipped = false
        }
        DispatchQueue.main.async { flipped = true }
    }
}

// MARK: - How everyone did

/// Shown once I have finished: the others' boards, colours only, and the week.
struct DailyResults: View {
    let day: DailyGame

    var body: some View {
        let hues = SR.PersonHue.assign(day.question.people.map(\.id))
        VStack(alignment: .leading, spacing: SR.sectionGap) {
            VStack(alignment: .leading, spacing: SR.cardGap) {
                SRSectionLabel(text: "How everyone did")
                if day.others.isEmpty {
                    Text("You’re the first. The others’ boards appear here as they play.")
                        .font(SR.Text.secondary())
                        .foregroundStyle(SR.inkMuted)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(day.others.enumerated()), id: \.element.id) { index, other in
                            if index > 0 { Divider().overlay(SR.divider) }
                            row(other, tone: hues[other.id] ?? SR.accentInk)
                        }
                    }
                    .padding(.horizontal, SR.cardPadding)
                    .srGlassCard(.paper)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("daily-others")
            if !day.week.isEmpty { week(hues) }
        }
    }

    private func row(_ other: DailyGame.Other, tone: Color) -> some View {
        HStack(spacing: 12) {
            GameInitial(name: other.name, tone: tone, side: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(other.name)
                    .font(SR.Text.title())
                    .foregroundStyle(SR.ink)
                Text(DailyWords.other(other))
                    .font(SR.Text.secondary())
                    .foregroundStyle(SR.inkMuted)
            }
            Spacer(minLength: 8)
            if let marks = other.marks {
                WordleBoard(rows: marks.map { WordleRow(word: nil, marks: $0) }, typing: nil,
                            maxGuesses: marks.count, wordLength: day.word.length, side: 9)
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }

    private func week(_ hues: [String: Color]) -> some View {
        VStack(alignment: .leading, spacing: SR.cardGap) {
            SRSectionLabel(text: "This week", trailing: DailyWords.streak(day.streak))
            VStack(spacing: 0) {
                ForEach(Array(day.week.enumerated()), id: \.element.id) { index, row in
                    if index > 0 { Divider().overlay(SR.divider) }
                    HStack(spacing: 12) {
                        GameInitial(name: row.name, tone: hues[row.id] ?? SR.accentInk, side: 28)
                        Text(row.id == day.meId ? "You" : row.name)
                            .font(SR.Text.bodyMedium(16))
                            .foregroundStyle(SR.ink)
                        Spacer(minLength: 8)
                        Text(row.points == 1 ? "1 point" : "\(row.points) points")
                            .font(SR.Text.mono())
                            .foregroundStyle(SR.inkSecondary)
                            .monospacedDigit()
                    }
                    .padding(.vertical, 10)
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.horizontal, SR.cardPadding)
            .srGlassCard(.paper)
            Text(DailyWords.scoring)
                .font(SR.Text.secondary(14))
                .foregroundStyle(SR.inkMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("daily-week")
    }
}

// MARK: - The question

/// "Who takes the longest in the shower?" and everybody to pick from. The
/// answers show once I have picked, as a bar behind each name.
struct DailyQuestionPage: View {
    let day: DailyGame
    @ObservedObject var store: DailyGameStore

    var body: some View {
        let question = day.question
        let hues = SR.PersonHue.assign(question.people.map(\.id))
        VStack(alignment: .leading, spacing: SR.sectionGap) {
            Text(question.text)
                .font(SR.Text.display(30))
                .foregroundStyle(SR.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("daily-question")
            VStack(spacing: 10) {
                ForEach(question.people) { person in
                    choice(person, tone: hues[person.id] ?? SR.accentInk)
                }
            }
            Text(footnote)
                .font(SR.Text.secondary())
                .foregroundStyle(SR.inkMuted)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("daily-verdict")
            if let problem = store.problem, day.word.done || store.input.isEmpty {
                WordRoomPill(text: problem, icon: "exclamationmark.circle.fill", tone: SR.error)
            }
            if let yesterday = day.yesterday { DailyYesterday(yesterday: yesterday) }
        }
    }

    private var footnote: String {
        guard let tally = day.question.tally else {
            switch day.question.answered {
            case 0: return "Pick anyone, yourself included. Answers show once you’ve picked."
            case 1: return "One person has answered. Pick someone to see who they said."
            default: return "\(day.question.answered) people have answered. Pick someone to see what they said."
            }
        }
        let verdict = DailyWords.verdict(tally) ?? ""
        return "\(verdict) You can change your mind until midnight."
    }

    private func choice(_ person: DailyGame.Person, tone: Color) -> some View {
        let mine = day.question.mine == person.id
        let votes = day.question.tally?.first { $0.id == person.id }?.votes ?? 0
        let total = max(1, day.question.tally?.reduce(0) { $0 + $1.votes } ?? 1)
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        return Button {
            Task { await store.vote(person.id) }
        } label: {
            HStack(spacing: 12) {
                GameInitial(name: person.name, tone: tone, side: 34)
                Text(person.id == day.meId ? "\(person.name) (you)" : person.name)
                    .font(SR.Text.title())
                    .foregroundStyle(SR.ink)
                Spacer(minLength: 8)
                if day.question.tally != nil {
                    Text("\(votes)")
                        .font(SR.Text.figure(20))
                        .foregroundStyle(votes > 0 ? SR.ink : SR.inkGhost)
                        .monospacedDigit()
                }
                if mine {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(tone)
                }
            }
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, minHeight: 58)
            .background {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        SR.surface.opacity(0.85)
                        if day.question.tally != nil {
                            tone.opacity(0.24)
                                .frame(width: geo.size.width * CGFloat(votes) / CGFloat(total))
                                .srAnimation(.snappy, value: votes)
                        }
                    }
                }
            }
            .clipShape(shape)
            .overlay(shape.strokeBorder(mine ? tone : SR.line, lineWidth: mine ? 2.5 : 1))
            .contentShape(shape)
        }
        .buttonStyle(WordRoomPressStyle(depth: 0.97))
        .disabled(store.working)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(person.name + (mine ? ", your pick" : "") + (day.question.tally == nil ? "" : ", \(votes) \(votes == 1 ? "vote" : "votes")"))
        .accessibilityAddTraits(mine ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("daily-pick-\(person.id)")
    }
}

struct DailyYesterday: View {
    let yesterday: DailyGame.Yesterday

    var body: some View {
        VStack(alignment: .leading, spacing: SR.cardGap) {
            SRSectionLabel(text: "Yesterday")
            VStack(alignment: .leading, spacing: 8) {
                Text(yesterday.question)
                    .font(SR.Text.title())
                    .foregroundStyle(SR.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text(DailyWords.verdict(yesterday.tally) ?? "Nobody answered.")
                    .font(SR.Text.secondary())
                    .foregroundStyle(SR.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text("The word was \(yesterday.word.uppercased()).")
                    .font(SR.Text.secondary())
                    .foregroundStyle(SR.inkMuted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(SR.cardPadding)
            .srGlassCard(.paper)
            .accessibilityElement(children: .combine)
        }
        .accessibilityIdentifier("daily-yesterday")
    }
}

// MARK: - On the Games page

/// Today's game, first on the Games page: how it stands, and one tap to it.
struct DailyGameCard: View {
    @ObservedObject var store: DailyGameStore
    let open: () -> Void

    var body: some View {
        if !store.missing {
            Button {
                SRHaptic.tap()
                open()
            } label: {
                HStack(spacing: 14) {
                    tiles
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Today’s game")
                            .font(SR.Text.display(22))
                            .foregroundStyle(SR.ink)
                        Text(DailyWords.card(store.day))
                            .font(SR.Text.secondary())
                            .foregroundStyle(SR.inkSecondary)
                            .multilineTextAlignment(.leading)
                            .lineLimit(3)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 4)
                    Image(systemName: store.day?.finished == true ? "checkmark.circle.fill" : "chevron.right")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(store.day?.finished == true ? SR.good : SR.inkMuted)
                        .accessibilityHidden(true)
                }
                .padding(SR.cardPadding)
                .frame(maxWidth: .infinity, alignment: .leading)
                .srGlassCard(.paper)
            }
            .buttonStyle(SRPressStyle())
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("games-daily")
        }
    }

    /// Four squares: my last guess's colours, or plain ones before a guess.
    private var tiles: some View {
        let marks = store.day?.word.guesses.last?.marks ?? []
        return VStack(spacing: 3) {
            ForEach(0..<2, id: \.self) { row in
                HStack(spacing: 3) {
                    ForEach(0..<2, id: \.self) { column in
                        let at = row * 2 + column
                        WordleTile(letter: nil, mark: at < marks.count ? marks[at] : [.correct, .absent, .present, .correct][at], side: 22)
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// "Beat the family": the best at each game played on one phone.
struct FamilyBestsStrip: View {
    let cards: [FamilyBests.Card]
    let open: (GameKind) -> Void

    var body: some View {
        if !cards.isEmpty {
            VStack(alignment: .leading, spacing: SR.cardGap) {
                SRSectionLabel(text: "Beat the family")
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(cards) { card in
                            if let kind = GameKind(rawValue: card.game) { tile(card, kind: kind) }
                        }
                    }
                    .padding(.horizontal, SR.gutter)
                    .padding(.vertical, 8)
                }
                .padding(.horizontal, -SR.gutter)
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("games-bests")
        }
    }

    private func tile(_ card: FamilyBests.Card, kind: GameKind) -> some View {
        Button {
            SRHaptic.tap()
            open(kind)
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                Label(kind.title, systemImage: kind.icon)
                    .font(SR.Text.secondary())
                    .foregroundStyle(SR.inkSecondary)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    if card.leading {
                        Image(systemName: "crown.fill")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(SR.warn)
                            .accessibilityHidden(true)
                    }
                    Text(card.leader)
                        .font(SR.Text.title(18))
                        .foregroundStyle(SR.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                Text(card.me)
                    .font(SR.Text.secondary(14))
                    .foregroundStyle(SR.inkMuted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .padding(14)
            .frame(width: 188, alignment: .leading)
            .srGlassCard(.paper)
        }
        .buttonStyle(SRPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("games-best-\(card.game)")
    }
}

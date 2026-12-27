import SwiftUI

// The top of the Games tab, drawn: who is waiting on you, and the line ending
// at the shelves. `GamesLine` decides what is said.

extension GamesLine.Invite {
    init(_ invite: GameInvite) {
        self.init(game: GameNames.title(invite.game), host: invite.hostName, players: invite.players,
                  difficulty: GameDifficulty.label(for: invite.difficulty))
    }
}

extension GamesLine.Room {
    /// `now` is the site's clock, epoch ms: a deadline is the site's too.
    init(_ room: GameRoomSummary, atServer now: Double?) {
        var left: String?
        if let due = room.dueAt, let now { left = GameDeadline.left(until: due, atServer: now) }
        self.init(game: GameNames.title(room.game), host: room.hostName, stage: Self.stage(room.phase), mine: room.myTurn,
                  tells: room.durable && room.phase != .lobby, county: room.game == GameKind.hometowns.rawValue, left: left,
                  waitingFor: room.waitingFor, summary: room.summary)
    }

    private static func stage(_ phase: GamePhase) -> Stage {
        switch phase {
        case .lobby: return .lobby
        case .countdown, .armed, .result, .playing, .question, .reveal, .show, .input, .review: return .playing
        case .finished: return .finished
        case .closed: return .closed
        case .unknown: return .unknown
        }
    }
}

/// The sentence, the invitations, the games you are in and, for a parent, the
/// lobbies they may close; then where the shelves start. Not lazy: the line is
/// one path through every stop.
struct GamesTop: View {
    @ObservedObject var store: GamesStore
    /// What the strip holds the shelves to, or how many games there are.
    let shelf: String
    let close: (GameOpenLobby) -> Void
    @EnvironmentObject private var router: Router

    var body: some View {
        let now = store.serverNow()
        VStack(alignment: .leading, spacing: 0) {
            SRLead(sentence: GamesLine.sentence(known: store.lobby != nil, invites: store.invites.map(GamesLine.Invite.init),
                                                rooms: store.yourGames.map { GamesLine.Room($0, atServer: now) }),
                   identifier: "games-sentence")
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, SRLine.trailing)
                .padding(.top, 12)
                .padding(.bottom, 14)
            VStack(spacing: 0) {
                ForEach(store.invites) { invite in
                    GameInviteStop(invite: invite, busy: store.busy == invite.roomId, serverNow: { store.serverNow() },
                                   join: { join(invite) }, decline: { decline(invite) })
                }
            }
            .id("games-invites")
            VStack(spacing: 0) {
                // My move first, then the most recently changed: a game played
                // over days comes back here to resume.
                ForEach(store.yourGames) { room in
                    GameRoomStop(room: room, serverNow: { store.serverNow() }) {
                        router.push(GameRoomRef(id: room.id, game: room.game), on: .games)
                    }
                }
            }
            .id("games-rooms")
            if store.isParent && !store.openLobbies.isEmpty {
                SRLineHeading(text: "Lobbies a parent can close")
                ForEach(store.openLobbies) { lobby in
                    GameLobbyStop(lobby: lobby, busy: store.busy == lobby.id) { close(lobby) }
                }
            }
            shelves
        }
        .srLine([SR.Hue.games.onPage, SR.accent, SR.Hue.trips.onPage])
    }

    /// The end of the line, with the shelves under it. The delivery note is
    /// here because this is where somebody is about to invite the family.
    private var shelves: some View {
        SRLineRow(mark: .ring(SR.Hue.games.onPage)) {
            VStack(alignment: .leading, spacing: 1) {
                SRStopWords(title: "Something to play", detail: shelf, detailLines: 2)
                Text(store.loading && store.lobby == nil ? "Checking for invites…" : "Everyone you invite gets a notification.")
                    .font(SR.Text.secondary(14))
                    .foregroundStyle(SR.inkMuted)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("games-delivery-note")
            }
        }
        .accessibilityElement(children: .contain)
        .id("games-play")
    }

    private func join(_ invite: GameInvite) {
        Task {
            if await store.join(invite) {
                SRHaptic.ok()
                router.push(GameRoomRef(id: invite.roomId, game: invite.game), on: .games)
            } else {
                SRHaptic.bad()
            }
        }
    }

    private func decline(_ invite: GameInvite) {
        Task { await store.decline(invite) }
    }
}

// MARK: - An invitation

/// Who asked, who is in, how long it stays open, and the two answers.
private struct GameInviteStop: View {
    let invite: GameInvite
    let busy: Bool
    /// The site's clock, for "2:41 to join".
    let serverNow: () -> Double?
    let join: () -> Void
    let decline: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        SRLineRow(mark: .symbol(GamesArt.icon(invite.game), GamesArt.hue(invite.game)), alignment: .top) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top, spacing: 13) {
                    VStack(alignment: .leading, spacing: 1) {
                        SRStopWords(title: GameNames.title(invite.game), detail: GamesLine.detail(.init(invite)), titleLines: 2, detailLines: 3)
                        if let about = invite.about {
                            Text(about)
                                .font(SR.Text.secondary(14))
                                .foregroundStyle(SR.accentInk)
                                .fixedSize(horizontal: false, vertical: true)
                                .accessibilityIdentifier("games-invite-about-\(invite.roomId)")
                        }
                        if typeSize.isAccessibilitySize { closes }
                    }
                    Spacer(minLength: 0)
                    if !typeSize.isAccessibilitySize { closes }
                }
                answers
            }
            .padding(.top, 4)
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("games-invite-\(invite.roomId)")
    }

    /// Ticks: the deadline is minutes.
    @ViewBuilder
    private var closes: some View {
        if let end = invite.expiresAt {
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                if let now = serverNow() {
                    let left = Int(((end - now) / 1000).rounded(.down))
                    // Under the words at the largest sizes, so flush with them.
                    VStack(alignment: typeSize.isAccessibilitySize ? .leading : .trailing, spacing: 0) {
                        Text(GamesPagePlan.clock(left))
                            .font(SRType.rounded(18, .heavy, .headline).monospacedDigit())
                            .foregroundStyle(left < 30 ? SR.error : SR.ink)
                        Text("to join")
                            .font(SR.Text.mono())
                            .foregroundStyle(SR.inkMuted)
                    }
                    .fixedSize()
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(GamesPagePlan.closesLine(secondsLeft: left))
                }
            }
        }
    }

    private var answers: some View {
        HStack(spacing: 10) {
            Button {
                SRHaptic.tap()
                join()
            } label: { SRAnswer(title: "Join", ink: SR.paper, fill: SR.accent, busy: busy) }
                .buttonStyle(SRPressStyle())
                .accessibilityLabel("Join \(GameNames.title(invite.game))")
                .accessibilityIdentifier("games-invite-join-\(invite.roomId)")
            Button {
                SRHaptic.select()
                decline()
            } label: { SRAnswer(title: "Decline") }
                .buttonStyle(SRPressStyle())
                .accessibilityIdentifier("games-invite-decline-\(invite.roomId)")
        }
        .disabled(busy)
    }
}

// MARK: - A game I am in

/// One to go back to: whose move it is, or who it waits for.
private struct GameRoomStop: View {
    let room: GameRoomSummary
    /// The site's clock, for "21 h left".
    let serverNow: () -> Double?
    let open: () -> Void

    var body: some View {
        // A Button onto the tab's path, not a NavigationLink: the link under
        // an interactive glass card never received the tap in CI.
        Button {
            SRHaptic.tap()
            open()
        } label: {
            // Once a minute: the deadline is hours, not seconds.
            TimelineView(.periodic(from: .now, by: 60)) { _ in
                let words = GamesLine.words(.init(room, atServer: serverNow()))
                SRStopRow(stop: SRStop(mark: .symbol(GamesArt.icon(room.game), GamesArt.hue(room.game)), title: GameNames.title(room.game),
                                       detail: words.detail, figure: words.figure, figureColour: words.mine ? SR.accent : SR.inkMuted,
                                       titleLines: 2, detailLines: 2))
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Resume")
        .accessibilityIdentifier("games-room-\(room.id)")
    }
}

// MARK: - A lobby a parent may close

/// Not started yet: whose, who is in, who is asked, and Close.
private struct GameLobbyStop: View {
    let lobby: GameOpenLobby
    let busy: Bool
    let close: () -> Void

    var body: some View {
        SRLineRow(mark: .symbol(GamesArt.icon(lobby.game), GamesArt.hue(lobby.game))) {
            HStack(spacing: 13) {
                SRStopWords(title: title, detail: detail, titleLines: 2, detailLines: 2)
                Spacer(minLength: 0)
                Button {
                    SRHaptic.tap()
                    close()
                } label: { SRAnswer(title: "Close", ink: SR.error, busy: busy) }
                    .buttonStyle(SRPressStyle())
                    .disabled(busy)
                    .accessibilityLabel("Close \(lobby.hostName)’s \(GameNames.title(lobby.game)) lobby")
                    .accessibilityIdentifier("games-close-\(lobby.id)")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("games-open-lobby-\(lobby.id)")
    }

    private var title: String {
        let game = GameNames.title(lobby.game)
        return lobby.mine ? "\(game), and you’re in it" : "\(lobby.hostName)’s \(game)"
    }

    /// "Sam and Robin in, Kit asked".
    private var detail: String {
        let inside = lobby.players.isEmpty ? "Nobody in yet" : "\(GameNames.list(lobby.players)) in"
        return lobby.invited.isEmpty ? inside : "\(inside), \(GameNames.list(lobby.invited)) asked"
    }
}

import SwiftUI
import UIKit

/// Sky Hop: a hopper that never stops bouncing, platforms all the way up,
/// and a card before and after each climb. Played on this phone, offline.
/// Pushed on the Games stack by `PhysicsGameScreen`.
struct SkyHopScreen: View {
    @StateObject private var game = SkyHopGame()
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            SkyHopBackdrop()
            playArea
            cardLayer
        }
        .animation(reduceMotion ? nil : .snappy(duration: 0.25), value: game.stage)
        .navigationTitle(GameKind.skyHop.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { game.pause() }
        }
        .onChange(of: game.stage) { _, stage in announce(stage) }
        .onDisappear { game.leave() }
        .accessibilityIdentifier("sky-hop-screen")
    }

    // MARK: - The climb

    private var playing: Bool { game.stage == .playing }

    private var playArea: some View {
        VStack(spacing: 10) {
            SkyHopStrip(board: game.board, playing: playing) { game.pause() }
            sky
        }
        .padding(.horizontal, 12)
        .padding(.top, 6)
        .padding(.bottom, 8)
        // Behind a card the sky is scenery: VoiceOver reads the card.
        .accessibilityHidden(!playing)
    }

    private var sky: some View {
        SkyHopSkyView(clock: game.clock, game: game, calm: reduceMotion)
            .aspectRatio(CGFloat(SkyHopRules.width / SkyHopRules.viewHeight), contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(alignment: .bottom) { arrows }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay { steering }
    }

    @ViewBuilder
    private var arrows: some View {
        if playing && game.showsButtons {
            HStack {
                SkyHopArrow(icon: "arrow.left")
                Spacer(minLength: 0)
                SkyHopArrow(icon: "arrow.right")
            }
            .padding(14)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    @ViewBuilder
    private var steering: some View {
        if playing {
            if game.showsButtons {
                SkyHopTouchPad(game: game).holdingSwipeBack()
            } else {
                Color.clear.holdingSwipeBack().allowsHitTesting(false)
            }
        }
    }

    // MARK: - Cards

    @ViewBuilder
    private var cardLayer: some View {
        switch game.stage {
        case .intro:
            SkyHopCardFrame { SkyHopIntroCard(game: game) }
        case .paused:
            SkyHopCardFrame { SkyHopPauseCard(game: game) }
        case .over:
            if let result = game.result {
                SkyHopCardFrame { SkyHopOverCard(game: game, result: result) }
            }
        case .playing:
            EmptyView()
        }
    }

    /// VoiceOver hears how the climb went without hunting for it.
    private func announce(_ stage: SkyHopGame.Stage) {
        guard stage == .over, let result = game.result else { return }
        let start = result.newBest ? "New best." : "Climb over."
        let words = "\(start) \(result.score) points, \(result.metres) metres up."
        UIAccessibility.post(notification: .announcement, argument: words)
    }
}

/// Night sky behind the play area, whatever the phone's colours.
struct SkyHopBackdrop: View {
    var body: some View {
        LinearGradient(colors: [SkyHopPaint.backTop, SkyHopPaint.backFoot], startPoint: .top, endPoint: .bottom)
            .ignoresSafeArea()
            .accessibilityHidden(true)
    }
}

/// A faint arrow in a bottom corner, to say where to press.
struct SkyHopArrow: View {
    let icon: String

    var body: some View {
        Image(systemName: icon)
            .font(.title2.weight(.bold))
            .foregroundStyle(Color.white.opacity(0.8))
            .frame(width: 64, height: 64)
            .background(Circle().fill(Color.black.opacity(0.22)))
    }
}

/// Height, stars, what you are carrying, and Pause.
struct SkyHopStrip: View {
    @ObservedObject var board: SkyHopBoard
    let playing: Bool
    let onPause: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            Text("\(board.hud.metres) m")
                .font(SR.Text.figure(28))
                .foregroundStyle(Color.white)
                .lineLimit(1)
                .accessibilityLabel("\(board.hud.metres) metres up")
                .accessibilityIdentifier("sky-hop-height")
            stars
            Spacer(minLength: 0)
            carrying
            pauseButton
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .padding(.horizontal, 4)
    }

    private var stars: some View {
        HStack(spacing: 4) {
            Image(systemName: "star.fill")
                .font(.subheadline)
                .foregroundStyle(SkyHopPaint.gold)
            Text("\(board.hud.stars)")
                .font(SR.Text.title())
                .monospacedDigit()
                .foregroundStyle(Color.white)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(board.hud.stars == 1 ? "1 star" : "\(board.hud.stars) stars")
    }

    private var carrying: some View {
        HStack(spacing: 8) {
            if board.hud.boots > 0 {
                Label("\(board.hud.boots)", systemImage: SkyHopPaint.icon(.boots))
                    .labelStyle(.titleAndIcon)
                    .accessibilityLabel("Spring boots, \(board.hud.boots) hops left")
            }
            if board.hud.balloon {
                Image(systemName: SkyHopPaint.icon(.balloon)).accessibilityLabel("Balloon")
            }
            if board.hud.shield {
                Image(systemName: SkyHopPaint.icon(.shield)).accessibilityLabel("Shield")
            }
        }
        .font(SR.Text.title())
        .foregroundStyle(Color.white)
    }

    private var pauseButton: some View {
        Button {
            SRHaptic.tap()
            onPause()
        } label: {
            Image(systemName: "pause.fill")
                .font(.title3.weight(.bold))
                .foregroundStyle(Color.white)
                .frame(width: 48, height: 48)
                .background(Circle().fill(Color.white.opacity(0.16)))
                .contentShape(Circle())
        }
        .buttonStyle(SRPressStyle())
        .disabled(!playing)
        .opacity(playing ? 1 : 0.4)
        .accessibilityLabel("Pause")
        .accessibilityIdentifier("sky-hop-pause")
    }
}

import SwiftUI

// The cards over the sky: before a climb, on pause and at the end.

/// Shades the sky and sits a card at the foot of the screen. Too tall for the
/// phone (large text), it scrolls rather than lose its buttons.
struct SkyHopCardFrame<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.35)
                .ignoresSafeArea()
                .accessibilityHidden(true)
            ViewThatFits(in: .vertical) {
                padded
                ScrollView { padded }
                    .scrollBounceBehavior(.basedOnSize)
            }
        }
        .transition(.opacity)
    }

    private var padded: some View {
        content
            .frame(maxWidth: 480)
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 12)
    }
}

/// A card's kicker.
struct SkyHopKicker: View {
    let text: String
    var colour: Color = SR.accent

    var body: some View {
        Text(text.uppercased())
            .font(SR.Text.label())
            .tracking(SR.inkKickerTracking)
            .foregroundStyle(colour)
    }
}

/// A card's button, full width.
struct SkyHopButton: View {
    let title: String
    let icon: String
    let id: String
    var weight: SRButtonWeight = .regular
    let action: () -> Void

    var body: some View {
        Button {
            SRHaptic.tap()
            action()
        } label: {
            SRButtonLabel(title: title, icon: icon, fill: true)
                .frame(minHeight: 48)
        }
        .srButton(weight)
        .controlSize(.large)
        .accessibilityIdentifier(id)
    }
}

/// One of two side by side: the mode, or the way to steer.
struct SkyHopChoice: View {
    let title: String
    let icon: String
    let selected: Bool
    let id: String
    let action: () -> Void

    var body: some View {
        Button {
            SRHaptic.select()
            action()
        } label: {
            label
        }
        .buttonStyle(SRPressStyle())
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? AccessibilityTraits([.isButton, .isSelected]) : .isButton)
        .accessibilityIdentifier(id)
    }

    private var label: some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
            Text(title)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .font(SR.Text.title(15))
        .foregroundStyle(selected ? SR.accent : SR.inkSecondary)
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, minHeight: 50)
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(selected ? SR.accent : SR.inkGhost, lineWidth: selected ? 2 : 1)
        }
        .contentShape(Rectangle())
    }
}

/// Tilt or buttons, where the phone can do both. Remembered.
struct SkyHopSteeringPicker: View {
    @ObservedObject var game: SkyHopGame

    var body: some View {
        if game.tiltAvailable && !game.scripted {
            HStack(spacing: 8) {
                ForEach(SkyHopSteering.allCases) { steering in
                    SkyHopChoice(title: steering.title, icon: steering.icon,
                                 selected: game.records.steering == steering, id: "sky-hop-\(steering.rawValue)") {
                        game.choose(steering)
                    }
                }
            }
        }
    }
}

/// Before a climb: how to play, which sky, how to steer, and Play.
struct SkyHopIntroCard: View {
    @ObservedObject var game: SkyHopGame

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            rules
            modes
            SkyHopSteeringPicker(game: game)
            SkyHopButton(title: "Play", icon: "play.fill", id: "sky-hop-start", weight: .prominent) { game.play() }
        }
        .padding(SR.cardPadding)
        .srGlassCard(.paper)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("sky-hop-intro")
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            SkyHopKicker(text: GameKind.skyHop.title)
            Text("How high can you get?")
                .font(SR.Text.display(22))
                .foregroundStyle(SR.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
        }
    }

    private var rules: some View {
        VStack(alignment: .leading, spacing: 8) {
            SkyHopRule(icon: "arrow.left.and.right", text: steeringRule)
            SkyHopRule(icon: "arrow.up", text: "Your hopper bounces by itself. Grey platforms crumble, pink ones are springs.")
            SkyHopRule(icon: "cloud.bolt.fill", text: "Fall off the bottom or touch a storm cloud and the climb is over.")
        }
    }

    private var steeringRule: String {
        let how = game.showsButtons ? "Hold the left or right of the screen to steer." : "Tilt the phone to steer."
        return "\(how) Go off one side and you come back on the other."
    }

    private var modes: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                ForEach(SkyHopMode.allCases) { mode in
                    SkyHopChoice(title: mode.title, icon: mode.icon, selected: game.mode == mode,
                                 id: "sky-hop-mode-\(mode.rawValue)") {
                        game.choose(mode)
                    }
                }
            }
            Text(modeLine)
                .font(SR.Text.secondary())
                .foregroundStyle(SR.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var modeLine: String {
        let best = game.best.score
        guard best > 0 else { return game.mode.line }
        let whose = game.mode == .today ? "Your best today" : "Your best"
        return "\(game.mode.line) \(whose): \(best)."
    }
}

/// A line of the rules, with its picture.
struct SkyHopRule: View {
    let icon: String
    let text: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: icon)
                .font(.footnote.weight(.bold))
                .foregroundStyle(SR.accent)
                .frame(width: 22)
                .accessibilityHidden(true)
            Text(text)
                .font(SR.Text.secondary())
                .foregroundStyle(SR.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Mid-climb, everything stopped.
struct SkyHopPauseCard: View {
    @ObservedObject var game: SkyHopGame

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SkyHopKicker(text: "Paused")
            Text("\(game.run.metres) metres up")
                .font(SR.Text.display(22))
                .foregroundStyle(SR.ink)
                .accessibilityAddTraits(.isHeader)
            SkyHopSteeringPicker(game: game)
            SkyHopButton(title: "Carry on", icon: "play.fill", id: "sky-hop-resume", weight: .prominent) { game.resume() }
            HStack(spacing: 10) {
                SkyHopButton(title: "Restart", icon: "arrow.counterclockwise", id: "sky-hop-restart") { game.play() }
                SkyHopButton(title: "Menu", icon: "slider.horizontal.3", id: "sky-hop-menu") { game.menu() }
            }
        }
        .padding(SR.cardPadding)
        .srGlassCard(.paper)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("sky-hop-paused")
    }
}

/// The end of a climb: the score against the best, and straight back up.
struct SkyHopOverCard: View {
    let game: SkyHopGame
    let result: SkyHopResult

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SkyHopKicker(text: result.newBest ? "New best" : "Climb over", colour: result.newBest ? SR.good : SR.accent)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("\(result.score)")
                    .font(SR.Text.figure(44))
                    .foregroundStyle(SR.ink)
                Text(result.score == 1 ? "point" : "points")
                    .font(SR.Text.title())
                    .foregroundStyle(SR.inkSecondary)
            }
            .accessibilityElement(children: .combine)
            Text(tally)
                .font(SR.Text.secondary())
                .foregroundStyle(SR.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                SkyHopButton(title: "Again", icon: "arrow.counterclockwise", id: "sky-hop-again", weight: .prominent) { game.play() }
                SkyHopButton(title: "Menu", icon: "slider.horizontal.3", id: "sky-hop-over-menu") { game.menu() }
            }
        }
        .padding(SR.cardPadding)
        .srGlassCard(.paper)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("sky-hop-over")
    }

    private var tally: String {
        let stars = result.stars == 1 ? "1 star" : "\(result.stars) stars"
        let how = result.zapped ? "A storm cloud got you" : "You fell"
        let place = result.mode == .today ? "today" : "in Endless"
        return "\(how) at \(result.metres) metres, with \(stars) at \(SkyHopRules.starPoints) points each. Best \(place): \(result.best)."
    }
}

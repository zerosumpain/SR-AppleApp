import SwiftUI

/// This phone's end of Stick Together: the world run on between the host's
/// views (`StickTogetherPredictor`), and the buttons sent to the host when
/// they change.
///
/// It has no timer of its own. The stage's `TimelineView` asks for a picture
/// each frame while the level is being played, and that is the only thing
/// that moves the world on.
final class StickTogetherEngine: ObservableObject {
    /// The buttons this phone is holding, for the pad to light up.
    @Published private(set) var buttons = 0

    private var predictor = StickTogetherPredictor()
    private var clock = OfflineHostClock.host
    private var send: ((StickTogetherRules.Action) -> Void)?
    /// I am in the match, and it is still being played.
    private var taking = false

    /// A view has come from the host.
    func hear(_ view: StickTogetherRules.PlayerView, clock: OfflineHostClock,
              send: @escaping (StickTogetherRules.Action) -> Void) {
        self.clock = clock
        self.send = send
        taking = view.seat != nil && (view.phase == .playing || view.phase == .cleared)
        predictor.hear(view, now: clock.now())
    }

    func set(clock: OfflineHostClock) {
        self.clock = clock
    }

    /// The buttons under the fingers now. Only a change is sent.
    func touch(_ next: Int) {
        guard next != buttons else { return }
        buttons = next
        guard taking else { return }
        let number = predictor.press(next, now: clock.now())
        send?(.hold(buttons: next, number: number))
    }

    /// "Still here", with what is held now: it also puts right a change the
    /// host never got, because it carries the newest number.
    func stillHere() {
        guard taking else { return }
        send?(.hold(buttons: buttons, number: predictor.number))
    }

    /// The picture for this frame.
    func picture() -> StickTogetherPicture? {
        predictor.advance(to: clock.now())
        guard let world = predictor.world else { return nil }
        return StickTogetherPicture(world: world, places: predictor.places)
    }
}

/// What the stage draws: a world, and where each blob is to be drawn in it.
struct StickTogetherPicture {
    let world: StickTogetherWorld
    let places: [StickTogetherPredictor.Drift]
}

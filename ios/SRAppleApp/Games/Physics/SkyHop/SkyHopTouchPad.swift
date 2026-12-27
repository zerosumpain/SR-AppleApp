import SwiftUI
import UIKit

/// The buttons: the whole play area, split down the middle. Hold the left to
/// go left and the right to go right. The latest finger down wins, so thumbs
/// can swap over without a gap, and a finger that slides across changes side.
///
/// UIKit, as Pinball's is: a SwiftUI gesture follows only one finger.
struct SkyHopTouchPad: UIViewRepresentable {
    let game: SkyHopGame

    func makeUIView(context: Context) -> SkyHopTouchView {
        let view = SkyHopTouchView()
        view.game = game
        return view
    }

    func updateUIView(_ view: SkyHopTouchView, context: Context) {
        view.game = game
    }
}

final class SkyHopTouchView: UIView {
    weak var game: SkyHopGame?
    /// The fingers down, oldest first.
    private var fingers: [UITouch] = []

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isOpaque = false
        isMultipleTouchEnabled = true
        isAccessibilityElement = true
        accessibilityTraits = [.allowsDirectInteraction]
        accessibilityLabel = "Steering"
        accessibilityHint = "Hold the left or right side to steer."
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        fingers.append(contentsOf: touches)
        refresh()
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        refresh()
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        lift(touches)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        lift(touches)
    }

    private func lift(_ touches: Set<UITouch>) {
        fingers.removeAll { touches.contains($0) }
        refresh()
    }

    private func refresh() {
        guard let latest = fingers.last else {
            game?.hold(0)
            return
        }
        game?.hold(latest.location(in: self).x < bounds.midX ? -1 : 1)
    }
}

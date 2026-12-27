import Foundation

/// Where the three buttons are along the pad, and which are down for a set
/// of fingers. Kept apart from the view so a test can hold it to it.
enum StickTogetherPad {
    /// Shares of the pad's width: left, right, and the rest is jump.
    static let arrowShare = 0.27
    /// The space between two buttons, points.
    static let gap = 8.0

    /// The buttons under fingers at `xs`, on a pad `width` wide. A thumb that
    /// slides from one arrow to the other changes direction without lifting;
    /// a finger on each arrow cancels out, as pressing both keys does.
    static func buttons(at xs: [Double], width: Double) -> Int {
        guard width > 0 else { return 0 }
        var down = 0
        for x in xs {
            let share = x / width
            if share < arrowShare {
                down |= StickTogetherWorld.left
            } else if share < arrowShare * 2 {
                down |= StickTogetherWorld.right
            } else {
                down |= StickTogetherWorld.jump
            }
        }
        return down
    }
}

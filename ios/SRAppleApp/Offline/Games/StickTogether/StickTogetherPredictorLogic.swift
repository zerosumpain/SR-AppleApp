import Foundation

/// What one phone draws between the host's views.
///
/// It takes each view's world as the truth, puts back the button changes the
/// host had not heard of when it sent it, and runs the same steps forward to
/// now. The WHOLE world is run on, not only this phone's blob: a blob that
/// rides on a head, hangs on a rope or leans on a block cannot be guessed on
/// its own. Everyone else is assumed to go on doing what they were doing,
/// which is right except in the moment they change their mind; the
/// correction then is eased in over a tenth of a second.
///
/// `lead` is how far ahead of the host's clock this phone plays: a press
/// takes that long to reach the host, so it takes effect here at the step it
/// will take effect there. It is learnt from the steps the host reports.
struct StickTogetherPredictor: Equatable {
    struct Press: Equatable {
        let number: Int
        let buttons: Int
        /// The step it takes effect here.
        let step: Int
    }

    struct Drift: Equatable {
        var x: Double = 0
        var y: Double = 0
    }

    /// No further ahead of the last view than this: about a second of
    /// silence, and then the picture waits for the host.
    static let furthest = 50
    static let mostLead: Double = 14
    /// How much of a correction is left after one step.
    static let easing = 0.82
    /// A jump longer than this is somewhere new, not a correction.
    static let teleport: Double = 2500

    private(set) var world: StickTogetherWorld?
    /// The world one step ago, for drawing between the two.
    private(set) var last: StickTogetherWorld?
    private(set) var lead: Double = 0
    private(set) var number = 0
    private(set) var drift: [Drift] = []
    /// How far between `last` and `world` the picture is, 0...1.
    private(set) var part: Double = 1
    private var truth: StickTogetherWorld?
    private var epoch = 0
    private var seat: Int?
    private var running = false
    private var pending: [Press] = []

    // MARK: - Hearing from the host

    /// A view has arrived, and it is `now` on the host's clock.
    mutating func hear(_ view: StickTogetherRules.PlayerView, now: Double) {
        let sameGo = truth?.level == view.world.level && epoch == view.epoch
        let before = sameGo && running ? places : []
        let taken = pending.filter { $0.number <= view.number }
        // How late was the newest of my presses, against what I guessed?
        if sameGo, let press = taken.last, press.number == view.number {
            let late = Double(view.step - press.step)
            lead = min(Self.mostLead, max(0, lead + late * 0.3))
        }
        pending.removeAll { $0.number <= view.number }
        if !sameGo {
            pending = pending.map { Press(number: $0.number, buttons: $0.buttons, step: 0) }
        }
        // A phone back from a restart carries on from the host's count.
        number = max(number, view.number)
        seat = view.seat
        epoch = view.epoch
        truth = view.world
        running = view.phase == .playing
        world = view.world
        last = view.world
        part = 1
        guard running else {
            drift = view.world.blobs.map { _ in Drift() }
            return
        }
        run(to: goal(now))
        let after = places
        if before.count == after.count {
            drift = zip(before, after).map { old, new in
                let x = old.x - new.x
                let y = old.y - new.y
                return abs(x) + abs(y) > Self.teleport ? Drift() : Drift(x: x, y: y)
            }
        } else {
            drift = after.map { _ in Drift() }
        }
    }

    // MARK: - My buttons

    /// My buttons have changed. Returns the number to send with them.
    mutating func press(_ buttons: Int, now: Double) -> Int {
        number += 1
        let step = max(world?.steps ?? 0, Int(goal(now).rounded(.down)))
        pending.append(Press(number: number, buttons: buttons, step: step))
        // A link that is down for long must not make this grow for ever.
        if pending.count > 60 { pending.removeFirst(pending.count - 60) }
        return number
    }

    // MARK: - Moving on

    /// Bring the picture up to `now` on the host's clock.
    mutating func advance(to now: Double) {
        guard running, let world else { return }
        let from = world.steps
        run(to: goal(now))
        let steps = (self.world?.steps ?? from) - from
        guard steps > 0 else { return }
        let left = pow(Self.easing, Double(steps))
        drift = drift.map { Drift(x: $0.x * left, y: $0.y * left) }
    }

    /// Where to draw each blob, in world units: between the last two steps,
    /// plus whatever is left of the last correction.
    var places: [Drift] {
        guard let world else { return [] }
        return world.blobs.indices.map { index in
            let to = world.blobs[index]
            let from = last.map { $0.blobs[index] } ?? to
            let far = abs(to.x - from.x) + abs(to.y - from.y) > 1000
            let share = far ? 1 : part
            let off = drift.indices.contains(index) ? drift[index] : Drift()
            return Drift(x: Double(from.x) + Double(to.x - from.x) * share + off.x,
                         y: Double(from.y) + Double(to.y - from.y) * share + off.y)
        }
    }

    private func goal(_ now: Double) -> Double {
        let furthest = Double((truth?.steps ?? 0) + Self.furthest)
        return max(0, min(StickTogetherRules.step(at: now, epoch: epoch) + lead, furthest))
    }

    private mutating func run(to goal: Double) {
        guard var world else { return }
        let target = Int(goal.rounded(.up))
        while world.steps < target, !world.won {
            if let seat {
                for press in pending where press.step == world.steps || (press.step < world.steps && world.steps == truth?.steps) {
                    world.hold(seat, press.buttons)
                }
            }
            last = world
            world.step()
        }
        self.world = world
        part = min(1, max(0, 1 - (Double(world.steps) - goal)))
    }
}

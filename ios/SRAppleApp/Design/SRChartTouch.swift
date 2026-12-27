import Charts
import SwiftUI
import UIKit

extension View {
    /// A finger reads a chart along its x axis, as `chartXSelection` has it,
    /// but a swipe that starts on the chart is still the page's.
    ///
    /// Apple's own takes a finger as soon as it lands, and in an app built with
    /// the iOS 26 SDK the page then does not scroll under it: a page of charts
    /// stuck wherever a thumb came down on one. Here a tap reads the chart, a
    /// finger drawn sideways does, and so does one held still for a moment. Up
    /// or down, it is the page's.
    ///
    /// What was read stays for a few seconds once the finger has gone, and then
    /// `touched` is nil again. Goes on after whatever sets the chart's size.
    func srChartTouch<Value: Plottable>(_ touched: Binding<Value?>) -> some View {
        chartOverlay { chart in
            GeometryReader { room in
                SRFinger { finger in
                    guard let finger else {
                        touched.wrappedValue = nil
                        return
                    }
                    guard let plot = chart.plotFrame else { return }
                    // Off either end it goes on reading the day at that end.
                    let across = room[plot]
                    let x = min(max(finger.x - across.minX, 0.5), max(across.width - 0.5, 0.5))
                    let read: Value? = chart.nearest(x)
                    if let read { touched.wrappedValue = read }
                }
            }
        }
    }
}

extension View {
    /// The same finger, on something drawn by hand: where it is, and nil once
    /// it has been gone for a few seconds.
    func srFinger(_ moved: @escaping (CGPoint?) -> Void) -> some View {
        overlay { SRFinger(moved: moved) }
    }
}

private extension ChartProxy {
    /// What is at `x`. Between two columns there may be nothing: the nearer of
    /// them, then.
    func nearest<Value: Plottable>(_ x: CGFloat) -> Value? {
        for off in stride(from: CGFloat(0), through: 24, by: 2) {
            if let left = self.value(atX: x - off, as: Value.self) { return left }
            if let right = self.value(atX: x + off, as: Value.self) { return right }
        }
        return nil
    }
}

/// Where a finger is on what this is laid over; nil once it has been gone for a
/// few seconds.
private struct SRFinger: UIViewRepresentable {
    let moved: (CGPoint?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(moved) }

    func makeUIView(context: Context) -> UIView {
        let view = UIView(), reader = context.coordinator
        view.backgroundColor = .clear
        view.isAccessibilityElement = false
        let drawn = UIPanGestureRecognizer(target: reader, action: #selector(Coordinator.read))
        drawn.maximumNumberOfTouches = 1
        let held = UILongPressGestureRecognizer(target: reader, action: #selector(Coordinator.read))
        held.minimumPressDuration = 0.25
        let tapped = UITapGestureRecognizer(target: reader, action: #selector(Coordinator.read))
        let all: [UIGestureRecognizer] = [drawn, held, tapped]
        for finger in all {
            finger.delegate = reader
            view.addGestureRecognizer(finger)
        }
        return view
    }

    func updateUIView(_ view: UIView, context: Context) { context.coordinator.moved = moved }

    @MainActor
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var moved: (CGPoint?) -> Void
        private var fading: Task<Void, Never>?

        init(_ moved: @escaping (CGPoint?) -> Void) { self.moved = moved }

        @objc func read(_ finger: UIGestureRecognizer) {
            fading?.cancel()
            switch finger.state {
            case .began, .changed:
                moved(finger.location(in: finger.view))
            case .ended:
                // All there is of a tap; a drag has been here already.
                if finger is UITapGestureRecognizer { moved(finger.location(in: finger.view)) }
                fade()
            default:
                moved(nil)
            }
        }

        private func fade() {
            fading = Task { [weak self] in
                try? await Task.sleep(for: .seconds(4))
                if !Task.isCancelled { self?.moved(nil) }
            }
        }

        /// Drawn sideways, or not at all: anything steeper is a scroll.
        func gestureRecognizerShouldBegin(_ finger: UIGestureRecognizer) -> Bool {
            guard let drawn = finger as? UIPanGestureRecognizer else { return true }
            let going = drawn.velocity(in: drawn.view)
            return abs(going.x) > abs(going.y)
        }

        /// The finger that stops a page on its way is the page's.
        func gestureRecognizer(_ finger: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            var above = finger.view?.superview
            while let view = above {
                if let page = view as? UIScrollView, page.isDecelerating { return false }
                above = view.superview
            }
            return true
        }

        /// Since iOS 26 a rightward drag anywhere on a page goes back. Not one
        /// along a chart: that waits to see whether this is reading it. A drag
        /// from the very edge still goes back, and a scroll waits for nothing.
        func gestureRecognizer(_ finger: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
            guard finger is UIPanGestureRecognizer, let chart = finger.view else { return false }
            if #available(iOS 26.0, *), other === SwipeBackHold.navigationController(above: chart)?.interactiveContentPopGestureRecognizer { return true }
            return other is UIPanGestureRecognizer && !(other.view is UIScrollView) && !(other is UIScreenEdgePanGestureRecognizer)
        }
    }
}

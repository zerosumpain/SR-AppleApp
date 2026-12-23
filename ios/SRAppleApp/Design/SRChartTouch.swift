import Charts
import SwiftUI
import UIKit

extension View {
    /// A finger reads a chart along its x axis, as `chartXSelection` has it,
    /// but a swipe that starts on the chart is still the page's.
    ///
    /// Apple's own takes a finger as soon as it lands, and in an app built with
    /// the iOS 26 SDK the page then does not scroll under it: a page of charts
    /// stuck wherever a thumb came down on one. Here a finger drawn sideways
    /// reads the chart, and so does one held still for a moment. A tap reads it
    /// for a few seconds. Up or down, it is the page's.
    ///
    /// `touched` is nil again once nothing is being read. Goes on after
    /// whatever sets the chart's size.
    func srChartTouch<Value: Plottable>(_ touched: Binding<Value?>) -> some View {
        chartOverlay { chart in
            GeometryReader { room in
                SRFinger { finger in
                    guard let finger, let plot = chart.plotFrame else {
                        touched.wrappedValue = nil
                        return
                    }
                    // Off either end it goes on reading the day at that end.
                    let across = room[plot]
                    let x = min(max(finger.x - across.minX, 0.5), max(across.width - 0.5, 0.5))
                    touched.wrappedValue = chart.value(atX: x, as: Value.self)
                }
            }
        }
    }
}

/// Where a finger is on what this is laid over; nil once it has gone.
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
        held.minimumPressDuration = 0.2
        let tapped = UITapGestureRecognizer(target: reader, action: #selector(Coordinator.tapped))
        for gesture in [drawn, held, tapped] {
            gesture.delegate = reader
            view.addGestureRecognizer(gesture)
        }
        return view
    }

    func updateUIView(_ view: UIView, context: Context) { context.coordinator.moved = moved }

    @MainActor
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var moved: (CGPoint?) -> Void
        /// A tap has no end to it, so what it reads goes by itself.
        private var fading: Task<Void, Never>?

        init(_ moved: @escaping (CGPoint?) -> Void) { self.moved = moved }

        @objc func read(_ finger: UIGestureRecognizer) {
            fading?.cancel()
            switch finger.state {
            case .began, .changed: moved(finger.location(in: finger.view))
            default: moved(nil)
            }
        }

        @objc func tapped(_ finger: UITapGestureRecognizer) {
            fading?.cancel()
            moved(finger.location(in: finger.view))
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
            guard finger is UIPanGestureRecognizer, other is UIPanGestureRecognizer else { return false }
            return !(other.view is UIScrollView) && !(other is UIScreenEdgePanGestureRecognizer)
        }
    }
}

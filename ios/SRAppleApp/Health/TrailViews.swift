import SwiftUI
import MapKit
import Charts

// What the pages about somewhere you went, or might go, share: the map of it,
// the shape of its climb, and what is said when it does not load.

// MARK: - States

/// Loading, Health down, not found, failed — said the same way on every
/// trails screen, in the app's one empty-state voice.
struct TrailStateView: View {
    let state: TrailLoad
    var noun: String = "activity"
    var retry: (() -> Void)? = nil

    var body: some View {
        switch state {
        case .idle, .loading, .loaded:
            HStack { Spacer(); ProgressView().tint(SR.accent); Spacer() }
                .padding(.vertical, 48)
        case .unavailable:
            SREmpty(
                title: "Health is not answering",
                icon: "heart.slash",
                message: "The health service did not reply. Nothing is lost — try again in a moment.",
                actionLabel: retry == nil ? nil : "Try again",
                action: retry
            )
        case .missing:
            SREmpty(
                title: "No such \(noun)",
                icon: "questionmark.circle",
                message: "It may have been merged or deleted on the website."
            )
        case .failed(let message):
            SREmpty(
                title: "Could not load this",
                icon: "exclamationmark.triangle",
                message: message,
                actionLabel: retry == nil ? nil : "Try again",
                action: retry
            )
        }
    }
}

// MARK: - Map

/// The route, drawn once, not for panning. Tap for a full-screen map that is.
///
/// A draggable map inside a scroll view steals the scroll — the reader goes to
/// flick past it and moves the map instead — so the inline one takes no
/// gestures at all.
struct RouteMap: View {
    let route: [CLLocationCoordinate2D]
    var height: CGFloat = 220
    @State private var expanded = false

    var body: some View {
        RouteMapCanvas(route: route, interactive: false)
            .frame(height: height)
            .allowsHitTesting(false)
            .clipShape(RoundedRectangle(cornerRadius: 14))
            // A clear button over the whole map, rather than a tap gesture on
            // it: the map is a UIKit view and can swallow a gesture attached
            // to it even with its own interaction switched off.
            .overlay {
                Button {
                    SRHaptic.tap()
                    expanded = true
                } label: {
                    Color.clear.contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Route map")
                .accessibilityHint("Opens the map full screen")
            }
            .overlay(alignment: .topTrailing) {
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(SR.ink)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(SR.paper))
                    .padding(8)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .sheet(isPresented: $expanded) {
                NavigationStack {
                    RouteMapCanvas(route: route, interactive: true)
                        .ignoresSafeArea(edges: .bottom)
                        .navigationTitle("Route")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .topBarTrailing) {
                                Button("Done") { expanded = false }
                            }
                        }
                }
            }
    }
}

struct RouteMapCanvas: View {
    let route: [CLLocationCoordinate2D]
    let interactive: Bool

    var body: some View {
        Map(initialPosition: .automatic, interactionModes: interactive ? MapInteractionModes.all : []) {
            MapPolyline(coordinates: route)
                .stroke(SR.accent, lineWidth: 3.5)
            if let start = route.first {
                Annotation("Start", coordinate: start, anchor: .center) {
                    RouteDot(fill: SR.good)
                }
                .annotationTitles(.hidden)
            }
            if route.count > 1, let finish = route.last {
                Annotation("Finish", coordinate: finish, anchor: .center) {
                    RouteDot(fill: SR.ink)
                }
                .annotationTitles(.hidden)
            }
        }
        .mapStyle(.standard(elevation: .flat, emphasis: .muted, pointsOfInterest: .excludingAll))
    }
}

private struct RouteDot: View {
    let fill: Color

    var body: some View {
        Circle()
            .fill(fill)
            .frame(width: 12, height: 12)
            .overlay(Circle().stroke(SR.paper, lineWidth: 2))
    }
}

// MARK: - Charts

/// Axis furniture in the app's register: hairline grid, mono labels.
private struct SRAxis: ViewModifier {
    func body(content: Content) -> some View {
        content
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 5)) { _ in
                    AxisGridLine().foregroundStyle(SR.divider)
                    AxisValueLabel().font(SR.Text.mono()).foregroundStyle(SR.inkMuted)
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { _ in
                    AxisGridLine().foregroundStyle(SR.divider)
                    AxisValueLabel().font(SR.Text.mono()).foregroundStyle(SR.inkMuted)
                }
            }
    }
}

/// Elevation against distance. x in km, y in metres.
struct ElevationChart: View {
    let points: [ElevationPoint]

    var body: some View {
        let low = points.map(\.e).min() ?? 0
        let high = points.map(\.e).max() ?? 1
        // Pad the floor so a flat route is not drawn as a mountain range: the
        // domain is at least 40 m tall however little the ground moved.
        let span = max(high - low, 40)
        let floor = low - span * 0.1
        let ceiling = low + span * 1.1

        Chart {
            ForEach(Array(points.enumerated()), id: \.offset) { _, point in
                AreaMark(
                    x: .value("km", point.d / 1000),
                    yStart: .value("Floor", floor),
                    yEnd: .value("Elevation", point.e)
                )
                .foregroundStyle(SR.accent.opacity(0.14))
                .interpolationMethod(.monotone)
                LineMark(
                    x: .value("km", point.d / 1000),
                    y: .value("Elevation", point.e)
                )
                .foregroundStyle(SR.accent)
                .lineStyle(StrokeStyle(lineWidth: 2, lineJoin: .round))
                .interpolationMethod(.monotone)
            }
        }
        .chartYScale(domain: floor...ceiling)
        .modifier(SRAxis())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Elevation profile, \(Int(low.rounded())) to \(Int(high.rounded())) metres")
    }
}

import SwiftUI
import MapKit

// What the pages about somewhere you went, or might go, share: the map of it,
// and what is said when it does not load.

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
    /// On the map that can be kept on the phone (`SRRouteMap`), so one that has
    /// been is there with no signal.
    var offline = false
    @State private var expanded = false

    var body: some View {
        canvas(interactive: false)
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
                    canvas(interactive: true)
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

    @ViewBuilder
    private func canvas(interactive: Bool) -> some View {
        if offline {
            SRRouteMap(route: route, interactive: interactive).accessibilityHidden(!interactive)
        } else {
            RouteMapCanvas(route: route, interactive: interactive)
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

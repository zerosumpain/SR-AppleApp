import Foundation

// Research's places, as values a stack can be given. Each is registered once per
// stack in `ContentView.placeDestinations`.

/// The board.
struct ResearchHomeRef: Hashable {}

/// One run.
struct ResearchRunRef: Hashable {
    let id: String
}

/// A run's findings (`standing` to start on one, `findings` for those alone) or
/// its sources.
struct ResearchListRef: Hashable {
    enum What: Hashable { case findings, sources }
    let runId: String
    let what: What
    var standing: String? = nil
    var findings: [String] = []
    var canDismiss = true
}

struct ResearchSourceRef: Hashable {
    let runId: String
    let sourceId: String
}

struct ResearchConnectionsRef: Hashable {
    let runId: String
}

/// Every run, things made, one of them, Studio and claim checks.
enum ResearchPage: Hashable {
    case library
    case things
    case thing(String)
    case studio(runId: String?)
    case make(runId: String?)
    case checks
}

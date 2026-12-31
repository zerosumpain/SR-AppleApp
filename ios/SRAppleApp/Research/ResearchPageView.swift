import SwiftUI

/// Where a `ResearchPage` goes.
struct ResearchPageView: View {
    let page: ResearchPage

    @ViewBuilder
    var body: some View {
        switch page {
        case .library: ResearchLibraryScreen()
        case .things: ResearchThingsScreen()
        case .thing(let id): ResearchThingScreen(id: id).id(id)
        case .studio(let runId): ResearchStudioScreen(runId: runId)
        case .make(let runId): ResearchMakeScreen(runId: runId)
        case .checks: ResearchChecksScreen()
        }
    }
}

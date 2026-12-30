import SwiftUI

/// Studio, on a run's page.
struct ResearchStudioSection: View {
    let run: ResearchRun

    var body: some View {
        if run.can?.make == true && (run.counts?.findings ?? 0) > 0 {
            VStack(alignment: .leading, spacing: 0) {
                ResearchDoor(title: "Studio", detail: "Draft something from these findings", icon: "square.and.pencil",
                             value: ResearchPage.studio(runId: run.id))
            }
            .researchCard()
        }
    }
}

/// Where a `ResearchPage` goes.
struct ResearchPageView: View {
    let page: ResearchPage

    @ViewBuilder
    var body: some View {
        switch page {
        case .things: ResearchThingsScreen()
        case .thing(let id): ResearchThingScreen(id: id).id(id)
        case .studio(let runId): ResearchStudioScreen(runId: runId)
        case .make(let runId): ResearchMakeScreen(runId: runId)
        case .checks: ResearchChecksScreen()
        }
    }
}

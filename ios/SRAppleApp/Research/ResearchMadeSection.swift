import SwiftUI

/// Things made, on a run's page: what there is, and the way to ask for more.
struct ResearchMadeSection: View {
    let run: ResearchRun

    private var canMake: Bool { run.can?.make == true && (run.counts?.findings ?? 0) > 0 }

    var body: some View {
        if !run.things.isEmpty || canMake {
            SRSectionLabel(text: "Things made").padding(.top, 8)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(run.things) { thing in
                    ResearchDoor(title: thing.title, detail: [thing.kindLabel, thing.statusWords].filter { !$0.isEmpty }.joined(separator: " · "),
                                 icon: "shippingbox", value: ResearchPage.thing(thing.id))
                }
                if canMake {
                    ResearchDoor(title: "Make something", detail: "A report, a page, a chart or something to listen to", icon: "plus.circle",
                                 value: ResearchPage.make(runId: run.id))
                }
            }
            .researchCard()
        }
    }
}

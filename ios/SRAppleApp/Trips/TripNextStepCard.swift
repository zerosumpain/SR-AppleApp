import SwiftUI

/// Under "At the Pantheon", in the day's drawer: stay longer, and for how
/// long. While staying it says until when; once the time is up it shows the
/// idea worked out meanwhile, to use or not. One row at a time.
struct TripNextStepCard: View {
    let tripId: String
    let moment: TripNextReminders.Moment
    @ObservedObject private var next = TripNextReminders.shared
    @State private var message: String?

    private var stay: TripNextReminders.Stay? {
        next.stay.flatMap { $0.tripId == tripId && $0.date == moment.day.date && $0.stopId == moment.step.stopId ? $0 : nil }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let stay, !stay.over, stay.until > moment.nowMin {
                HStack(spacing: 12) {
                    Label("Staying until \(TripFormat.time(stay.until)). I'll say when.", systemImage: "bell")
                        .font(SR.Text.secondary(14))
                        .foregroundStyle(SR.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Button("Ready now") {
                        SRHaptic.select()
                        next.moveOn(tripId: tripId, date: moment.day.date)
                    }
                    .font(SR.Text.label(14))
                    .accessibilityHint("Goes back to setting off for \(moment.step.nextTitle)")
                    .accessibilityIdentifier("trip-stay-end")
                }
            } else {
                if let idea = stay?.idea { offer(idea) }
                longer
            }
            if let message {
                Text(message)
                    .font(SR.Text.secondary(13))
                    .foregroundStyle(SR.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("trip-next-step")
    }

    private var longer: some View {
        Menu {
            ForEach(TripNextStep.choices, id: \.self) { minutes in
                Button(TripFormat.duration(minutes: minutes)) { stayLonger(minutes) }
            }
            Button("As long as we like") { stayLonger(nil) }
        } label: {
            TripButtonLabel("Stay longer", icon: "clock.arrow.circlepath")
        }
        .srButton(.regular)
        .controlSize(.small)
        .accessibilityHint("Choose for how long. The rest of the day moves to fit, and bookings stay where they are.")
        .accessibilityIdentifier("trip-stay-longer")
    }

    private func offer(_ idea: TripNextIdeas.Idea) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(stay?.fits == false ? idea.title : "Or \(idea.title)")
                .font(SR.Text.title(16))
                .foregroundStyle(SR.ink)
                .fixedSize(horizontal: false, vertical: true)
            Text(idea.line)
                .font(SR.Text.secondary(13))
                .foregroundStyle(SR.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                Button {
                    message = next.use(tripId: tripId, date: moment.day.date)
                    if message == nil { SRHaptic.ok() } else { SRHaptic.bad() }
                } label: { TripButtonLabel("Use this", icon: "checkmark") }
                    .srButton(.prominent)
                    .accessibilityIdentifier("trip-idea-use")
                Button {
                    SRHaptic.select()
                    next.turnDown()
                } label: { TripButtonLabel("No thanks") }
                    .srButton(.regular)
                    .accessibilityIdentifier("trip-idea-no")
            }
            .controlSize(.small)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("trip-next-idea")
    }

    private func stayLonger(_ minutes: Double?) {
        SRHaptic.select()
        guard let answer = next.stayLonger(minutes, tripId: tripId, date: moment.day.date) else { return }
        // A stay cut short for a booking says so; a plain one shows for itself.
        message = answer.line.hasPrefix("Staying") && !answer.line.contains(",") ? nil : answer.line
        if answer.staying { Task { await next.thinkFurther() } }
    }
}

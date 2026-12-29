import SwiftUI

/// A figure with a frame. A number on its own is a number with no frame, which
/// is the failure /health names for a header figure — so every one of these
/// carries the label that says what it measures.
struct Figure: View {
    let value: String
    let label: String

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(value)
                .font(SR.display(22))
                .foregroundStyle(SR.ink)
            Text(label.uppercased())
                .font(SR.mono(12))
                .tracking(1)
                .foregroundStyle(SR.inkMuted)
        }
        .accessibilityElement(children: .combine)
    }
}

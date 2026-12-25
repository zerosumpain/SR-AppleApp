import SwiftUI
import UIKit

/// The message box: a text view of our own, so that sending empties it.
///
/// It was SwiftUI's vertical `TextField`, which kept the sent words on John's
/// phone (2026-12-25): its binding and the keyboard each believe they own the
/// text, and the keyboard writes last. Here the text view is the only owner.
/// The binding hears what it says; a change from outside replaces the text
/// view's words outright, along with anything the keyboard was composing; and
/// `ComposerRules` turns away what the keyboard hands over after a send.
struct ComposerField: UIViewRepresentable {
    @Binding var text: String
    @Binding var focused: Bool
    let label: String
    /// Goes up by one with each send.
    let sends: Int
    var lines = 6

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UITextView {
        let view = UITextView()
        view.delegate = context.coordinator
        view.backgroundColor = .clear
        view.textColor = UIColor(SR.ink)
        view.tintColor = UIColor(SR.accent)
        view.font = Self.font
        view.adjustsFontForContentSizeCategory = true
        view.textContainerInset = UIEdgeInsets(top: 13, left: 13, bottom: 13, right: 13)
        view.showsVerticalScrollIndicator = false
        view.isScrollEnabled = false
        view.accessibilityIdentifier = "chat-composer"
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
        let mine = context.coordinator
        mine.parent = self
        view.accessibilityLabel = label
        if mine.sends != sends {
            mine.sends = sends
            mine.rules.didSend(mine.said)
        }
        // Only what somebody else changed. Writing the text view's own words
        // back into it would move the cursor and end a composition.
        if text != mine.said {
            mine.said = text
            if view.markedTextRange != nil { view.unmarkText() }
            view.text = text
        }
        if mine.focus != focused {
            mine.focus = focused
            // Not in the middle of drawing: taking the keyboard tells SwiftUI.
            DispatchQueue.main.async { [weak view] in
                guard let view, mine.focus != view.isFirstResponder else { return }
                if mine.focus { view.becomeFirstResponder() } else { view.resignFirstResponder() }
            }
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView view: UITextView, context: Context) -> CGSize? {
        guard let width = proposal.width, width.isFinite, width > 0 else { return nil }
        let wanted = view.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height
        let insets = view.textContainerInset.top + view.textContainerInset.bottom
        let most = ceil((view.font ?? Self.font).lineHeight * CGFloat(lines)) + insets
        if view.isScrollEnabled != (wanted > most) { view.isScrollEnabled = wanted > most }
        return CGSize(width: width, height: max(48, min(wanted, most)))
    }

    /// Reading copy, 16 points at the default text size.
    private static var font: UIFont {
        UIFontMetrics(forTextStyle: .body).scaledFont(for: .systemFont(ofSize: 16)) // dynamic-type-exempt: scaled by the metric
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: ComposerField
        /// The words the text view and the binding last agreed on.
        var said = ""
        var focus = false
        var sends = 0
        var rules = ComposerRules()

        init(_ parent: ComposerField) {
            self.parent = parent
            sends = parent.sends
        }

        func textViewDidChange(_ view: UITextView) {
            let now = view.text ?? ""
            if rules.isLeftover(now, before: said) {
                if view.markedTextRange != nil { view.unmarkText() }
                view.text = said
                return
            }
            said = now
            parent.text = now
        }

        func textViewDidBeginEditing(_ view: UITextView) {
            focus = true
            parent.focused = true
        }

        func textViewDidEndEditing(_ view: UITextView) {
            focus = false
            parent.focused = false
        }
    }
}

import SwiftUI

/// Chips or answers side by side, onto as many rows as they need.
///
/// One wider than the row is given the row and no more, so at the largest type
/// sizes a word is cut short and never runs off the page.
struct SRFlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let row = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, line: CGFloat = 0, widest: CGFloat = 0
        for view in subviews {
            let size = fitted(view, in: row)
            if x > 0, x + size.width > row {
                x = 0
                y += line + spacing
                line = 0
            }
            x += size.width + spacing
            line = max(line, size.height)
            widest = max(widest, x - spacing)
        }
        return CGSize(width: min(widest, row), height: y + line)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, line: CGFloat = 0
        for view in subviews {
            let size = fitted(view, in: bounds.width)
            if x > bounds.minX, x + size.width > bounds.maxX {
                x = bounds.minX
                y += line + spacing
                line = 0
            }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            line = max(line, size.height)
        }
    }

    private func fitted(_ view: LayoutSubview, in row: CGFloat) -> CGSize {
        let own = view.sizeThatFits(.unspecified)
        guard own.width > row else { return own }
        return CGSize(width: row, height: view.sizeThatFits(ProposedViewSize(width: row, height: nil)).height)
    }
}

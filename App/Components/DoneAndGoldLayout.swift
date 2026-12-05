import SwiftUI

/// Done and a done page's gold way on (Open Set, Show in Star Map), at the foot of an import's last page (1.1.1). Side
/// by side, Done first at its own width and the gold one after it, taking the rest of the row on touch; at
/// accessibility sizes, the gold one over Done, each the row's full width, so "Open Set" keeps to one line.
///
/// One layout at every size, holding the same two buttons: a stack swapped in at accessibility sizes would be new
/// views, which the accessibility audit's Dynamic Type check can't follow (docs/lessons.md, 2026-12-02; Add from Apple
/// Music's done page failed it with `ViewThatFits`). Its subviews: Done, then the gold one.
struct DoneAndGoldLayout: Layout {
    /// The gold one over Done (accessibility sizes).
    var stacks: Bool
    var spacing: CGFloat = 12

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard subviews.count == 2 else { return .zero }
        if stacks {
            let row = ProposedViewSize(width: proposal.width, height: nil)
            let done = subviews[0].sizeThatFits(row), gold = subviews[1].sizeThatFits(row)
            return CGSize(width: proposal.width ?? max(done.width, gold.width), height: gold.height + spacing + done.height)
        }
        let done = subviews[0].sizeThatFits(.unspecified)
        let gold = subviews[1].sizeThatFits(ProposedViewSize(width: goldWidth(in: proposal.width, done: done), height: nil))
        return CGSize(width: done.width + spacing + gold.width, height: max(done.height, gold.height))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 2 else { return }
        if stacks {
            let row = ProposedViewSize(width: bounds.width, height: nil)
            let gold = subviews[1].sizeThatFits(row)
            subviews[1].place(at: bounds.origin, proposal: ProposedViewSize(width: bounds.width, height: gold.height))
            let done = subviews[0].sizeThatFits(row)
            subviews[0].place(
                at: CGPoint(x: bounds.minX, y: bounds.minY + gold.height + spacing),
                proposal: ProposedViewSize(width: bounds.width, height: done.height)
            )
            return
        }
        let done = subviews[0].sizeThatFits(.unspecified)
        subviews[0].place(at: CGPoint(x: bounds.minX, y: bounds.midY), anchor: .leading, proposal: ProposedViewSize(done))
        subviews[1].place(
            at: CGPoint(x: bounds.minX + done.width + spacing, y: bounds.midY), anchor: .leading,
            proposal: ProposedViewSize(width: goldWidth(in: bounds.width, done: done), height: nil)
        )
    }

    /// What the row leaves the gold one beside Done.
    private func goldWidth(in width: CGFloat?, done: CGSize) -> CGFloat? {
        width.map { max($0 - done.width - spacing, 0) }
    }
}

#if os(iOS)
import SwiftUI

/// A centred sheet as big as what it holds, where the window is regular (the iPad): Find a Path at 540 wide
/// and as tall as its path, Tap Tempo at 420 by its pad. The sheet measures its own height and passes it
/// here. `.fitted` measured the same ideal size but stopped at about 730pt in an 11-inch iPad's portrait
/// window, so a 4-between path scrolled with room to spare below it (group B's gate, 2026-11-29). The sheet
/// also sets the same size as its ideal frame: the system asks the sizing again when the root's ideal size
/// changes, not when this value does. In a compact window the sheet is the phone's, and its detents decide.
struct MeasuredSheetSizing: PresentationSizing {
    let width: CGFloat
    let height: CGFloat

    func proposedSize(for root: PresentationSizingRoot, context: PresentationSizingContext) -> ProposedViewSize {
        ProposedViewSize(width: width, height: height)
    }
}
#endif

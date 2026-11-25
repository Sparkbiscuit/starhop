import SwiftUI

extension View {
    /// A plain list's section header on the night. iOS pins it while the rows scroll under it, so it carries
    /// the night behind it, edge to edge, or the rows' words draw through its own (Paste Notes' review, the
    /// 2026-11-24 walk). It keeps the rows' 16pt inset. The Mac's lists draw their own header backing.
    @ViewBuilder
    func nightListHeader() -> some View {
        #if os(iOS)
        self
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 6)
            .background(Color.nightNavy)
            .listRowInsets(EdgeInsets())
        #else
        self
        #endif
    }
}

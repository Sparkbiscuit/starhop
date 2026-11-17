import SwiftUI

/// Ideas: the lines from notes that aren't songs yet (docs/plans/m1-step1.md, packet H fills it in). A stub
/// the shell can navigate to: its title and an empty state. iPad and the Mac only; the iPhone has no tab.
struct IdeasScreen: View {
    var body: some View {
        ContentUnavailableView {
            Label { Text(AppSection.ideas.title) } icon: { Image(systemName: AppSection.ideas.systemImage) }
        }
        .background(Color.nightNavy)
        .navigationTitle(Text(AppSection.ideas.title))
    }
}

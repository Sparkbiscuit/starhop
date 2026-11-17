import SwiftUI

/// Sets and chains: the list (docs/plans/m1-step1.md, packet E1 fills it in). A stub the shell can
/// navigate to: its title and an empty state.
struct SetsScreen: View {
    var body: some View {
        ContentUnavailableView {
            Label { Text(AppSection.sets.title) } icon: { Image(systemName: AppSection.sets.systemImage) }
        }
        .background(Color.nightNavy)
        .navigationTitle(Text(AppSection.sets.title))
    }
}

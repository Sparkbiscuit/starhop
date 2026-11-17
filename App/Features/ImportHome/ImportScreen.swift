import SwiftUI

/// Import: Open Backup and the drop hint on a page (docs/plans/m1-step1.md, packet H fills it in). A stub
/// the shell can navigate to: its title and an empty state. iPad and the Mac only; the iPhone has no tab.
struct ImportScreen: View {
    var body: some View {
        ContentUnavailableView {
            Label { Text(AppSection.importing.title) } icon: { Image(systemName: AppSection.importing.systemImage) }
        }
        .background(Color.nightNavy)
        .navigationTitle(Text(AppSection.importing.title))
    }
}

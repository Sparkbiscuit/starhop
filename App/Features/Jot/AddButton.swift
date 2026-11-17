import StarhopCore
import SwiftUI
#if os(iOS)
import UIKit
#endif

/// Add (docs/design/navigation.md, Add): Notes' compose glyph, in the same place in every part of the app.
/// A tap jots a transition straight away; a long press on iPhone and iPad, or the Mac's menu arrow, holds
/// the other ways in.
struct AddButton: View {
    @Environment(AppModel.self) private var app
    @Environment(ImportModel.self) private var importer

    var body: some View {
        Menu {
            Button {
                app.jot()
            } label: {
                Label { Text(.jotTitle) } icon: { Image(systemName: "square.and.pencil") }
            }
            Divider()
            Button {
                app.isPasteNotesPresented = true
            } label: {
                Label { Text(.addPasteNotes) } icon: { Image(systemName: "note.text") }
            }
            Button {
                app.isPlaylistImportPresented = true
            } label: {
                Label { Text(.addFromAppleMusic) } icon: { Image(systemName: "music.note.list") }
            }
            Button {
                importer.presentImporter()
            } label: {
                Label { Text(.addOpenBackup) } icon: { Image(systemName: "doc") }
            }
            .disabled(importer.isBusy)
            #if os(macOS)
            Button {
                importer.importFromDjay()
            } label: {
                Label { Text(.addFromDjay) } icon: { Image(systemName: "dial.medium") }
            }
            .disabled(importer.isBusy)
            #endif
        } label: {
            Label { Text(.navAdd) } icon: { Image(systemName: "square.and.pencil") }
        } primaryAction: {
            app.jot()
        }
        .help(Text(.navAddHelp))
        .accessibilityIdentifier("toolbar.add")
    }
}

/// Puts Jot a Transition's sheet on a window.
struct JotHost: ViewModifier {
    @Environment(AppModel.self) private var app

    func body(content: Content) -> some View {
        @Bindable var app = app
        content
            .sheet(item: $app.jotRequest) { request in
                JotSheet(request: request)
                    // iPad form sheets don't take the window's dark: say it here (SprintTests contrast audit).
                    .preferredColorScheme(.dark)
                    #if os(iOS)
                    .presentationDetents([.large])
                    .presentationSizing(.form)
                    #endif
            }
            .playlistImportSheet(isPresented: $app.isPlaylistImportPresented)
            .pasteNotesSheet(isPresented: $app.isPasteNotesPresented)
    }
}

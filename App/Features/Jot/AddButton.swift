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

    /// Jot a Transition, and only that, on every device (docs/design/usability-1.md, 5): the other ways in
    /// are a place, Add Songs, and in the File menu.
    var body: some View {
        Button {
            app.jot()
        } label: {
            Label { Text(.jotTitle) } icon: { Image(systemName: "square.and.pencil") }
        }
        .help(Text(.jotTitle))
        .accessibilityIdentifier("toolbar.add")
    }
}

/// Puts Jot a Transition's sheet on a window. While Booth's cover is up (iPhone and iPad) the sheet isn't
/// presented from here: a window's root can't present under its own cover, so a request from the Action
/// button, Control Center, a Siri shortcut or a quick action waited there and popped up after End Night.
/// `BoothScreen` presents it inside the cover instead.
struct JotHost: ViewModifier {
    @Environment(AppModel.self) private var app

    private var jotRequest: Binding<AppModel.JotRequest?> {
        let app = app
        return Binding(get: { app.isBoothPresented ? nil : app.jotRequest }, set: { app.jotRequest = $0 })
    }

    func body(content: Content) -> some View {
        @Bindable var app = app
        content
            .sheet(item: jotRequest) { request in
                JotSheet(request: request)
                    // iPad form sheets don't take the window's dark: say it here (SprintTests contrast audit).
                    .preferredColorScheme(.dark)
                    // Save asks the free plan, over Jot.
                    .presentsPlans()
                    #if os(iOS)
                    .presentationDetents([.large])
                    .presentationSizing(.form)
                    #endif
            }
            // An import's Open Set opens its set once the sheet has gone (`AppModel.importSheetDidDismiss`).
            .playlistImportSheet(isPresented: $app.isPlaylistImportPresented, onDismiss: app.importSheetDidDismiss)
            .pasteNotesSheet(isPresented: $app.isPasteNotesPresented, onDismiss: app.importSheetDidDismiss)
            // Read Screenshots' picker, on a view of its own: what's picked is read in Paste Notes' sheet.
            .background {
                Color.clear.screenshotPicker(isPresented: $app.isScreenshotPickerPresented) { images in
                    app.readScreenshots(images)
                }
            }
    }
}

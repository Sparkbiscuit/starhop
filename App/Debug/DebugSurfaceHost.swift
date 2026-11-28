#if DEBUG
import StarhopCore
import SwiftUI

/// A screen a debug launch flag opens over the window, for surfaces whose state lives inside a feature view
/// (`-StarhopAbout`, `-StarhopTapTempo`, `-StarhopIdeaLookup`; App/Debug/DebugLaunch.swift). The flag sets
/// `AppModel.debugSurface`; `DebugSurfaceHost` presents it, so the feature views stay as they are.
enum DebugSurface: Identifiable {
    case about
    case tapTempo(Song)
    case ideaLookup(String)

    var id: String {
        switch self {
        case .about: "about"
        case let .tapTempo(song): "tapTempo.\(song.id)"
        case .ideaLookup: "ideaLookup"
        }
    }
}

struct DebugSurfaceHost: ViewModifier {
    @Environment(AppModel.self) private var app

    func body(content: Content) -> some View {
        @Bindable var app = app
        content
            .sheet(item: $app.debugSurface) { surface in
                switch surface {
                case .about:
                    #if os(iOS)
                    AboutSheet()
                    #else
                    EmptyView()
                    #endif
                case let .tapTempo(song):
                    TapTempoSheet(song: song).preferredColorScheme(.dark)
                case let .ideaLookup(text):
                    #if os(iOS)
                    IdeaLookup(idea: text, style: .sheet, onPick: { _ in })
                    #else
                    IdeaLookup(idea: text, style: .popover, onPick: { _ in })
                    #endif
                }
            }
    }
}
#endif

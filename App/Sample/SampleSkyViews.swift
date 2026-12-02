import StarhopCore
import SwiftUI

// How the sample sky shows and is marked (docs/design/sample-sky.md, How it's marked): in Starhop's own parts, no
// banner, chip or bar. Every root's subtitle says "Sample sky" in ink2, in place of the counts; one gold word in
// every root's toolbar, Use My Songs, opens Add Songs; the roots' … menu and the Mac's File menu have Leave the
// Sample. Nothing shares from it, and a song that can't play draws no play button.

/// Use My Songs: the roots' one gold word while the sample shows, trailing, before the other glyphs. It opens Add
/// Songs; the sample stays behind it until their songs arrive.
struct SampleUseMineButton: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        Button {
            app.showAddSongs()
        } label: {
            Text(.sampleUseMine)
                .font(.body.weight(.semibold))
                .foregroundStyle(Color.goldText)
                .fixedSize()
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(Text(.sampleUseMine))
        .accessibilityIdentifier("sample.useMine")
    }
}

/// Leave the Sample, for the roots' … menus: at once, with no question, back to the empty Star Map's welcome.
struct SampleLeaveButton: View {
    @Environment(SampleSky.self) private var sampleSky

    var body: some View {
        Button {
            sampleSky.leave()
        } label: {
            Label { Text(.sampleLeave) } icon: { Image(systemName: "rectangle.portrait.and.arrow.right") }
        }
        .accessibilityIdentifier("sample.leave")
    }
}

extension View {
    /// A root's subtitle while the sample shows: "Sample sky" in ink2, in place of whatever it says otherwise.
    func sampleSkySubtitle(_ isSample: Bool) -> some View {
        modifier(SampleSkySubtitle(isSample: isSample))
    }
}

private struct SampleSkySubtitle: ViewModifier {
    let isSample: Bool

    func body(content: Content) -> some View {
        if isSample {
            content.navigationSubtitle(Text(.sampleSubtitle).foregroundStyle(Color.ink2))
        } else {
            content
        }
    }
}

/// The window's screens and the hosts that show its songs (the Song Picker, Find a Path, Booth) see the sample in
/// place of the person's library while it shows: its library, the window's edits to it, its map and its Booth, the
/// sample's plan (`ProGate` reads the library), and `isSampleSky`. Everything else in the window (Add Songs' sheets,
/// Jot, imports, onboarding, sync's questions) keeps the person's. The same views either way, so swapping the
/// library makes nothing again but what's keyed to it (`SectionContent`).
struct SampleSkyShown: ViewModifier {
    let window: SampleSkyWindows.Window?
    let home: SampleSkyHome
    let homeMap: WindowMap
    let homeBooth: BoothModel
    /// The sample's plan for the window (`AppModel.proGate` while it shows).
    let gate: ProGate?

    func body(content: Content) -> some View {
        content
            .environment(window?.session.library ?? home.library)
            .environment(window?.actions ?? home.actions)
            .environment(window?.map ?? homeMap)
            .environment(window?.session.booth ?? homeBooth)
            .environment(\.isSampleSky, window != nil)
            .environment(\.sampleSkyHome, window == nil ? nil : home)
            .transformEnvironment(\.proGate) { gate in
                if window != nil, let sample = self.gate { gate = sample }
            }
    }
}

extension View {
    /// The person's own library and edits for this view, while the sample shows around it: a Jot from inside the
    /// sample (Booth's cover) searches Apple Music and saves into their library, never the sample.
    func sampleSkyHome() -> some View {
        modifier(SampleSkyHomeEnvironment())
    }
}

private struct SampleSkyHomeEnvironment: ViewModifier {
    @Environment(\.sampleSkyHome) private var home

    func body(content: Content) -> some View {
        if let home {
            content
                .environment(home.library)
                .environment(home.actions)
                .environment(\.isSampleSky, false)
                .environment(\.sampleSkyHome, nil)
        } else {
            content
        }
    }
}

#if os(macOS)
/// The Mac's Booth window, on the sample's Booth while the sample shows, closes when the sample goes.
struct BoothWindowClosesWithSample: ViewModifier {
    @Environment(SampleSky.self) private var sampleSky
    @Environment(\.dismissWindow) private var dismissWindow

    func body(content: Content) -> some View {
        content
            .onChange(of: sampleSky.ending?.id) {
                dismissWindow(id: BoothWindow.id)
            }
    }
}
#endif

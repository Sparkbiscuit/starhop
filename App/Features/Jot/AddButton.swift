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
                importer.presentImporter()
            } label: {
                Label { Text(.addOpenBackup) } icon: { Image(systemName: "doc") }
            }
            .disabled(importer.isBusy)
            #if os(macOS)
            Button {
                importer.importFromDjay()
            } label: {
                Label { Text(.addFromDjay) } icon: { Image(systemName: "music.note.list") }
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

/// The note the window shows for a few seconds after a jot is saved: what went in, and a way to see it on
/// the Star Map. Over the bottom of the window, above the tab bar and the player.
struct JotSavedNote: View {
    let saved: AppModel.SavedJot
    let onShow: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "checkmark.circle.fill")
                .font(.body.weight(.semibold))
                .foregroundStyle(.goldText)
                .accessibilityHidden(true)
            Group {
                switch saved.kind {
                case let .transition(_, _, title, into):
                    Text(.jotSavedTransition(title, into))
                case .idea:
                    Text(.jotSavedIdea)
                }
            }
            .font(.subheadline.weight(.semibold))
            .lineLimit(1)
            .truncationMode(.middle)
            if case .transition = saved.kind {
                Button(action: onShow) { Text(.jotSavedShow) }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.goldText)
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("jot.saved.show")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .glassEffect(.regular, in: Capsule())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isStaticText)
    }
}

/// Puts Jot a Transition's sheet and its saved note on a window.
struct JotHost: ViewModifier {
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        @Bindable var app = app
        content
            .sheet(item: $app.jotRequest) { request in
                JotSheet(request: request)
                    #if os(iOS)
                    .presentationDetents([.large])
                    .presentationSizing(.form)
                    #endif
            }
            .overlay(alignment: .bottom) {
                if let saved = app.savedJot {
                    JotSavedNote(saved: saved, onShow: { show(saved) })
                        .padding(.horizontal, 20)
                        .padding(.bottom, app.isCompact ? 96 : 28)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                        .task(id: saved.id) {
                            try? await Task.sleep(for: .seconds(6))
                            if app.savedJot?.id == saved.id {
                                withAnimation(Motion.standard.current) { app.savedJot = nil }
                            }
                        }
                }
            }
            .animation(Motion.standard.animation(reduceMotion: reduceMotion), value: app.savedJot)
            .onChange(of: app.savedJot) { _, saved in
                #if os(iOS)
                if saved != nil { UINotificationFeedbackGenerator().notificationOccurred(.success) }
                #endif
            }
    }

    private func show(_ saved: AppModel.SavedJot) {
        guard case let .transition(id, fromID, _, _) = saved.kind else { return }
        app.savedJot = nil
        app.showOnMap(fromID)
        app.requestMap(.reveal)
        _ = id
    }
}

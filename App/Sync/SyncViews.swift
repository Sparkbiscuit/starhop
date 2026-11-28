import StarhopStore
import SwiftUI

// iCloud sync's words on screen (docs/plans/sync.md, What's wired): the quiet status line, the two
// questions, and the debug lines for the soak. The app has no Settings screen on iPhone and iPad, so the
// status sits where Photos and Mail keep theirs, out of the way: under the iPhone Library's last song, and
// at the foot of the iPad sidebar. The Mac's is in Settings (⌘,). A pause is the only thing that speaks up:
// it asks its question once per launch, in every window.

extension SyncDisplay {
    /// "iCloud sync is on", "iCloud sync is off", "iCloud sync is coming soon" (a Release build before sync
    /// ships), "iCloud is full", "iCloud sync is paused". Off without Pro, and paused once Pro lapses.
    var title: LocalizedStringResource {
        switch self {
        case .checking: .syncStatusChecking
        case .on: .syncStatusOn
        case .off, .noAccount, .needsPro: .syncStatusOff
        case .comingSoon: .syncStatusComingSoon
        case .iCloudFull: .syncStatusFull
        case .paused, .proEnded: .syncStatusPaused
        }
    }

    /// The line under it, when there's something to say.
    var detail: LocalizedStringResource? {
        switch self {
        case .noAccount: .syncDetailNoAccount
        case .iCloudFull: .syncDetailFull
        case .paused(.accountChanged): .syncDetailAccountChanged
        case .paused(.iCloudDataDeleted): .syncDetailDataDeleted
        case .needsPro: .syncDetailNeedsPro
        case .proEnded: .syncDetailProEnded
        case .checking, .on, .off, .comingSoon: nil
        }
    }

    var systemImage: String {
        switch self {
        case .checking, .comingSoon: "icloud"
        case .on: "checkmark.icloud"
        case .off, .noAccount, .needsPro, .proEnded: "icloud.slash"
        case .iCloudFull, .paused: "exclamationmark.icloud"
        }
    }

    /// Sync is waiting on Starhop Pro: the line offers See Plans.
    var offersPlans: Bool {
        self == .needsPro || self == .proEnded
    }
}

/// The status as a quiet line: the glyph and the words in ink2, a detail in ink3, and Resume Sync… in gold
/// while a pause waits on an answer, or See Plans while sync waits on Starhop Pro. Under the iPhone
/// Library's songs (centred) and at the foot of the iPad sidebar (leading).
struct SyncStatusFooter: View {
    var alignment: HorizontalAlignment = .center

    @Environment(SyncModel.self) private var sync
    @Environment(\.presentPlans) private var presentPlans

    var body: some View {
        let display = sync.display
        VStack(alignment: alignment, spacing: 4) {
            VStack(alignment: alignment, spacing: 2) {
                Label {
                    Text(display.title)
                } icon: {
                    Image(systemName: display.systemImage)
                }
                .font(.footnote)
                .foregroundStyle(Color.ink2)
                if let detail = display.detail {
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(Color.ink3)
                        .multilineTextAlignment(alignment == .center ? .center : .leading)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("sync.status")
            if display.question != nil {
                Button {
                    sync.ask()
                } label: {
                    Text(.syncResume)
                        .font(.footnote.weight(.semibold))
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.goldText)
                .disabled(sync.isAnswering)
                .accessibilityIdentifier("sync.resume")
            }
            if display.offersPlans {
                Button {
                    presentPlans(.sync)
                } label: {
                    Text(.plansSee)
                        .font(.footnote.weight(.semibold))
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.goldText)
                .accessibilityIdentifier("sync.seePlans")
            }
            #if DEBUG
            SyncDebugLines()
            #endif
        }
        .frame(maxWidth: .infinity, alignment: Alignment(horizontal: alignment, vertical: .center))
        #if DEBUG
        // The store screenshots (`-StarhopDemoStore YES`) show no sync line: the demo library never syncs, and its
        // "off" and debug words aren't what the shipping app says.
        .opacity(DebugFlags.isDemoStore ? 0 : 1)
        #endif
    }
}

#if os(macOS)
/// Starhop > Settings… (⌘,): iCloud sync's status, and the tempo range (`TempoRangeSettingsSection`), in the
/// system's grouped rows.
struct SyncSettingsView: View {
    @Environment(SyncModel.self) private var sync

    var body: some View {
        Form {
            Section {
                SyncStatusRow()
            } header: {
                Text(.syncTitle)
            }
            TempoRangeSettingsSection()
            #if DEBUG
            Section {
                SyncDebugLines()
            } header: {
                Text(verbatim: "Sync (Debug builds only)")
            }
            #endif
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
        // The row's See Plans puts the plans sheet on the Settings window.
        .presentsPlans()
    }
}

/// The Mac's Settings row: the glyph, the words and the detail, and Resume Sync… while a pause waits or
/// See Plans while sync waits on Starhop Pro.
private struct SyncStatusRow: View {
    @Environment(SyncModel.self) private var sync
    @Environment(\.presentPlans) private var presentPlans

    var body: some View {
        let display = sync.display
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: display.systemImage)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(display.title)
                if let detail = display.detail {
                    Text(detail)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("sync.status")
            Spacer(minLength: 8)
            if display.question != nil {
                Button {
                    sync.ask()
                } label: {
                    Text(.syncResume)
                }
                .disabled(sync.isAnswering)
                .accessibilityIdentifier("sync.resume")
            }
            if display.offersPlans {
                Button {
                    presentPlans(.sync)
                } label: {
                    Text(.plansSee)
                }
                .accessibilityIdentifier("sync.seePlans")
            }
        }
    }
}
#endif

/// The two questions, as alerts on every window (docs/plans/sync.md, What's left to wire, 4). A different
/// iCloud account: keep this device's library and add it to the account, or remove it from this device
/// (asked a second time, since it empties the library here). Starhop's iCloud data deleted: upload again.
/// Not Now leaves sync paused, and the status line's Resume Sync… asks again.
struct SyncQuestionHost: ViewModifier {
    @Environment(SyncModel.self) private var sync
    @State private var confirmingRemove = false

    func body(content: Content) -> some View {
        content
            .alert(Text(.syncAccountChangedTitle), isPresented: asking(.accountChanged)) {
                Button {
                    Task { await sync.keepLibrary() }
                } label: {
                    Text(.syncAccountChangedKeep)
                }
                Button(role: .destructive) {
                    confirmingRemove = true
                } label: {
                    Text(.syncAccountChangedRemove)
                }
                Button(role: .cancel) {
                    sync.notNow()
                } label: {
                    Text(.syncNotNow)
                }
            } message: {
                Text(.syncAccountChangedMessage)
            }
            .alert(Text(.syncRemoveTitle), isPresented: $confirmingRemove) {
                Button(role: .destructive) {
                    Task { await sync.removeLibrary() }
                } label: {
                    Text(.syncRemoveConfirm)
                }
                // Back to the question, rather than leaving it unanswered.
                Button(role: .cancel) {
                    sync.ask()
                }
            } message: {
                Text(.syncRemoveMessage)
            }
            .alert(Text(.syncDataDeletedTitle), isPresented: asking(.iCloudDataDeleted)) {
                Button {
                    Task { await sync.uploadAgain() }
                } label: {
                    Text(.syncDataDeletedUpload)
                }
                Button(role: .cancel) {
                    sync.notNow()
                } label: {
                    Text(.syncNotNow)
                }
            } message: {
                Text(.syncDataDeletedMessage)
            }
    }

    private func asking(_ question: SyncQuestion) -> Binding<Bool> {
        Binding(
            get: { sync.asking == question && !confirmingRemove },
            set: { presented in
                if !presented, sync.asking == question { sync.notNow() }
            }
        )
    }
}

#if DEBUG
/// For the soak (Debug builds only, never translated): the raw status, how many changes iCloud hasn't
/// taken, and the last error. The soak passes when Pending reads 0 on both devices, online and idle.
struct SyncDebugLines: View {
    @Environment(SyncModel.self) private var sync

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: "Sync: \(sync.rawStatus)")
            Text(verbatim: "Pending: \(sync.pendingCount.map(String.init) ?? "unknown")")
            Text(verbatim: "Last error: \(sync.lastError ?? "none")")
        }
        .font(.caption.monospaced())
        .foregroundStyle(Color.ink3)
        .textSelection(.enabled)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("sync.debug")
    }
}
#endif

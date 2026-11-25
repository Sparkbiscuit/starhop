import StarhopCore
import StarhopStore
import SwiftUI

/// Settings' tempo range (`SyncedSettings.tempoFoldRange`, `TempoFold.presets`): where the analyzer folds
/// the tempos it reads. 78 to 156 is the default, best for house and techno (the analyzer still reads drum
/// and bass with a strong off-beat at 174, up to 190: `TempoFold`); 100 to 200 reads every drum and bass
/// track at 174 rather than 87. Picking one saves it and moves the analyzer's stored tempos into it in one
/// transaction (`SettingsRepository.setTempoFoldRange`), with no re-read; tempos from DJ software and tags,
/// and the user's own, stay as they are. Picks save in the order they're made. It syncs as a setting, and
/// the analyzer's launch pass catches a range that arrives from another device (`PreviewAnalysisQueue`).
///
/// The Mac shows it in Settings (⌘,) as a row of the grouped form under Library, with its line in the footer.
/// iPhone and iPad have no Settings screen, so it's a submenu in the Library's More menu (…), beside Sort and
/// Back Up Library, with its line as the submenu's header.
enum TempoRangeChoice {
    /// The presets, and the stored range too when it isn't one, so the picker always shows what's in force.
    static func choices(including current: Range<Double>) -> [Range<Double>] {
        TempoFold.presets.contains(current) ? TempoFold.presets : TempoFold.presets + [current]
    }

    /// "78 to 156 BPM".
    static func title(_ range: Range<Double>) -> LocalizedStringResource {
        switch (range.lowerBound, range.upperBound) {
        case (70, 140): .settingsTempoRange70
        case (78, 156): .settingsTempoRange78
        case (85, 170): .settingsTempoRange85
        case (100, 200): .settingsTempoRange100
        default: .settingsTempoRangeOther(Int(range.lowerBound.rounded()), Int(range.upperBound.rounded()))
        }
    }

    /// What a preset suits, for the two that have a clear answer: "House and techno", "Drum and bass".
    static func suits(_ range: Range<Double>) -> LocalizedStringResource? {
        switch (range.lowerBound, range.upperBound) {
        case (78, 156): .settingsTempoRange78Suits
        case (100, 200): .settingsTempoRange100Suits
        default: nil
        }
    }

    /// One line for a pop-up: "78 to 156 BPM · House and techno".
    static func line(_ range: Range<Double>) -> Text {
        guard let suits = suits(range) else { return Text(title(range)) }
        return Text(verbatim: String(localized: title(range)) + " · " + String(localized: suits))
    }

    /// The identifier of a preset's row: "100" for 100 to 200.
    static func identifier(_ range: Range<Double>) -> String {
        String(Int(range.lowerBound.rounded()))
    }

    /// Saves `range` and moves the analyzer's tempos into it, off the main actor. The stored range comes
    /// back through `StoredTempoRange`'s observation.
    @MainActor
    static func choose(_ range: Range<Double>, in library: LibraryModel) {
        guard let database = library.database else { return }
        // One after another, in the order picked: two quick picks each in a task of its own could commit out
        // of order and leave the first.
        let previous = saving
        saving = Task {
            await previous?.value
            try? await save(range, to: database)
        }
    }

    /// The last pick's save, which the next waits for.
    @MainActor private static var saving: Task<Void, Never>?

    @concurrent
    private static func save(_ range: Range<Double>, to database: StarhopDatabase) async throws {
        try database.settings.setTempoFoldRange(range)
    }
}

/// The stored tempo range, kept current while the view is up: the picker's own choice, and one that arrives
/// by sync. On a view that stays in the hierarchy (a menu's content doesn't): the Settings section, the
/// Library's More button.
struct StoredTempoRange: ViewModifier {
    @Binding var range: Range<Double>
    let library: LibraryModel

    func body(content: Content) -> some View {
        content.task {
            await library.open()
            guard let database = library.database else { return }
            let values = database.settings.observe().removeDuplicates()
                .values(in: database.reader, bufferingPolicy: .bufferingNewest(1))
            do {
                for try await settings in values { range = settings.tempoFoldRange }
            } catch {
                // The library closed; the picker keeps the last range it showed.
            }
        }
    }
}

#if os(macOS)
/// The Mac's Settings section: the picker as a pop-up row, and what it does in the footer.
struct TempoRangeSettingsSection: View {
    @Environment(LibraryModel.self) private var library
    @State private var range = SyncedSettings.defaultTempoFoldRange

    var body: some View {
        Section {
            Picker(selection: Binding(get: { range }, set: { range = $0; TempoRangeChoice.choose($0, in: library) })) {
                ForEach(TempoRangeChoice.choices(including: range), id: \.self) { choice in
                    TempoRangeChoice.line(choice).tag(choice)
                }
            } label: {
                Text(.settingsTempoRange)
            }
            .accessibilityIdentifier("settings.tempoRange")
        } header: {
            // Its own header: under iCloud Sync's it read as part of sync.
            Text(.sectionLibrary)
        } footer: {
            Text(.settingsTempoRangeFooter)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .modifier(StoredTempoRange(range: $range, library: library))
    }
}
#else
/// iPhone and iPad: the Library More menu's Tempo Range submenu, its subtitle the range in force. Inside, what it does
/// as the section's header, then the presets, each a checkmark row with what it suits under it ("House and
/// techno"), so no row wraps. The More menu keeps `range` current (`StoredTempoRange`), since a menu's content
/// isn't in the hierarchy to watch it.
struct TempoRangeMenu: View {
    @Binding var range: Range<Double>

    @Environment(LibraryModel.self) private var library

    var body: some View {
        Menu {
            Section {
                ForEach(TempoRangeChoice.choices(including: range), id: \.self) { choice in
                    Toggle(isOn: Binding(get: { range == choice }, set: { isOn in
                        guard isOn, choice != range else { return }
                        range = choice
                        TempoRangeChoice.choose(choice, in: library)
                    })) {
                        Text(TempoRangeChoice.title(choice))
                        if let suits = TempoRangeChoice.suits(choice) { Text(suits) }
                    }
                    .accessibilityIdentifier("library.tempoRange." + TempoRangeChoice.identifier(choice))
                }
            } header: {
                Text(.settingsTempoRangeFooter)
            }
        } label: {
            Label {
                Text(.settingsTempoRange)
                Text(TempoRangeChoice.title(range))
            } icon: {
                Image(systemName: "metronome")
            }
        }
        .accessibilityIdentifier("library.tempoRange")
    }
}
#endif

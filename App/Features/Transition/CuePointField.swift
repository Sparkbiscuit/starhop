import StarhopCore
import SwiftUI

/// Which field of the transition editor has the keyboard. The editor tells the window it's editing text
/// (`AppModel.isEditingText`) while any of them does, so the plain-key shortcuts (Space, N, 0 to 5) leave
/// the keys to the field.
enum TransitionField: Hashable, Sendable {
    case cueOut
    case cueIn
    case notes
}

/// One cue point (docs/design/m1-screens.md, Transition, 4): "Out of Wasted" or "Into Ritual" (the song's
/// title, ending in an ellipsis if long) and, trailing, a 72pt field for the time, right-aligned in
/// monospaced digits. It takes "1:52" or "112" and shows "1:52"; anything else goes back to what it was; an
/// empty field clears the cue. The change is saved, as one undo step, when the field is left or on Return.
struct CuePointRow: View {
    enum End: Sendable {
        /// Where the mix leaves the first song.
        case out
        /// Where the mix lands in the second song.
        case into
    }

    let transitionID: String
    let end: End
    /// The song the cue is in.
    let song: Song
    /// The stored cue, in seconds into the song.
    let seconds: Double?
    var focus: FocusState<TransitionField?>.Binding

    @Environment(LibraryActions.self) private var actions
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .body) private var fieldWidth: CGFloat = 72
    @State private var text: String

    init(
        transitionID: String, end: End, song: Song, seconds: Double?, focus: FocusState<TransitionField?>.Binding
    ) {
        self.transitionID = transitionID
        self.end = end
        self.song = song
        self.seconds = seconds
        self.focus = focus
        _text = State(initialValue: CueTime.format(seconds))
    }

    private var field: TransitionField { end == .out ? .cueOut : .cueIn }

    private var label: LocalizedStringResource {
        let title = song.display.title
        return end == .out ? .transitionCueOut(title) : .transitionCueIn(title)
    }

    var body: some View {
        // Past the largest standard sizes the 72pt field would leave the words no room, so they stack.
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(spacing: 12))
        layout {
            Text(label)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
                // A tap on the words puts the cursor in the field.
                .contentShape(Rectangle())
                .onTapGesture { focus.wrappedValue = field }
                .accessibilityHidden(true)
            TextField(text: $text, prompt: Text(.transitionCuePlaceholder)) {
                Text(label)
            }
            .labelsHidden()
            // The field's label doesn't reach VoiceOver or Voice Control on iOS (the 1.1 walk): said again here.
            .accessibilityLabel(Text(label))
            .multilineTextAlignment(dynamicTypeSize.isAccessibilitySize ? .leading : .trailing)
            .monospacedDigit()
            .frame(width: dynamicTypeSize.isAccessibilitySize ? nil : fieldWidth)
            .frame(minHeight: 44)
            .focused(focus, equals: field)
            .autocorrectionDisabled()
            #if os(iOS)
            .keyboardType(.numbersAndPunctuation)
            #endif
            .onSubmit {
                commit()
                focus.wrappedValue = nil
            }
        }
        .onChange(of: focus.wrappedValue == field) { wasFocused, isFocused in
            if wasFocused && !isFocused { commit() }
        }
        // A change from somewhere else (an undo, another device) shows once the field is left alone.
        .onChange(of: seconds) { _, new in
            if focus.wrappedValue != field { text = CueTime.format(new) }
        }
        .onDisappear { commit() }
    }

    private func commit() {
        let stored = CueTime.format(seconds)
        let typed = text.trimmingCharacters(in: .whitespaces)
        // Left as it was: the stored cue may have a fraction the field doesn't show, which stays.
        if typed == stored {
            text = stored
            return
        }
        let value: Double?
        if typed.isEmpty {
            value = nil
        } else if let parsed = CueTime.parse(typed) {
            value = parsed
        } else {
            text = stored
            return
        }
        switch end {
        case .out: actions.setOutAt(value, for: transitionID)
        case .into: actions.setInAt(value, for: transitionID)
        }
        text = CueTime.format(value)
    }
}

/// Plays the second song from its cue, for an Apple Music subscriber: "Play Ritual from 1:52", so you hear
/// where you'd bring it in. One song, as everywhere (docs/spec/design.md, listening is single-song only):
/// nothing plays the first song under it. While that song plays the row reads "Pause Ritual"; a tap then
/// pauses it, and the next tap plays from the cue again.
struct CuePlayRow: View {
    let song: Song
    /// Seconds into the song.
    let seconds: Double

    @Environment(PreviewPlayer.self) private var player

    /// Gold words with the glyph before them, as the set page's Add Songs row: an action in a list.
    var body: some View {
        let playing = player.isPlaying(song.id)
        Button {
            if playing {
                player.pause()
            } else {
                player.play(song, from: seconds)
            }
        } label: {
            HStack(spacing: 8) {
                ZStack {
                    if player.isLoading(song.id) {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Image(systemName: playing ? "pause.fill" : "play.fill")
                            .font(.body.weight(.semibold))
                            .contentTransition(.symbolEffect(.replace))
                    }
                }
                Text(playing ? .transitionCuePause(song.display.title) : .transitionCuePlay(song.display.title, CueTime.format(seconds)))
                    .font(.body)
            }
            .foregroundStyle(Color.goldText)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("transition.cuePlay")
    }
}

/// Cue times as the field shows and takes them.
enum CueTime {
    /// "1:52", or "1:02:03" from an hour; "" for no cue. Whole seconds, rounded.
    static func format(_ seconds: Double?) -> String {
        guard let seconds, seconds.isFinite else { return "" }
        // Clamped first: Int(_:) traps on a value outside its range, and a cue is never days long.
        let total = Int(min(max(0, seconds), maxSeconds).rounded())
        let hours = total / 3600
        let minutes = total % 3600 / 60
        let rest = total % 60
        return hours > 0
            ? "\(hours):" + twoDigits(minutes) + ":" + twoDigits(rest)
            : "\(minutes):" + twoDigits(rest)
    }

    /// Seconds from "1:52", "1:02:03" or plain seconds ("112", "112.5"); nil for anything else, such as a
    /// colon with nothing after it or seconds of 60 and over after a colon.
    static func parse(_ text: String) -> Double? {
        guard let seconds = parseUnbounded(text), seconds <= maxSeconds else { return nil }
        return seconds
    }

    /// The longest cue the field takes: 99:59:59.
    static let maxSeconds: Double = 359_999

    private static func parseUnbounded(_ text: String) -> Double? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return nil }
        if !trimmed.contains(":") {
            // Plain seconds: digits, and at most one decimal point.
            guard trimmed.allSatisfy({ $0.isASCII && ($0.isNumber || $0 == ".") }),
                  trimmed.filter({ $0 == "." }).count <= 1, trimmed.first != ".", trimmed.last != ".",
                  let value = Double(trimmed), value.isFinite
            else { return nil }
            return value
        }
        let parts = trimmed.split(separator: ":", omittingEmptySubsequences: false)
        guard (2...3).contains(parts.count),
              parts.allSatisfy({ !$0.isEmpty && $0.count <= 4 && $0.allSatisfy { $0.isASCII && $0.isNumber } })
        else { return nil }
        let numbers = parts.compactMap { Int($0) }
        guard numbers.count == parts.count else { return nil }
        // Every part after the first counts up to 59.
        guard numbers.dropFirst().allSatisfy({ $0 < 60 }) else { return nil }
        return Double(numbers.reduce(0) { $0 * 60 + $1 })
    }

    private static func twoDigits(_ value: Int) -> String {
        value < 10 ? "0\(value)" : "\(value)"
    }
}

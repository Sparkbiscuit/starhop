import StarhopCore
import SwiftUI
#if os(iOS)
import UIKit
#endif

extension Font {
    /// Booth's type: SF Pro at a size `BoothMetrics` has already scaled with Dynamic Type. Every Booth text
    /// goes through here, so how Booth's fonts are made is decided in one place.
    static func booth(_ size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default) -> Font {
        .system(size: size, weight: weight, design: design)
    }
}

/// Booth's type sizes (docs/design/booth.md, Type and colour): the iPhone's, the iPad's and the Mac's, and
/// the iPhone's at 1.25 for iPad portrait. Each is scaled with Dynamic Type relative to `.title` (one
/// `@ScaledMetric` factor), so Booth still follows the user's text size.
struct BoothMetrics {
    enum Size {
        /// iPhone, either orientation.
        case phone
        /// iPad portrait: the iPhone's layout at 1.25 times.
        case padPortrait
        /// iPad landscape and the Mac window.
        case large
        /// An iPhone Duo half open on the table (docs/design/booth.md, Tabletop): the iPhone's sizes, with
        /// Now at 44, Mixed In 96pt tall and the options' cards 60.
        case tabletop
    }

    let size: Size
    /// Dynamic Type's factor, 1 at the default size.
    let scale: CGFloat
    let increasedContrast: Bool

    private func pick(_ phone: CGFloat, _ large: CGFloat) -> CGFloat {
        let base: CGFloat = switch size {
        case .phone, .tabletop: phone
        case .padPortrait: phone * 1.25
        case .large: large
        }
        return (base * scale).rounded()
    }

    var now: CGFloat { size == .tabletop ? (44 * scale).rounded() : pick(40, 56) }
    var upNext: CGFloat { pick(32, 44) }
    var cues: CGFloat { pick(28, 36) }
    var note: CGFloat { pick(22, 26) }
    var optionTitle: CGFloat { pick(24, 28) }
    /// Could Work's titles are two smaller than Proven's, so a guess never looks like your own work.
    var predictedTitle: CGFloat { pick(22, 26) }
    var facts: CGFloat { pick(22, 28) }
    var label: CGFloat { pick(13, 15) }
    var reason: CGFloat { pick(17, 19) }
    /// Now's artists and the bottom bar's words.
    var secondary: CGFloat { pick(20, 22) }
    var button: CGFloat { pick(22, 24) }
    /// Back and Request. Where their words don't fit one line beside each other, the bar shows their glyphs
    /// alone (`BoothScreen.foot`), which VoiceOver still reads by name.
    var barText: CGFloat { secondary }
    var mixedInHeight: CGFloat {
        let base: CGFloat = size == .tabletop ? 96 : 72
        return max(base, (base * scale).rounded())
    }
    var barHeight: CGFloat { max(56, (56 * scale).rounded()) }
    var optionMinHeight: CGFloat {
        let base: CGFloat = size == .tabletop ? 60 : 72
        return max(base, (base * scale).rounded())
    }
    var margin: CGFloat { size == .phone || size == .tabletop ? 16 : 20 }
    var border: CGFloat { increasedContrast ? 2 : 1 }
    /// Section labels go to `boothInk2` with Increase Contrast.
    var labelColor: Color { increasedContrast ? .boothInk2 : .ink3 }
}

/// A Booth section label: NOW, UP NEXT, IN THE SET, PROVEN, COULD WORK, in capitals with 0.08em tracking.
/// On a card (Up Next's `surface2`) `ink3` measures 3.6:1, so the label there is `ink2` (7:1); on black it's
/// `ink3` (4.6:1), as the spec has it.
struct BoothLabel: View {
    let text: LocalizedStringResource
    let metrics: BoothMetrics
    var onCard = false

    init(_ text: LocalizedStringResource, _ metrics: BoothMetrics, onCard: Bool = false) {
        self.text = text
        self.metrics = metrics
        self.onCard = onCard
    }

    var body: some View {
        Text(text)
            .textCase(.uppercase)
            .font(.booth(metrics.label, weight: .semibold))
            .tracking(metrics.label * 0.08)
            .foregroundStyle(onCard && !metrics.increasedContrast ? Color.ink2 : metrics.labelColor)
            .accessibilityAddTraits(.isHeader)
    }
}

/// A key at Booth size: the code in its key colour on a 16% tint, monospaced, 8pt corners. With
/// `played`, the tuning fork says the song is played in this key for the hop, as in the tree (`⑂ 2B`). No
/// key is the badge's shape in a solid `ink3` outline, empty, never a "?" (docs/design/usability-1.md, 2),
/// with a small spinner while `songID` waits to be analysed.
struct BoothKeyBadge: View {
    let key: MusicalKey?
    let size: CGFloat
    var played = false
    var songID: String?

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 8, style: .continuous) }

    var body: some View {
        HStack(spacing: size * 0.2) {
            if played {
                Image(systemName: "tuningfork")
                    .font(.booth(size * 0.75, weight: .semibold))
                    .accessibilityHidden(true)
            }
            // "12B" sets an empty badge's size, so it's as big as a full one.
            Text(verbatim: key.map(KeyName.code) ?? "12B")
                .font(.booth(size, weight: .semibold, design: .monospaced))
                .opacity(key == nil ? 0 : 1)
                // "8A, A minor", as every other key badge says it, not the bare code.
                .accessibilityLabel(Text(verbatim: KeyName.accessibilityLabel(key)))
        }
        .foregroundStyle(key.map { KeyPalette.color($0, scheme: .dark) } ?? Color.boothInk2)
        .padding(.horizontal, size * 0.35)
        .padding(.vertical, size * 0.1)
        .background(key.map { KeyPalette.base($0).opacity(0.16) } ?? .clear, in: shape)
        .overlay {
            if key == nil {
                shape.strokeBorder(Color.ink3, style: EmptyKeyBadge.outline)
                if let songID { KeyFindingSpinner(songID: songID, diameter: size * 0.8) }
            }
        }
        .fixedSize()
    }
}

/// Flames at Booth size, gold: the one other gold besides Mixed In, since flames are gold everywhere.
struct BoothFlames: View {
    let rating: Int
    let size: CGFloat

    /// Nonisolated, as `Flames` does it: a closure written in `body` is main-actor isolated, and SwiftUI
    /// can lay a row out off the main thread.
    private nonisolated static func flame(_: Int) -> Image {
        Image(systemName: "flame.fill")
    }

    var body: some View {
        if rating > 0 {
            HStack(spacing: 1) {
                ForEach(0..<min(rating, 5), id: \.self, content: Self.flame)
            }
            .font(.booth(size, weight: .semibold))
            .foregroundStyle(.starGold)
            .fixedSize()
            .accessibilityElement()
            .accessibilityLabel(Text(.ratingSpoken(rating)))
        }
    }
}

extension BoothPrediction.BandColor {
    var color: Color {
        switch self {
        case .good: .bandGood
        case .trick: .bandTrick
        case .hard: .bandHard
        }
    }
}

/// Words and times for Booth.
enum BoothText {
    /// A time to speak: "3 minutes 12 seconds".
    static func spokenTime(_ seconds: Double) -> String {
        // Clamped as CueTime.format is: Int(_:) traps on infinity or a huge cue from a hand-edited backup
        // (docs/research/2026-11-28-app-bughunt.md, finding 2).
        guard seconds.isFinite else { return "" }
        let whole = Int(min(max(0, seconds), CueTime.maxSeconds).rounded())
        return Duration.seconds(whole).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .wide))
    }

    /// How long the night has run: "2h 10m".
    static func nightLength(_ seconds: TimeInterval) -> String {
        Duration.seconds(Int(seconds)).formatted(.units(allowed: [.hours, .minutes], width: .narrow))
    }

    /// The clock in the strip: "11:42 PM" in the user's own format.
    static func clock(_ date: Date) -> String {
        #if DEBUG
        // `-StarhopBoothClock "11:41 PM"`: a fixed time, for the store screenshots (the real clock says noon).
        if let fixed = DebugFlags.string("StarhopBoothClock") { return fixed }
        #endif
        return date.formatted(date: .omitted, time: .shortened)
    }

    /// Now, read as one element: "Now, brand new chanel$ by Slayyyter, 2B, F sharp major, 126 BPM", and the
    /// position.
    static func spokenNow(_ song: Song, playedKey: MusicalKey?, position: String?) -> String {
        var parts = [String(localized: .boothSpokenNow(song.display.title, song.display.artists))]
        if let playedKey {
            parts.append(String(localized: .mapSpokenPlayedIn(KeyName.accessibilityLabel(playedKey))))
        } else {
            parts.append(KeyName.accessibilityLabel(song.effectiveKey))
        }
        if let bpm = song.effectiveBPM { parts.append(BPMText.accessibilityLabel(bpm)) }
        if let position { parts.append(position) }
        return parts.joined(separator: ", ")
    }
}

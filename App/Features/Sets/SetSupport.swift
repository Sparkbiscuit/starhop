import StarhopCore
import SwiftUI

/// What the Sets screens share: the sizes a set page's rows are built on, the words for a set's size and
/// length, the key colours of its rails and strip, and the small controls both screens use.

/// Sizes (docs/design/m1-screens.md, Sets). A song line and the line between two songs share one column
/// grid: the rail, then the position, then the art, then the title column, so the lines under a song start
/// where its title starts.
@MainActor
enum SetLayout {
    /// The key-colour rail down a set's rows.
    static let railWidth: CGFloat = 3
    /// From the rail to the position.
    static let railGap: CGFloat = 10
    /// From the position to the art.
    static let positionGap: CGFloat = 10
    /// From the art to the title.
    static let artGap: CGFloat = 12
    /// The position's column, "01", at the default text size (it scales with the text).
    static let positionWidth: CGFloat = 24
    /// What the Mac's inset list puts between its edge and a row's content, on each side, whatever the row's
    /// own insets say (measured from a shot, 2026-11-17).
    static let macListInset: CGFloat = 16

    private static var isMac: Bool {
        #if os(macOS)
        true
        #else
        false
        #endif
    }

    /// A song's line: 60pt, 44 on the Mac.
    static var songLine: CGFloat { isMac ? 44 : 60 }
    /// A song's art in its line: 44pt, 32 on the Mac.
    static var songArt: CGFloat { isMac ? 32 : 44 }
    /// The line between two songs: 32pt, 26 on the Mac.
    static var betweenLine: CGFloat { isMac ? 26 : 32 }
    /// A set's row in the Sets list: 72pt at least, 64 on the Mac.
    static var setRow: CGFloat { isMac ? 64 : 72 }

    /// The set mosaic: 56pt, 60 in a window regular across (iPad, an iPhone Duo opened out), 40 on the Mac.
    static func mosaic(_ device: MapDevice) -> CGFloat {
        switch device {
        case .phone: 56
        case .pad: 60
        case .mac: 40
        }
    }

    /// 16pt on iPhone, 20 on iPad and the Mac.
    static func margin(isCompact: Bool) -> CGFloat {
        isCompact ? 16 : 20
    }
}

/// A set's size and length for its row and its page's subtitle: "12 songs, 48 min". The length is the sum
/// of the songs' `durationMs` in the system's abbreviated units, and left out when no song has one.
enum SetSummary {
    static func text(songs: [Song]) -> String {
        let count = String(localized: .setSummarySongs(songs.count))
        guard let length = length(of: songs) else { return count }
        return String(localized: .setSummaryWithLength(count, length))
    }

    static func length(of songs: [Song]) -> String? {
        let milliseconds = songs.compactMap(\.durationMs).filter { $0 > 0 }.reduce(0, +)
        guard milliseconds > 0 else { return nil }
        let units: Set<Duration.UnitsFormatStyle.Unit> = milliseconds < 60_000 ? [.seconds] : [.hours, .minutes]
        return Duration.milliseconds(milliseconds).formatted(.units(allowed: units, width: .abbreviated))
    }
}

/// The key colours a set's rails and key strip are drawn in.
enum SetKeyColor {
    /// A rail segment: the key's colour at 85%, opaque with Increase Contrast. No key: `ink3` at 30%.
    static func rail(_ key: MusicalKey?, highContrast: Bool) -> Color {
        guard let key else { return Color.ink3.opacity(highContrast ? 0.6 : 0.3) }
        return KeyPalette.base(key).opacity(highContrast ? 1 : 0.85)
    }

    /// A key strip segment: the key's colour at 90%, opaque with Increase Contrast. No key: `ink3` at 30%.
    static func strip(_ key: MusicalKey?, highContrast: Bool) -> Color {
        guard let key else { return Color.ink3.opacity(highContrast ? 0.6 : 0.3) }
        return KeyPalette.base(key).opacity(highContrast ? 1 : 0.9)
    }
}

/// A menu item's label: the words with a symbol.
struct SetLabel: View {
    let title: Text
    let symbol: String

    init(_ title: LocalizedStringResource, _ symbol: String) {
        self.title = Text(title)
        self.symbol = symbol
    }

    init(verbatim title: String, _ symbol: String) {
        self.title = Text(verbatim: title)
        self.symbol = symbol
    }

    var body: some View {
        Label {
            title
        } icon: {
            Image.symbol(symbol)
        }
    }
}

extension View {
    /// A list row's insets: the page's margin each side and `top` and `bottom` between rows. The Mac's list
    /// adds an inset of its own that `listRowInsets` doesn't remove, so there the row carries them as padding.
    func setRowInsets(margin: CGFloat, top: CGFloat = 0, bottom: CGFloat = 0) -> some View {
        #if os(macOS)
        listRowInsets(EdgeInsets())
            .padding(EdgeInsets(top: top, leading: max(0, margin - SetLayout.macListInset), bottom: bottom, trailing: max(0, margin - SetLayout.macListInset)))
        #else
        listRowInsets(EdgeInsets(top: top, leading: margin, bottom: bottom, trailing: margin))
        #endif
    }

    /// Secondary text in a row: `ink2`, or the system's secondary on a selected Mac row in the accent colour.
    func setSecondaryText() -> some View {
        modifier(SetSecondaryText())
    }
}

private struct SetSecondaryText: ViewModifier {
    @Environment(\.backgroundProminence) private var prominence

    func body(content: Content) -> some View {
        content.foregroundStyle(prominence == .increased ? AnyShapeStyle(.secondary) : AnyShapeStyle(Color.ink2))
    }
}

/// The gold prominent button in the Sets screens' empty states (`goldInk` on `starGold`, never white on gold).
struct SetsGoldButton: View {
    let title: LocalizedStringResource
    let systemImage: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label {
                Text(title)
            } icon: {
                Image(systemName: systemImage)
            }
            .font(.body.weight(.semibold))
            .foregroundStyle(.goldInk)
            .padding(.horizontal, 6)
        }
        .buttonStyle(.glassProminent)
        .tint(.starGold)
        .controlSize(.large)
    }
}

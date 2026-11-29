import StarhopCore
import SwiftUI

/// One set or chain in the Sets list (docs/design/m1-screens.md, Sets, SetRow): a mosaic of its first four
/// songs' art, its name, "12 songs, 48 min", and under that its keys in order as a strip of colour. At least
/// 72pt tall, 64 on the Mac. The list wraps it in whatever opens the set; it only draws.
///
/// VoiceOver reads the name and the size as one element. The mosaic and the key strip are decoration.
struct SetRow: View {
    let setlist: Setlist

    @Environment(LibraryModel.self) private var library
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @WindowDevice private var device

    var body: some View {
        let songs = setlist.items.compactMap { library.song($0.songID) }
        HStack(spacing: 14) {
            SetMosaic(songs: songs, kind: setlist.kind, size: SetLayout.mosaic(device))
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: setlist.name)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.primary)
                    // One line; at accessibility sizes a name may take two, the row grows with it.
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                Text(verbatim: SetSummary.text(songs: songs))
                    .font(.subheadline)
                    .setSecondaryText()
                    // Whole at accessibility sizes, as the name is: "4 songs, 18…" cut the length.
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                if !songs.isEmpty {
                    SetKeyStrip(keys: songs.map(\.effectiveKey))
                        .padding(.top, 4)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minHeight: SetLayout.setRow - 16, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Mosaic

/// The first four songs' art in a 2x2 grid with no gaps, clipped to a continuous radius of 18% of its size.
/// One song's art fills the square. With fewer than four songs the empty quarters take a key-colour
/// placeholder, the colour of a song in the set. A set with no songs is `surface2` with its symbol in `ink3`.
struct SetMosaic: View {
    let songs: [Song]
    let kind: Setlist.Kind
    let size: CGFloat

    var body: some View {
        ZStack {
            switch songs.count {
            case 0:
                Color.surface2
                Image(systemName: kind.systemImage)
                    .font(.system(size: size * 0.38, weight: .medium))
                    .foregroundStyle(.ink3)
            case 1:
                // A set's cover, not a song's: its star with no code.
                ArtworkView(template: songs[0].artworkURL, size: size, key: songs[0].effectiveKey, cornerRadius: 0, showsCode: false)
            default:
                VStack(spacing: 0) {
                    HStack(spacing: 0) {
                        quarter(0)
                        quarter(1)
                    }
                    HStack(spacing: 0) {
                        quarter(2)
                        quarter(3)
                    }
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.18, style: .continuous))
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func quarter(_ index: Int) -> some View {
        let half = size / 2
        if index < songs.count {
            ArtworkView(template: songs[index].artworkURL, size: half, key: songs[index].effectiveKey, cornerRadius: 0, showsCode: false)
        } else {
            // The colour of a song already shown, round the grid, so the quarter reads as part of the art.
            let key = songs[index % songs.count].effectiveKey
            ZStack {
                Color.surface2
                LinearGradient(
                    colors: [(key.map(KeyPalette.base) ?? Color.ink3).opacity(0.55), (key.map(KeyPalette.base) ?? Color.ink3).opacity(0.18)],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                )
            }
            .frame(width: half, height: half)
        }
    }
}

// MARK: - Key strip

/// A set's keys in order as 4pt segments with 2pt corners and 1.5pt gaps, each in its key's colour at 90%
/// (no key: `ink3` at 30%), at most 120pt wide: each segment is 12pt, or the room per song when there are
/// too many for that. Decoration: VoiceOver skips it.
struct SetKeyStrip: View {
    let keys: [MusicalKey?]

    @Environment(\.colorSchemeContrast) private var contrast

    private static let gap: CGFloat = 1.5
    private static let maxWidth: CGFloat = 120
    private static let maxSegment: CGFloat = 12

    var body: some View {
        let count = max(keys.count, 1)
        let room = (Self.maxWidth - Self.gap * CGFloat(count - 1)) / CGFloat(count)
        let width = max(0.5, min(Self.maxSegment, room))
        HStack(spacing: Self.gap) {
            ForEach(Array(keys.enumerated()), id: \.offset) { _, key in
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(SetKeyColor.strip(key, highContrast: contrast == .increased))
                    .frame(width: width, height: 4)
            }
        }
        .accessibilityHidden(true)
    }
}

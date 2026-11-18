import SwiftUI

/// Import (docs/design/m1-screens.md, Import (iPad and Mac)): the sidebar's Import row. A drop zone and
/// Open Backup…, in one centred column at most 520pt wide, sitting a third of the way down the page (the
/// free room above the column is half the room below it). It follows the system appearance and is titled
/// "Import". Other sources show only once they work (art bar, rule 11): on the Mac, Import from djay
/// (`DjayImportRow`).
///
/// It adds no import logic: the zone and the gold button both ask the window's `ImportModel` for its file
/// picker (`presentImporter`), a file dropped anywhere on the window imports through `RootView`'s drop
/// destination, with the existing drop overlay taking over while it's dragged over, and a file's result
/// shows in the same import sheet as from anywhere else. The zone shows the sheet's own in-progress state
/// ("Opening backup…" with a spinner) once a read has taken 300ms, when the sheet comes up too.
struct ImportScreen: View {
    @Environment(ImportModel.self) private var importer

    /// The least room above and below the column.
    private static let edgeGap: CGFloat = 24

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    // Three springs, one above the column and two below: the column sits a third of the
                    // way down the free room, and never nearer an edge than `edgeGap`.
                    Spacer(minLength: Self.edgeGap)
                    column
                    Spacer(minLength: Self.edgeGap)
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(Color.nightNavy)
        .navigationTitle(Text(.sectionAddSongs))
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    /// Every way in, Jot first in gold (the most common way songs arrive), then Apple Music, Paste Notes,
    /// a file and djay on the Mac, as the empty states list them, with the drop zone under them for files
    /// (docs/design/usability-1.md, 5).
    private var column: some View {
        VStack(spacing: 24) {
            AddChoices()
            ImportDropZone()
        }
        .frame(maxWidth: 520)
        .padding(.horizontal, 20)
    }
}

#if os(macOS)
/// Import from djay (Mac), the first source in the "From" list under Open Backup… (docs/design/m1-screens.md,
/// Import: "a 'From' list under the zone as each source lands"). Plain and native: a full-width row on
/// `surface1`, radius 16 with a hairline, lifting to `surface2` under the pointer; a glyph, "Import from djay"
/// and one line on what comes in; the non-affiliation line under it (docs/spec/legal.md). A click reads the
/// djay library on this Mac (`ImportModel.importFromDjay`) and the result shows in the import sheet; while it
/// reads, a spinner fades in where the glyph was.
private struct DjayImportRow: View {
    @Environment(ImportModel.self) private var importer

    private var isReading: Bool {
        importer.isBusy && importer.origin == .djay
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                importer.importFromDjay()
            } label: {
                HStack(spacing: 12) {
                    ZStack {
                        if isReading {
                            ProgressView()
                                .controlSize(.small)
                                .transition(.opacity)
                        } else {
                            Image(systemName: "music.note.list")
                                .font(.title3)
                                .foregroundStyle(.ink2)
                                .transition(.opacity)
                        }
                    }
                    .frame(width: 28, height: 28)
                    .animation(Motion.standard, value: isReading)
                    .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(.importHomeDjayTitle)
                            .font(.body.weight(.semibold))
                            .foregroundStyle(.primary)
                        Text(.importHomeDjaySubtitle)
                            .font(.subheadline)
                            .foregroundStyle(.ink2)
                    }
                    .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(SourceRowStyle())
            .disabled(importer.isBusy)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("importHome.djay")

            Text(.importHomeDjayNotAffiliated)
                .font(.footnote)
                .foregroundStyle(.ink2)
                .padding(.horizontal, 16)
        }
    }
}

/// A source row's fill and outline: `surface1` with a hairline, `surface2` under the pointer or pressed.
private struct SourceRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        SourceRowChrome(configuration: configuration)
    }
}

private struct SourceRowChrome: View {
    let configuration: ButtonStyleConfiguration

    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovering = false

    private static let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)

    private var isLifted: Bool {
        isEnabled && (isHovering || configuration.isPressed)
    }

    var body: some View {
        configuration.label
            .background(isLifted ? Color.surface2 : Color.surface1, in: Self.shape)
            .overlay(Self.shape.strokeBorder(Color.hairline))
            .contentShape(Self.shape)
            .onHover { isHovering = $0 }
            .animation(Motion.standard, value: isLifted)
    }
}
#endif

/// The drop zone: a button, radius 24 and at least 220pt tall, with a 1.5pt dashed `ink3` outline and no
/// fill. Under the pointer the outline goes `ink2` and the zone fills with `surface1` at 50%. A click runs
/// Open Backup…. Inside, the arrow, "Drop a backup here" and the approved line about the files Starhop
/// opens; while a backup is being read, a spinner and "Opening backup…" instead (the old words fade out
/// before the new ones fade in, with no frame showing two texts).
private struct ImportDropZone: View {
    @Environment(ImportModel.self) private var importer
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .title3) private var glyphSize: CGFloat = 40

    /// A file being read: Import from djay shows its own spinner in its row.
    private var isReading: Bool {
        importer.isBusy && importer.isReadingVisible && importer.origin != .djay
    }

    var body: some View {
        Button {
            importer.presentImporter()
        } label: {
            ZStack {
                if isReading {
                    reading
                        .transition(swap)
                } else {
                    idle
                        .transition(swap)
                }
            }
            .animation(swapAnimation, value: isReading)
            .padding(24)
            .frame(maxWidth: .infinity, minHeight: 220)
        }
        .buttonStyle(DropZoneStyle())
        .disabled(importer.isBusy)
        .accessibilityHint(Text(.addImportFile))
        .accessibilityIdentifier("importHome.dropZone")
    }

    private var idle: some View {
        VStack(spacing: 12) {
            Image(systemName: "square.and.arrow.down")
                .font(.system(size: glyphSize, weight: .regular))
                .foregroundStyle(.ink2)
                .accessibilityHidden(true)
            VStack(spacing: 4) {
                Text(.importHomeDropZoneFileTitle)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.primary)
                Text(.importErrorUnsupportedMessage)
                    .font(.subheadline)
                    .foregroundStyle(.ink2)
            }
        }
        .multilineTextAlignment(.center)
    }

    /// The import sheet's own reading state.
    private var reading: some View {
        VStack(spacing: 14) {
            ProgressView()
                .controlSize(.large)
            Text(importer.origin == .file ? LocalizedStringResource.importReadingFile : .importReading)
                .font(.headline)
                .foregroundStyle(.ink2)
        }
    }

    private var swapAnimation: Animation {
        reduceMotion ? .easeInOut(duration: 0.2) : .easeOut(duration: 0.1)
    }

    /// Out in 0.1s, then in over 0.15s; with Reduce Motion a plain 0.2s fade each way.
    private var swap: AnyTransition {
        if reduceMotion { return .opacity }
        return .asymmetric(
            insertion: .opacity.animation(.easeIn(duration: 0.15).delay(0.1)),
            removal: .opacity.animation(.easeOut(duration: 0.1))
        )
    }
}

/// The zone's outline and fills. Hover and press lift the fill; a disabled zone (a read in progress) stays
/// as it is.
private struct DropZoneStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        DropZoneChrome(configuration: configuration)
    }
}

private struct DropZoneChrome: View {
    let configuration: ButtonStyleConfiguration

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var isHovering = false

    private static let radius: CGFloat = 24

    private var isLifted: Bool {
        isEnabled && (isHovering || configuration.isPressed)
    }

    var body: some View {
        configuration.label
            .background {
                RoundedRectangle(cornerRadius: Self.radius, style: .continuous)
                    .fill(Color.surface1.opacity(isLifted ? 0.5 : 0))
            }
            .overlay {
                // Dashes go `ink2` under Increase Contrast, as every dashed stroke does.
                DashedOutline(radius: Self.radius)
                    .fill(isLifted || contrast == .increased ? Color.ink2 : Color.ink3)
            }
            .contentShape(RoundedRectangle(cornerRadius: Self.radius, style: .continuous))
            .onHover { isHovering = $0 }
            .animation(Motion.standard, value: isLifted)
    }
}

/// A rounded rectangle's dashed outline, 1.5pt of [8, 6], with the dashes stretched a hair so a whole
/// number of them goes round and none is short where the line meets itself (as the drop overlay's frame
/// does). Fill it for the stroke.
private struct DashedOutline: Shape {
    let radius: CGFloat

    private static let lineWidth: CGFloat = 1.5
    private static let dash: (on: CGFloat, off: CGFloat) = (8, 6)

    func path(in rect: CGRect) -> Path {
        let outline = RoundedRectangle(cornerRadius: radius, style: .continuous)
            .path(in: rect.insetBy(dx: Self.lineWidth / 2, dy: Self.lineWidth / 2))
        let period = Self.dash.on + Self.dash.off
        let length = Self.length(of: outline)
        var pattern = [Self.dash.on, Self.dash.off]
        if length > period {
            let stretch = length / (length / period).rounded() / period
            pattern = [Self.dash.on * stretch, Self.dash.off * stretch]
        }
        return outline.strokedPath(StrokeStyle(lineWidth: Self.lineWidth, lineCap: .butt, dash: pattern))
    }

    /// The path's length, with each curve measured along 24 chords.
    private static func length(of path: Path) -> CGFloat {
        var total: CGFloat = 0
        var current = CGPoint.zero
        var start = CGPoint.zero
        func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat { hypot(b.x - a.x, b.y - a.y) }
        func sampled(_ point: (CGFloat) -> CGPoint) -> CGFloat {
            var sum: CGFloat = 0
            var last = point(0)
            for step in 1...24 {
                let next = point(CGFloat(step) / 24)
                sum += distance(last, next)
                last = next
            }
            return sum
        }
        path.forEach { element in
            switch element {
            case let .move(to: point):
                current = point
                start = point
            case let .line(to: point):
                total += distance(current, point)
                current = point
            case let .quadCurve(to: point, control: control):
                let origin = current
                total += sampled { t in
                    let u = 1 - t
                    return CGPoint(
                        x: u * u * origin.x + 2 * u * t * control.x + t * t * point.x,
                        y: u * u * origin.y + 2 * u * t * control.y + t * t * point.y
                    )
                }
                current = point
            case let .curve(to: point, control1: control1, control2: control2):
                let origin = current
                total += sampled { t in
                    let u = 1 - t
                    let a = u * u * u, b = 3 * u * u * t, c = 3 * u * t * t, d = t * t * t
                    return CGPoint(
                        x: a * origin.x + b * control1.x + c * control2.x + d * point.x,
                        y: a * origin.y + b * control1.y + c * control2.y + d * point.y
                    )
                }
                current = point
            case .closeSubpath:
                total += distance(current, start)
                current = start
            }
        }
        return total
    }
}

#if DEBUG
#Preview("Dark") {
    NavigationStack {
        ImportScreen()
    }
    .environment(ImportModel(library: LibraryModel()))
    .preferredColorScheme(.dark)
}

#Preview("Light") {
    NavigationStack {
        ImportScreen()
    }
    .environment(ImportModel(library: LibraryModel()))
    .preferredColorScheme(.light)
}
#endif

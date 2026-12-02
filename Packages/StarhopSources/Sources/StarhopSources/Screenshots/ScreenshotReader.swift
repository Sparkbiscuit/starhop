import CoreGraphics
import Foundation
import ImageIO
import Vision

/// Reads screenshots of a playlist or tracklist into song lines for Paste Notes, on the device
/// (docs/design/screenshot-import.md). Vision's accurate text recognition reads each screenshot with
/// language correction off (it "corrects" titles and names into dictionary words) and the language found
/// automatically (titles mix languages); `ScreenshotRows` turns what it read into rows, and
/// `ScreenshotSongs` joins the screenshots of one list, dropping the rows two of them share.
///
/// Nothing leaves the device.
public struct ScreenshotReader: Sendable {
    public init() {}

    /// Reads `images` in order, as screenshots of one list scrolled down. `progress` is told before each
    /// screenshot is read, from 0, and the rows each gave once it's read.
    public func read(
        _ images: [CGImage], progress: (@Sendable (_ index: Int, _ rows: Int?) -> Void)? = nil
    ) async throws -> ScreenshotSongs {
        var pages: [[ScreenshotRow]] = []
        for (index, image) in images.enumerated() {
            try Task.checkCancellation()
            progress?(index, nil)
            let rows = try await Self.rows(in: image)
            pages.append(rows)
            progress?(index, rows.count)
        }
        return ScreenshotSongs(pages: pages)
    }

    /// Reads one screenshot into rows, off the caller's actor.
    @concurrent
    public static func rows(in image: CGImage) async throws -> [ScreenshotRow] {
        var rows = ScreenshotRows.rows(in: try recognizeNow(image))
        for index in rows.indices where rows[index].key == nil {
            guard let place = rows[index].unreadKey else { continue }
            rows[index].key = try? key(in: image, at: place.rect)
        }
        return rows
    }

    /// Reads one screenshot's text with its places, off the caller's actor.
    @concurrent
    public static func recognize(_ image: CGImage) async throws -> ScreenTextPage {
        try recognizeNow(image)
    }

    /// A key column's cell read again: Vision finds lines of text, and a key that's one letter on its own
    /// ("A") isn't one. So the start of the cell, a letter wide or two, is laid down three times side by side,
    /// enlarged, which reads as "A A A"; three of the same key is the key.
    static func key(in image: CGImage, at rect: CGRect) throws -> String? {
        let cellBounds = rect.integral.intersection(CGRect(x: 0, y: 0, width: image.width, height: image.height))
        guard cellBounds.width >= 4, cellBounds.height >= 4, let cell = image.cropping(to: cellBounds),
              let ink = InkSampler(cell)?.inkBounds() else { return nil }
        // The ink with a margin of a quarter of its height, so the copies sit a letter's gap apart.
        let margin = ink.height * 0.3
        let bounds = ink.insetBy(dx: -margin, dy: -margin).offsetBy(dx: cellBounds.minX, dy: cellBounds.minY)
            .integral.intersection(cellBounds)
        guard let crop = image.cropping(to: bounds) else { return nil }
        let scale = max(1, Int((120 / bounds.height).rounded())), copies = 3
        let tile = CGSize(width: crop.width * scale, height: crop.height * scale)
        guard let context = CGContext(
            data: nil, width: Int(tile.width) * copies, height: Int(tile.height), bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { return nil }
        context.interpolationQuality = .high
        for copy in 0..<copies {
            context.draw(crop, in: CGRect(origin: CGPoint(x: tile.width * CGFloat(copy), y: 0), size: tile))
        }
        guard let tiled = context.makeImage() else { return nil }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        try VNImageRequestHandler(cgImage: tiled, orientation: .up).perform([request])
        // Read as "AAA" or "A A A": one key, three times.
        let text = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined()
            .filter { !$0.isWhitespace }
        guard text.count.isMultiple(of: copies), !text.isEmpty else { return nil }
        let unit = String(text.prefix(text.count / copies))
        guard String(repeating: unit, count: copies) == text else { return nil }
        return ScreenshotText.key(ScreenshotText.latinLookalikes(unit))
    }

    /// Reads one screenshot's text with its places, on this thread.
    public static func recognizeNow(_ image: CGImage) throws -> ScreenTextPage {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        request.automaticallyDetectsLanguage = true
        // Small print matters here (an artist in 13 pt on a 2556-pixel screenshot is 1.5% of its height),
        // and the default skips the smallest text.
        request.minimumTextHeight = 0.006
        let handler = VNImageRequestHandler(cgImage: image, orientation: .up)
        try handler.perform([request])
        let width = CGFloat(image.width), height = CGFloat(image.height)
        let ink = InkSampler(image)
        func pixels(_ box: CGRect) -> CGRect {
            CGRect(x: box.minX * width, y: (1 - box.maxY) * height, width: box.width * width, height: box.height * height)
        }
        let texts: [ScreenText] = (request.results ?? []).compactMap { observation in
            guard let candidate = observation.topCandidates(1).first else { return nil }
            let frame = pixels(observation.boundingBox)
            let text = withoutBadge(candidate, in: frame, ink: ink, pixels: pixels)
            return ScreenText(text: text, confidence: Double(candidate.confidence), frame: frame, contrast: ink?.contrast(in: frame))
        }
        return ScreenTextPage(size: CGSize(width: width, height: height), texts: texts)
    }

    /// The text without an explicit badge read as a letter at its end or start ("Velvet Static E", "E Lumen
    /// Hall"; Vision sometimes reads the badge's E as a B). The letter is a badge when its own box sits on a
    /// filled square rather than the text's background, or when the end of the text, a square as tall as
    /// the line, holds a flat colour that's neither the background nor the text's ink. A title that really
    /// ends in one ("Plan B") keeps it.
    private static func withoutBadge(
        _ candidate: VNRecognizedText, in frame: CGRect, ink: InkSampler?, pixels: (CGRect) -> CGRect
    ) -> String {
        let text = candidate.string
        guard let ink, let background = ink.background(in: frame) else { return text }
        let ranges: [(letter: Range<String.Index>, rest: Range<String.Index>, atEnd: Bool)] = [
            text.firstMatch(of: /\s(\S)$/).map { ($0.output.1.startIndex..<$0.output.1.endIndex, text.startIndex..<$0.range.lowerBound, true) },
            text.firstMatch(of: /^(\S)\s/).map { ($0.output.1.startIndex..<$0.output.1.endIndex, $0.range.upperBound..<text.endIndex, false) },
        ].compactMap { $0 }
        for (letter, rest, atEnd) in ranges where text[letter].first?.isLetter == true {
            let square = CGRect(x: atEnd ? frame.maxX - frame.height : frame.minX, y: frame.minY, width: frame.height, height: frame.height)
            let onFill = (try? candidate.boundingBox(for: letter)?.boundingBox)
                .flatMap { ink.background(in: pixels($0)) }
                .map { abs($0 - background) > 0.15 } ?? false
            if onFill || ink.hasFlatFill(in: square, besides: frame) {
                return String(text[rest]).trimmingCharacters(in: .whitespaces)
            }
        }
        return text
    }

    /// Reads an image file's data (PNG, JPEG, HEIC) as a `CGImage`, the right way up.
    public static func image(from data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            // Big enough for any phone or iPad screenshot; a camera photo is scaled down to it.
            kCGImageSourceThumbnailMaxPixelSize: 4096,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}

/// The screenshot in grey, to measure how strongly each line of text stands out: a title in the label
/// colour against an artist in the secondary label's grey.
struct InkSampler {
    let width: Int
    let height: Int
    let pixels: [UInt8]

    init?(_ image: CGImage) {
        let width = image.width, height = image.height
        self.width = width
        self.height = height
        guard width > 0, height > 0 else { return nil }
        var pixels = [UInt8](repeating: 0, count: width * height)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
            ) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { return nil }
        self.pixels = pixels
    }

    /// The box around everything that isn't the background (the commonest grey) by more than a quarter, in
    /// the first run of ink from the left: the first word or letter. Nil when there's none.
    func inkBounds() -> CGRect? {
        guard let histogram = histogram(in: CGRect(x: 0, y: 0, width: width, height: height)) else { return nil }
        let background = histogram.indices.max { histogram[$0] < histogram[$1] } ?? 0
        func isInk(_ x: Int, _ y: Int) -> Bool { abs(Int(pixels[y * width + x]) - background) > 64 }
        let inkColumns = (0..<width).map { x in (0..<height).contains { isInk(x, $0) } }
        guard let first = inkColumns.firstIndex(of: true) else { return nil }
        // The run ends at a gap wider than a third of the height.
        var last = first, gap = 0
        for x in first..<width {
            if inkColumns[x] {
                last = x
                gap = 0
            } else {
                gap += 1
                if gap > height / 3 { break }
            }
        }
        let rows = (0..<height).filter { y in (first...last).contains { isInk($0, y) } }
        guard let top = rows.first, let bottom = rows.last else { return nil }
        return CGRect(x: first, y: top, width: last - first + 1, height: bottom - top + 1)
    }

    /// Whether `square` holds a flat colour over at least a sixth of it that's neither the background nor
    /// the ink of the text in `line`: a badge's fill.
    func hasFlatFill(in square: CGRect, besides line: CGRect) -> Bool {
        guard let levels = histogram(in: square), let lineLevels = histogram(in: line) else { return false }
        let background = lineLevels.indices.max { lineLevels[$0] < lineLevels[$1] } ?? 0
        let total = levels.reduce(0, +)
        guard total > 0, let ink = inkLevel(lineLevels, background: background) else { return false }
        // The commonest level away from the background, with its near neighbours (a fill is one colour).
        let candidates = levels.indices.filter { abs($0 - background) > 24 }
        guard let fill = candidates.max(by: { levels[$0] < levels[$1] }) else { return false }
        let share = Double((max(0, fill - 4)...min(255, fill + 4)).map { levels[$0] }.reduce(0, +)) / Double(total)
        return share >= 1.0 / 6 && abs(fill - ink) > 40
    }

    /// The grey furthest from the background that at least 3% of the box has: the text's ink.
    private func inkLevel(_ histogram: [Int], background: Int) -> Int? {
        let count = histogram.reduce(0, +)
        let needed = max(1, count * 3 / 100)
        let darker = histogram[..<background].reduce(0, +)
        let lighter = histogram[(background + 1)...].reduce(0, +)
        var seen = 0
        for level in darker >= lighter ? Array(stride(from: 0, to: background, by: 1)) : Array(stride(from: 255, to: background, by: -1)) {
            seen += histogram[level]
            if seen >= needed { return level }
        }
        return nil
    }

    /// The commonest grey in the box, 0 to 1: what the text sits on.
    func background(in frame: CGRect) -> Double? {
        guard let histogram = histogram(in: frame) else { return nil }
        return Double(histogram.indices.max { histogram[$0] < histogram[$1] } ?? 0) / 255
    }

    private func histogram(in frame: CGRect) -> [Int]? {
        let x0 = max(0, Int(frame.minX)), x1 = min(width, Int(frame.maxX.rounded(.up)))
        let y0 = max(0, Int(frame.minY)), y1 = min(height, Int(frame.maxY.rounded(.up)))
        guard x1 > x0, y1 > y0 else { return nil }
        var histogram = [Int](repeating: 0, count: 256)
        for y in y0..<y1 {
            let row = y * width
            for x in x0..<x1 {
                histogram[Int(pixels[row + x])] += 1
            }
        }
        return histogram
    }

    /// The gap between the background (the commonest grey in the box) and the ink (the grey furthest from
    /// it that at least 3% of the box has), 0 to 1.
    func contrast(in frame: CGRect) -> Double? {
        let x0 = max(0, Int(frame.minX)), x1 = min(width, Int(frame.maxX.rounded(.up)))
        let y0 = max(0, Int(frame.minY)), y1 = min(height, Int(frame.maxY.rounded(.up)))
        guard x1 > x0, y1 > y0 else { return nil }
        var histogram = [Int](repeating: 0, count: 256)
        // Every other pixel is plenty.
        var count = 0
        for y in stride(from: y0, to: y1, by: 2) {
            let row = y * width
            for x in stride(from: x0, to: x1, by: 2) {
                histogram[Int(pixels[row + x])] += 1
                count += 1
            }
        }
        guard count > 0 else { return nil }
        let background = histogram.indices.max { histogram[$0] < histogram[$1] } ?? 0
        let needed = max(1, count * 3 / 100)
        // Walk away from the background on the side with more ink, and stop where 3% of the box is behind.
        let darker = histogram[..<background].reduce(0, +)
        let lighter = histogram[(background + 1)...].reduce(0, +)
        var seen = 0
        if darker >= lighter {
            for level in stride(from: 0, to: background, by: 1) {
                seen += histogram[level]
                if seen >= needed { return Double(background - level) / 255 }
            }
        } else {
            for level in stride(from: 255, to: background, by: -1) {
                seen += histogram[level]
                if seen >= needed { return Double(level - background) / 255 }
            }
        }
        return 0
    }
}

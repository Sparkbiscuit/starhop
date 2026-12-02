import CoreGraphics
import Foundation

/// One line of text Vision read off a screenshot: the words, how sure Vision is of them, where they sit,
/// and how strongly they stand out from what's behind them. Plain values, so row assembly can be tested
/// without Vision.
public struct ScreenText: Sendable, Hashable {
    public var text: String
    /// Vision's confidence in the words, 0 to 1.
    public var confidence: Double
    /// Where the words sit, in the image's pixels, with the origin at the top left.
    public var frame: CGRect
    /// How far the ink is from the background, 0 to 1: a title in the label colour is near 1, an artist in
    /// the secondary label's grey near 0.5. Nil when it wasn't measured.
    public var contrast: Double?

    public init(text: String, confidence: Double, frame: CGRect, contrast: Double? = nil) {
        self.text = text
        self.confidence = confidence
        self.frame = frame
        self.contrast = contrast
    }

    var minX: CGFloat { frame.minX }
    var maxX: CGFloat { frame.maxX }
    var minY: CGFloat { frame.minY }
    var maxY: CGFloat { frame.maxY }
    var midY: CGFloat { frame.midY }
    var height: CGFloat { frame.height }
}

/// What one screenshot read as: the size it was, and its lines of text.
public struct ScreenTextPage: Sendable, Hashable {
    public var size: CGSize
    public var texts: [ScreenText]

    public init(size: CGSize, texts: [ScreenText]) {
        self.size = size
        self.texts = texts
    }
}

import Foundation

/// The text a CSV file's bytes hold. Spreadsheets write whatever their platform and settings say, and the
/// file doesn't name it, so this goes by what the bytes allow, strictest first:
///
/// 1. A byte order mark: UTF-8's, or UTF-16's in either order (Excel's "Unicode Text" is UTF-16 little
///    endian). A mark is the file saying what it is, so it comes before any guess.
/// 2. UTF-8 without one, when every byte is valid UTF-8 (plain ASCII is).
/// 3. A single-byte encoding, for what UTF-8 refuses: Windows Latin 1 (an older Excel, or any spreadsheet on
///    Windows), or Mac Roman (Excel for Mac's "CSV (Macintosh)").
///
/// A file that decodes to text with a NUL in it is no CSV: UTF-16 with no byte order mark reads as a NUL
/// between every letter, and a binary file as NULs among its noise. `CSVTable` reads that as no rows rather
/// than import the garbage.
enum CSVEncoding {
    static func decode(_ data: Data) -> String {
        let bytes = [UInt8](data)
        if bytes.starts(with: [0xEF, 0xBB, 0xBF]) {
            let rest = Data(bytes.dropFirst(3))
            return String(data: rest, encoding: .utf8) ?? singleByte(rest)
        }
        if bytes.starts(with: [0xFF, 0xFE]) { return utf16(bytes.dropFirst(2), bigEndian: false) }
        if bytes.starts(with: [0xFE, 0xFF]) { return utf16(bytes.dropFirst(2), bigEndian: true) }
        return String(data: data, encoding: .utf8) ?? singleByte(data)
    }

    /// UTF-16 code units in `bytes`; a half unit at the end (a file cut short) is dropped, and a stray
    /// surrogate becomes U+FFFD rather than losing the file.
    private static func utf16(_ bytes: ArraySlice<UInt8>, bigEndian: Bool) -> String {
        var units: [UInt16] = []
        units.reserveCapacity(bytes.count / 2)
        var index = bytes.startIndex
        while index + 1 < bytes.endIndex {
            let first = UInt16(bytes[index]), second = UInt16(bytes[index + 1])
            units.append(bigEndian ? first << 8 | second : second << 8 | first)
            index += 2
        }
        return String(decoding: units, as: UTF16.self)
    }

    // MARK: - Windows or Mac

    /// Windows Latin 1 or Mac Roman. The two are told apart by where the letters land, since Mac Roman puts
    /// most accented letters in bytes 0x80 to 0x9F, where Windows has curly quotes, dashes and symbols
    /// (and five bytes it has nothing for). Read as Windows, a Mac Roman "Tiësto" is "Ti‘sto" and "Müller"
    /// is "MŸller": punctuation or a symbol with a letter on each side. Windows text puts those where a
    /// person would: spaced dashes, quotes at a word's edge. Without clear evidence for Mac Roman it's
    /// Windows, as before.
    static func singleByte(_ data: Data) -> String {
        let windows = String(data: data, encoding: .windowsCP1252)
        let mac = String(data: data, encoding: .macOSRoman)
        guard let windows else { return mac ?? String(data: data, encoding: .isoLatin1) ?? "" }
        guard let mac else { return windows }
        return looksMacRoman(readAsWindows: windows) ? mac : windows
    }

    /// Whether `windows`, the bytes read as Windows Latin 1, has more that only Mac Roman explains than
    /// Windows does.
    static func looksMacRoman(readAsWindows windows: String) -> Bool {
        let scalars = Array(windows.unicodeScalars)
        var macEvidence = 0
        var windowsEvidence = 0
        for index in scalars.indices where !scalars[index].isASCII {
            let scalar = scalars[index]
            let before = index > scalars.startIndex ? scalars[index - 1] : nil
            let after = index + 1 < scalars.endIndex ? scalars[index + 1] : nil
            let followsLetter = before?.properties.isAlphabetic == true
            let flanked = followsLetter && after?.properties.isAlphabetic == true
            if scalar.properties.generalCategory == .control {
                // A byte Windows has no character for: only Mac Roman has a letter there.
                macEvidence += 3
            } else if scalar.properties.isAlphabetic {
                // Mac Roman's ä, ö, ü, é and ë land on Š, š, Ÿ, Ž and the like, which Western Windows text
                // hardly ever has after another letter. (œ and Œ are French, so they're no evidence.)
                if followsLetter, "ŠšŽžŸ".unicodeScalars.contains(scalar) { macEvidence += 1 }
            } else if scalar == "\u{2019}" {
                // An apostrophe: Windows text has them inside words ("Don't").
                windowsEvidence += 1
            } else if flanked {
                macEvidence += 1
            } else if Self.windowsPunctuation.contains(scalar) {
                windowsEvidence += 1
            }
        }
        return macEvidence > windowsEvidence
    }

    /// The quotes, dashes and signs Windows Latin 1 keeps in bytes 0x80 to 0x9F.
    private static let windowsPunctuation: Set<Unicode.Scalar> = [
        "\u{2018}", "\u{201C}", "\u{201D}", "\u{201A}", "\u{201E}", "\u{2013}", "\u{2014}", "\u{2026}", "\u{2022}",
        "\u{2122}", "\u{20AC}",
    ]
}

import Foundation

/// A CSV file as rows of fields (RFC 4180, forgivingly): quoted fields with doubled quotes, commas and line
/// breaks inside quotes, CRLF or LF, a byte order mark, and a semicolon or tab instead of the comma when the
/// header line says so (a spreadsheet in a comma locale writes semicolons). Blank lines are dropped.
public struct CSVTable: Sendable, Hashable {
    public var rows: [[String]]

    public init(rows: [[String]]) {
        self.rows = rows
    }

    /// Reads `data` in the encoding it holds (`CSVEncoding`): UTF-16 or UTF-8 by their byte order mark, else
    /// UTF-8, else Windows Latin 1 or Mac Roman (an older spreadsheet's export).
    public init(data: Data) {
        self.init(text: CSVEncoding.decode(data))
    }

    /// A text with a NUL in it isn't a CSV (UTF-16 read as bytes, a binary file): no rows.
    public init(text: String) {
        if text.utf8.contains(0) {
            rows = []
            return
        }
        var text = Substring(text)
        if text.first == "\u{FEFF}" { text = text.dropFirst() }
        // Excel's "sep=;" first line names the separator.
        var delimiter: Character?
        if text.prefix(4).lowercased() == "sep=", let end = text.firstIndex(where: \.isNewline) {
            let line = text[..<end].dropFirst(4)
            delimiter = line.count == 1 ? line.first : nil
            text = text[text.index(after: end)...]
        }
        rows = Self.parse(text, delimiter: delimiter ?? Self.delimiter(for: text))
    }

    /// The header line's most common separator among comma, semicolon and tab, outside quotes.
    static func delimiter(for text: Substring) -> Character {
        var counts: [Character: Int] = [",": 0, ";": 0, "\t": 0]
        var inQuotes = false
        for character in text {
            if character == "\"" { inQuotes.toggle() }
            if !inQuotes, character == "\n" || character == "\r\n" || character == "\r" { break }
            if !inQuotes, counts[character] != nil { counts[character, default: 0] += 1 }
        }
        let best = counts.max { a, b in a.value == b.value ? a.key != "," && b.key == "," : a.value < b.value }
        return (best?.value ?? 0) > 0 ? best?.key ?? "," : ","
    }

    /// Walks Unicode scalars rather than Characters: every separator and quote is one scalar, and a CR LF
    /// pair is read as one line break.
    static func parse(_ text: Substring, delimiter: Character) -> [[String]] {
        let separator = delimiter.unicodeScalars.first ?? ","
        var rows: [[String]] = []
        var row: [String] = []
        var field = String.UnicodeScalarView()
        var inQuotes = false
        var fieldWasQuoted = false
        var iterator = text.unicodeScalars.makeIterator()
        var pending: Unicode.Scalar?

        func endField() {
            let value = String(field)
            row.append(fieldWasQuoted ? value : value.trimmingCharacters(in: .whitespaces))
            field = String.UnicodeScalarView()
            fieldWasQuoted = false
        }
        func endRow() {
            endField()
            if !(row.count == 1 && row[0].isEmpty) { rows.append(row) }
            row = []
        }

        while let scalar = pending ?? iterator.next() {
            pending = nil
            if inQuotes {
                if scalar == "\"" {
                    let next = iterator.next()
                    if next == "\"" {
                        field.append("\"")
                    } else {
                        inQuotes = false
                        pending = next
                    }
                } else {
                    field.append(scalar)
                }
                continue
            }
            switch scalar {
            case "\"" where field.allSatisfy({ $0 == " " || $0 == "\t" }):
                inQuotes = true
                fieldWasQuoted = true
                field = String.UnicodeScalarView()
            case separator:
                endField()
            case "\r":
                endRow()
                let next = iterator.next()
                if next != "\n" { pending = next }
            case "\n":
                endRow()
            default:
                field.append(scalar)
            }
        }
        if !field.isEmpty || !row.isEmpty || fieldWasQuoted { endRow() }
        return rows
    }
}

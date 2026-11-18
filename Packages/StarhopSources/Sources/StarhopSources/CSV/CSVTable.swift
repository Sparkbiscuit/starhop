import Foundation

/// A CSV file as rows of fields (RFC 4180, forgivingly): quoted fields with doubled quotes, commas and line
/// breaks inside quotes, CRLF or LF, a byte order mark, and a semicolon or tab instead of the comma when the
/// header line says so (a spreadsheet in a comma locale writes semicolons). Blank lines are dropped.
public struct CSVTable: Sendable, Hashable {
    public var rows: [[String]]

    public init(rows: [[String]]) {
        self.rows = rows
    }

    /// Reads `data` as UTF-8, or as Windows Latin 1 when it isn't (an old spreadsheet's export).
    public init(data: Data) {
        let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .windowsCP1252) ?? ""
        self.init(text: text)
    }

    public init(text: String) {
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

    static func parse(_ text: Substring, delimiter: Character) -> [[String]] {
        var rows: [[String]] = []
        var row: [String] = []
        var field = ""
        var inQuotes = false
        var fieldWasQuoted = false
        var iterator = text.makeIterator()
        var pending: Character?

        func endField() {
            row.append(fieldWasQuoted ? field : field.trimmingCharacters(in: .whitespaces))
            field = ""
            fieldWasQuoted = false
        }
        func endRow() {
            endField()
            if !(row.count == 1 && row[0].isEmpty) { rows.append(row) }
            row = []
        }

        while let character = pending ?? iterator.next() {
            pending = nil
            if inQuotes {
                if character == "\"" {
                    let next = iterator.next()
                    if next == "\"" {
                        field.append("\"")
                    } else {
                        inQuotes = false
                        pending = next
                    }
                } else {
                    field.append(character)
                }
                continue
            }
            switch character {
            case "\"" where field.trimmingCharacters(in: .whitespaces).isEmpty:
                inQuotes = true
                fieldWasQuoted = true
                field = ""
            case delimiter:
                endField()
            case "\n", "\r\n", "\r":
                endRow()
            default:
                field.append(character)
            }
        }
        if !field.isEmpty || !row.isEmpty || fieldWasQuoted { endRow() }
        return rows
    }
}

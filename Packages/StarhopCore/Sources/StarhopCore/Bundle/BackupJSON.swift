import Foundation

/// The JSON coders for the native backup and the database's JSON columns.
///
/// Dates are whole epoch milliseconds (`EpochMilliseconds`), as in the web bundle, so the two versions
/// read alike and a date survives any number of round trips. Keys are sorted so the same library always
/// writes the same bytes.
public enum BackupJSON {
    public static func makeEncoder(prettyPrinted: Bool = true) -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = prettyPrinted
            ? [.sortedKeys, .withoutEscapingSlashes, .prettyPrinted]
            : [.sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(EpochMilliseconds.milliseconds(date))
        }
        return encoder
    }

    public static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let milliseconds = try container.decode(Double.self)
            guard milliseconds.isFinite else {
                throw DecodingError.dataCorruptedError(in: container, debugDescription: "A date is epoch milliseconds.")
            }
            return EpochMilliseconds.date(milliseconds)
        }
        return decoder
    }
}

import Foundation

/// The counts and tempos a card puts into words. The app supplies the localized wording.
public struct ShareCardDetails: Sendable {
    public enum Summary: Equatable, Sendable {
        case mixes(Int)
        case path(Int, first: Double, last: Double)
        case songs(Int)
        case setTempo(Int, bpm: Double)
        case setRange(Int, low: Double, high: Double)
    }

    public let summary: Summary
    public let listedCount: Int
    public let remainingCount: Int

    /// `tempos` are the songs listed, in order; `more` counts songs past them whose tempos aren't known (a share
    /// link's `m`), so nothing is ever sized from it.
    public init(isPath: Bool, tempos: [Double?], more: Int = 0) {
        let count = tempos.count + min(max(more, 0), Int.max - tempos.count)
        listedCount = count > 12 ? 11 : count
        remainingCount = count - listedCount

        let known = tempos.compactMap { bpm in bpm.flatMap { $0.isFinite ? $0.rounded() : nil } }
        if isPath {
            let mixes = max(0, count - 1)
            if known.count == count, let first = known.first, let last = known.last {
                summary = .path(mixes, first: first, last: last)
            } else {
                summary = .mixes(mixes)
            }
        } else if known.count == count, let low = known.min(), let high = known.max() {
            summary = low == high ? .setTempo(count, bpm: low) : .setRange(count, low: low, high: high)
        } else {
            summary = .songs(count)
        }
    }

    public static func storeLink(providerToken: String, campaign: String = "sharecard") -> URL {
        let base = "https://apps.apple.com/app/"
        guard !providerToken.isEmpty else { return URL(string: base + "id6835251078")! }
        var parts = URLComponents(string: base + "apple-store/id6835251078")!
        parts.queryItems = [
            URLQueryItem(name: "pt", value: providerToken),
            URLQueryItem(name: "ct", value: campaign),
            URLQueryItem(name: "mt", value: "8"),
        ]
        return parts.url!
    }
}

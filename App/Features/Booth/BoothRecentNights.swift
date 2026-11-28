import StarhopCore
import SwiftUI

/// Recent Nights (docs/design/booth.md, Back and End: "Ending without saving keeps the night in Booth's
/// history for 7 days, so nothing is lost"): the nights ended in the last week, newest first, each with the
/// day, how many songs and how long, Save as a Set and, where it applies, Resume. Booth's empty state lists
/// them under its search while nothing is typed, and the end sheet lists them under its buttons.
///
/// Plain on purpose: Booth's cards (`surface1`, 14pt corners), its label and its capsule buttons. Nothing
/// here is a design of its own.
struct BoothRecentNights: View {
    let metrics: BoothMetrics
    /// Resume puts a night back as the open one. The end sheet leaves it out: ending one night to open
    /// another from there would swap the night under the sheet.
    var allowsResume = true

    @Environment(BoothModel.self) private var booth
    @Environment(LibraryModel.self) private var library
    @Environment(LibraryActions.self) private var actions
    @Environment(\.proGate) private var proGate
    /// The nights saved as sets from this list, so their button says so.
    @State private var saved: Set<String> = []

    var body: some View {
        let nights = booth.recentNights.filter { $0.id != booth.night?.id }
        if !nights.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                BoothLabel(.boothRecentNights, metrics)
                    .padding(.top, 12)
                ForEach(nights) { ended in
                    row(ended)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("booth.recent")
        }
    }

    private func row(_ ended: BoothStore.Ended) -> some View {
        let night = ended.night
        let songs = String(localized: .boothEndSongs(night.played.count))
        let length = ended.endedAt.timeIntervalSince(night.startedAt ?? ended.endedAt)
        let isSaved = saved.contains(ended.id)
        return VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: when(night.startedAt ?? ended.endedAt))
                    .font(.booth(metrics.reason, weight: .semibold))
                    .foregroundStyle(Color.boothInk)
                // "3 songs" under a minute, not "3 songs, 0m", as the end sheet has it.
                Group {
                    if length < 60 {
                        Text(verbatim: songs)
                    } else {
                        Text(.boothEndCount(songs, BoothText.nightLength(length)))
                    }
                }
                .font(.booth(metrics.reason * 0.85))
                .foregroundStyle(Color.boothInk2)
                // The first and the last song, so two nights are never twins ("Wasted → Ritual").
                if let ends = firstAndLast(night) {
                    Text(.boothRecentFromTo(ends.first, ends.last))
                        .font(.booth(metrics.reason * 0.85))
                        .foregroundStyle(Color.boothInk2)
                        .lineLimit(2)
                }
            }
            .accessibilityElement(children: .combine)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) { buttons(ended, isSaved: isSaved) }
                VStack(alignment: .leading, spacing: 10) { buttons(ended, isSaved: isSaved) }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.surface1, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("booth.recent.row.\(ended.id)")
    }

    /// When the night started: "Tonight, 9:40 PM" or "Last night, 11:05 PM" for one that started in the evening
    /// or the small hours (from 5 PM to 5 AM, a gig from 10pm to 2am included), "Today, 10:40 AM" or
    /// "Yesterday, 2:15 PM" for one that started in the daytime (`BoothNightDay`), else "Sat, Nov 22, 9:40 PM".
    /// The time is in the user's own format. Every card said "Tonight" by day (the Nick pass, 2026-11-25).
    private func when(_ start: Date) -> String {
        let day: String
        switch BoothNightDay(start: start, now: Date()) {
        case .tonight: day = String(localized: .boothRecentTonight)
        case .today: day = String(localized: .boothRecentToday)
        case .lastNight: day = String(localized: .boothRecentLastNight)
        case .yesterday: day = String(localized: .boothRecentYesterday)
        case .earlier: day = start.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
        }
        return String(localized: .boothRecentWhen(day, BoothText.clock(start)))
    }

    /// The titles of the first and the last song the night played, where the library has them now (a song
    /// re-keyed since is followed to its new ID); nil when either is gone.
    private func firstAndLast(_ night: BoothNight) -> (first: String, last: String)? {
        func title(_ id: String?) -> String? {
            id.flatMap { library.liveSongID(for: $0) }.flatMap { library.song($0) }?.display.title
        }
        guard let first = title(night.played.first?.songID), let last = title(night.played.last?.songID) else { return nil }
        return (first, last)
    }

    @ViewBuilder
    private func buttons(_ ended: BoothStore.Ended, isSaved: Bool) -> some View {
        Button {
            // A new set, so the free plan's one may be taken.
            guard proGate(.newSet), booth.saveAsSet(ended, using: actions) != nil else { return }
            saved.insert(ended.id)
            BoothHaptics.success()
        } label: {
            Label {
                Text(isSaved ? .boothSaveTransitionsSaved : .boothEndSaveSet)
            } icon: {
                Image(systemName: isSaved ? "checkmark" : "list.number")
            }
            .labelStyle(.titleAndIcon)
            .modifier(RecentButtonLook(metrics: metrics))
        }
        .buttonStyle(.plain)
        .disabled(isSaved)
        .accessibilityIdentifier("booth.recent.saveSet.\(ended.id)")
        if allowsResume {
            Button {
                booth.resume(ended)
                Haptics.selection()
            } label: {
                Label {
                    Text(.boothRecentResume)
                } icon: {
                    Image(systemName: "arrow.uturn.forward")
                }
                .labelStyle(.titleAndIcon)
                .modifier(RecentButtonLook(metrics: metrics))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("booth.recent.resume.\(ended.id)")
        }
    }
}

/// The capsule a Recent Nights button wears: Booth's neutral `surface3`, 44pt tall at least.
private struct RecentButtonLook: ViewModifier {
    let metrics: BoothMetrics

    func body(content: Content) -> some View {
        content
            .font(.booth(metrics.reason * 0.85, weight: .semibold))
            .foregroundStyle(Color.boothInk)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 16)
            .frame(minHeight: 44)
            .background(Color.surface3, in: Capsule())
            .contentShape(Capsule())
    }
}

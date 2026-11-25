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
    @Environment(LibraryActions.self) private var actions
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

    /// When the night started: "Tonight, 9:40 PM" for a night that started today, "Last night, 11:05 PM" for one
    /// that started yesterday (a gig from 10pm to 2am included), else "Sat, Nov 22, 9:40 PM". The time is in
    /// the user's own format. Several nights in one evening each said only "Tonight" (the Nick pass, 2026-11-25).
    private func when(_ start: Date) -> String {
        let calendar = Calendar.current
        let day: String
        if calendar.isDateInToday(start) {
            day = String(localized: .boothRecentTonight)
        } else if calendar.isDateInYesterday(start) {
            day = String(localized: .boothRecentLastNight)
        } else {
            day = start.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
        }
        return String(localized: .boothRecentWhen(day, BoothText.clock(start)))
    }

    @ViewBuilder
    private func buttons(_ ended: BoothStore.Ended, isSaved: Bool) -> some View {
        Button {
            if booth.saveAsSet(ended, using: actions) != nil {
                saved.insert(ended.id)
                BoothHaptics.success()
            }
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

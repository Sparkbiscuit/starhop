import StarhopCore
import SwiftUI

/// The credits Starhop owes (About, Acknowledgements): GRDB.swift's MIT notice, and the Creative Commons songs the
/// key model learned from, each with its creator, title and licence (`KeyModelCredits`, which
/// Tools/analysis-train/credits.py writes from the training data). GRDB is the only package the app links; the
/// key model is the only thing in it made from other people's work.
struct AcknowledgementsView: View {
    var body: some View {
        List {
            Section {
                Text(.aboutAckIntro)
                    .foregroundStyle(Color.ink2)
            }
            .listRowBackground(Color.clear)

            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text(verbatim: "GRDB.swift")
                        .font(.headline)
                    Text(.aboutAckGrdb)
                        .font(.subheadline)
                        .foregroundStyle(Color.ink2)
                    Text(verbatim: AcknowledgementNotices.grdbLicence)
                        .font(.caption)
                        .foregroundStyle(Color.ink3)
                        .textSelection(.enabled)
                }
                .padding(.vertical, 4)
                .accessibilityIdentifier("about.ack.grdb")
            }
            .aboutRowSurface()

            Section {
                Text(.aboutAckKeyModelBody(KeyModelCredits.tracks.count))
                    .font(.subheadline)
                    .accessibilityIdentifier("about.ack.keyModel")
            } header: {
                Text(.aboutAckKeyModelTitle)
            }
            .aboutRowSurface()

            Section {
                ForEach(KeyModelCredits.Licence.allCases, id: \.self) { licence in
                    Link(destination: licence.url) {
                        HStack {
                            Text(verbatim: licence.name)
                            Spacer(minLength: 8)
                            Image(systemName: "arrow.up.right")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(Color.ink3)
                                .accessibilityHidden(true)
                        }
                        .contentShape(Rectangle())
                    }
                    .foregroundStyle(.primary)
                }
            } header: {
                Text(.aboutAckLicences)
            }
            .aboutRowSurface()

            Section {
                ForEach(KeyModelCredits.tracks) { track in
                    CreditRow(track: track)
                }
            } header: {
                Text(.aboutAckSongs)
            }
            .aboutRowSurface()
        }
        #if os(iOS)
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Color.nightNavy)
        #endif
        .accessibilityIdentifier("about.acknowledgements.list")
    }
}

/// One song: its page on the Free Music Archive, with the artist, the title and the licence it's shared under.
private struct CreditRow: View {
    let track: KeyModelCredits.Track

    var body: some View {
        Link(destination: URL(string: track.url) ?? AboutLinks.support) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: track.title)
                    .foregroundStyle(.primary)
                Text(verbatim: track.artist + " · " + (track.licenceKind?.name ?? track.licence))
                    .font(.subheadline)
                    .foregroundStyle(Color.ink2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .accessibilityElement(children: .combine)
    }
}

/// Acknowledgements on iPhone, iPad and the Mac, as a sheet with Done.
struct AcknowledgementsSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            AcknowledgementsView()
                .navigationTitle(Text(.aboutAcknowledgements))
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button {
                            dismiss()
                        } label: {
                            Text(.actionDone)
                        }
                        .accessibilityIdentifier("about.acknowledgements.done")
                    }
                }
        }
        .preferredColorScheme(.dark)
        #if os(macOS)
        .frame(width: 520, height: 600)
        #endif
    }
}

/// Third-party notices that have to travel with the app. Not words of the app's own, so they're not in the
/// string catalog.
enum AcknowledgementNotices {
    /// GRDB.swift's LICENSE, as published (https://github.com/groue/GRDB.swift, version 7.12.0, the one
    /// Packages/StarhopStore/Package.resolved pins): the MIT licence asks that its copyright notice and
    /// permission notice go with copies.
    static let grdbLicence = """
    Copyright (C) 2015-2025 Gwendal Roué

    Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

    The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

    THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
    """
}

#Preview("Acknowledgements") {
    AcknowledgementsSheet()
}

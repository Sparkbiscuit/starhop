import SwiftUI

/// About Starhop (docs/spec/legal.md): the version and build, the three pages (Support, Privacy Policy, Terms
/// of Use), the non-affiliation line, and the acknowledgements. It's reachable on every device:
/// - iPhone: the Library's More menu (`LibrarySortMenu`) presents `AboutSheet`.
/// - iPad: the same menu, and a quiet row at the foot of the sidebar (`AboutSidebarFoot`).
/// - Mac: the app menu's About panel (`AboutPanel`, with the same lines) and the About tab of Settings
///   (`StarhopSettingsView`), which shows this view.
///
/// The purchase rows (Restore Purchases, Redeem Code, Manage Subscription) go in `AboutPurchaseRows`, which has
/// a file of its own so the StoreKit work can fill it without touching this one.
struct AboutView: View {
    #if DEBUG
    @State private var showingAcknowledgements = DebugLaunch.aboutMode == .acknowledgments
    #else
    @State private var showingAcknowledgements = false
    #endif

    var body: some View {
        Form {
            Section {
                AboutHeader()
            }
            .listRowBackground(Color.clear)

            Section {
                AboutLinkRow(title: .aboutSupport, url: AboutLinks.support, identifier: "about.support")
                AboutLinkRow(title: .aboutPrivacy, url: AboutLinks.privacy, identifier: "about.privacy")
                AboutLinkRow(title: .aboutTerms, url: AboutLinks.terms, identifier: "about.terms")
            }
            .aboutRowSurface()

            // PURCHASE ROWS: Restore Purchases, Redeem Code and Manage Subscription belong here, as a Section.
            // They're AboutPurchaseRows' (App/About/AboutPurchaseRows.swift), written with the StoreKit work.
            AboutPurchaseRows()

            Section {
                Button {
                    showingAcknowledgements = true
                } label: {
                    HStack {
                        Text(.aboutAcknowledgements)
                        Spacer(minLength: 8)
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Color.ink3)
                            .accessibilityHidden(true)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("about.acknowledgements")
            }
            .aboutRowSurface()

            Section {
                Text(.aboutNotAffiliated)
                    .font(.footnote)
                    .foregroundStyle(Color.ink2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("about.notAffiliated")
            }
            .listRowBackground(Color.clear)
        }
        .formStyle(.grouped)
        #if os(iOS)
        .scrollContentBackground(.hidden)
        .background(Color.nightNavy)
        #endif
        .accessibilityIdentifier("about")
        .sheet(isPresented: $showingAcknowledgements) {
            AcknowledgementsSheet()
        }
    }
}

/// The hop, the name and the version.
private struct AboutHeader: View {
    var body: some View {
        VStack(spacing: 10) {
            StarhopMark(animated: false, size: 72)
            Text(.appName)
                .font(.title2.weight(.semibold))
            Text(verbatim: AboutVersion.line)
                .font(.subheadline)
                .foregroundStyle(Color.ink2)
                .accessibilityIdentifier("about.version")
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }
}

/// A row that opens a page in the browser: the words, and the arrow that says it leaves the app.
private struct AboutLinkRow: View {
    let title: LocalizedStringResource
    let url: URL
    let identifier: String

    var body: some View {
        Link(destination: url) {
            HStack {
                Text(title)
                Spacer(minLength: 8)
                Image(systemName: "arrow.up.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.ink3)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .foregroundStyle(.primary)
        .accessibilityIdentifier(identifier)
    }
}

/// The three pages (docs/plans/sprint-2026-11-28.md: live under christoforakis.com/starhop).
enum AboutLinks {
    static let support = URL(string: "https://christoforakis.com/starhop/support/")!
    static let privacy = URL(string: "https://christoforakis.com/starhop/privacy/")!
    static let terms = URL(string: "https://christoforakis.com/starhop/terms/")!
}

/// "Version 0.1.0 (758)": the marketing version and the build the release scripts stamp.
enum AboutVersion {
    static var marketing: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "" }
    static var build: String { Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "" }

    static var line: String {
        String(localized: .aboutVersion(marketing, build))
    }
}

extension View {
    /// The grouped rows' own surface over the night: `surface1` on iPhone and iPad (as the transition editor's);
    /// the Mac's are the system's, like System Settings.
    func aboutRowSurface() -> some View {
        #if os(iOS)
        listRowBackground(Color.surface1)
        #else
        self
        #endif
    }
}

#if os(iOS)
/// About on iPhone and iPad, as a sheet with Done.
struct AboutSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            AboutView()
                .navigationTitle(Text(.aboutTitle))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button {
                            dismiss()
                        } label: {
                            Text(.actionDone)
                        }
                        .accessibilityIdentifier("about.done")
                    }
                }
        }
        .preferredColorScheme(.dark)
    }
}

/// A quiet "About Starhop" row at the very foot of the iPad sidebar, under iCloud sync's status, which it
/// follows in type and colour. One modifier on the sidebar list is all `RegularRoot` carries.
struct AboutSidebarFoot: ViewModifier {
    @State private var showing = false

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .bottom, spacing: 0) {
                Button {
                    showing = true
                } label: {
                    Label {
                        Text(.aboutTitle)
                    } icon: {
                        Image(systemName: "info.circle")
                    }
                    .font(.footnote)
                    .foregroundStyle(Color.ink2)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.leading, 31)
                .padding(.trailing, 20)
                .accessibilityIdentifier("sidebar.about")
            }
            .sheet(isPresented: $showing) {
                AboutSheet()
            }
    }
}
#endif

#if os(macOS)
/// Starhop > Settings… (⌘,): General (iCloud sync and the tempo range, `SyncSettingsView`) and About.
struct StarhopSettingsView: View {
    private enum Tab { case general, about }
    #if DEBUG
    @State private var tab = DebugLaunch.aboutMode == nil ? Tab.general : .about
    #else
    @State private var tab = Tab.general
    #endif

    var body: some View {
        TabView(selection: $tab) {
            SyncSettingsView()
                .tag(Tab.general)
                .tabItem { Label { Text(.settingsTabGeneral) } icon: { Image(systemName: "gearshape") } }
            AboutView()
                .frame(width: 460)
                .fixedSize(horizontal: false, vertical: true)
                .tag(Tab.about)
                .tabItem { Label { Text(.settingsTabAbout) } icon: { Image(systemName: "info.circle") } }
        }
    }
}
#endif

#Preview("About") {
    #if os(iOS)
    AboutSheet()
    #else
    AboutView().frame(width: 460, height: 560)
    #endif
}

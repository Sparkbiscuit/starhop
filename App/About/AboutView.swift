import StarhopCore
import SwiftUI

/// About Starhop (docs/spec/legal.md): the version and build, the plan line (`AboutPlanLine`), Give a Friend Two
/// Weeks of Pro while the offer lasts (`GiftOffer`), the three pages (Support, Privacy Policy, Terms of Use), the
/// non-affiliation line, and the acknowledgements. It's reachable on every device:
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

            // Give a Friend Two Weeks of Pro, under the plan line, for everyone, until the offer ends
            // (docs/design/gift-pro.md).
            if GiftOffer.isAvailable() {
                Section {
                    AboutGiftRow()
                }
                .aboutRowSurface()
            }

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
        // See Plans puts the plans sheet over About (iPhone and iPad) or in the Settings window (the Mac).
        .presentsPlans()
    }
}

/// The icon, the wordmark, the version, and the plan under it.
private struct AboutHeader: View {
    /// The wordmark's size against About's 20 pt of cap height: 1 at the default text size, growing with title2,
    /// never under 1 (the art director's spec for About).
    @ScaledMetric(relativeTo: .title2) private var wordmarkScale: CGFloat = 1

    var body: some View {
        let cap = 20 * max(1, wordmarkScale)
        // The plan sits close under the version: two lines of the same quiet facts.
        VStack(spacing: 4) {
            VStack(spacing: 10) {
                ZStack(alignment: Alignment(horizontal: .center, vertical: .lastTextBaseline)) {
                    // The name's line as the text laid it out, hidden: the gap from its baseline to the version
                    // line stays what it was when the name was text.
                    Text(.appName)
                        .font(.title2.weight(.semibold))
                        .hidden()
                    AboutLockup(cap: cap)
                }
                Text(verbatim: AboutVersion.line)
                    .font(.subheadline)
                    .foregroundStyle(Color.ink2)
                    .accessibilityIdentifier("about.version")
            }
            .accessibilityElement(children: .combine)
            AboutPlanLine()
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }
}

/// The app's icon over the wordmark (docs/design/about-icon: the art director's call on Nick's note of
/// 2026-12-01, which retired the three-star hop here). The tile is the icon as the system draws it, from
/// AppIcon.icon by `ictool`: the iOS tile on iPhone and iPad, the Mac's on the Mac, decorative to VoiceOver. It's
/// 3 times the cap height (60 pt at 20) up to 80 pt, centred over the wordmark's file, with 0.9 times the cap
/// height (18 pt at 20) from its bottom edge to the cap top, which keeps the comet's light clear of its corner.
/// The lockup ends at the wordmark's baseline, so it stands on a line of text by it.
private struct AboutLockup: View {
    let cap: CGFloat

    var body: some View {
        let tile = min(3 * cap, 80)
        VStack(spacing: 0) {
            AppIconTile(size: tile)
            StarhopWordmark(cap: cap)
                .padding(.top, 0.9 * cap - StarhopWordmark.overCap(cap))
                // Under the baseline it draws without taking room: the text's line below holds that.
                .padding(.bottom, -StarhopWordmark.underBaseline(cap))
        }
    }
}

/// What plan this is, under the version, 15pt `ink2` (docs/design/desk/2026-11-28-app-audit.md, G), read
/// from Starhop Pro's entitlement and the library's transitions:
/// - free: "Free plan, 12 of 20 transitions." then See Plans;
/// - Pro: "Starhop Pro, renews Dec 12" ("ends Dec 12" once renewal is off, "for life" on Lifetime), with
///   Manage Subscriptions in the rows below;
/// - lapsed: "Pro ended Nov 20. Everything you made stays." then See Plans.
///
/// See Plans is a `goldText` word after the words, on their line while it fits and under them when it doesn't
/// (accessibility sizes), each a 44pt target. Nothing is a capsule.
private struct AboutPlanLine: View {
    @Environment(ProStore.self) private var pro
    @Environment(LibraryModel.self) private var library
    @Environment(\.presentPlans) private var presentPlans

    var body: some View {
        let line = AboutPlan.line(pro: pro, transitions: library.transitions.count)
        Group {
            if line.seesPlans {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        words(line.words)
                            .fixedSize()
                        seePlans
                    }
                    VStack(spacing: 0) {
                        words(line.words)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 4)
                        seePlans
                    }
                }
            } else {
                words(line.words)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityIdentifier("about.plan")
    }

    private func words(_ words: String) -> some View {
        Text(verbatim: words)
            .font(.subheadline)
            .foregroundStyle(Color.ink2)
            .multilineTextAlignment(.center)
            .accessibilityIdentifier("about.plan.words")
    }

    private var seePlans: some View {
        Button {
            presentPlans(.upgrade)
        } label: {
            // Hugging its words across, 44pt tall for the finger.
            Text(.plansSee)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.goldText)
                .fixedSize()
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.vertical, -12)
        .accessibilityIdentifier("about.plan.seePlans")
    }
}

/// About's plan line in words, for `AboutPlanLine` and the Mac's About panel (`AboutPanel`).
@MainActor
enum AboutPlan {
    /// The words, and whether See Plans follows them (the free plan, and Pro that lapsed).
    static func line(pro: ProStore, transitions: Int) -> (words: String, seesPlans: Bool) {
        switch pro.status {
        case .free:
            // Over the limit (a lapsed subscriber, or a library brought in on Free), "53 of 20" reads oddly.
            if transitions > FreePlan.transitionLimit {
                return (String(localized: .aboutPlanFreeOver(transitions, FreePlan.transitionLimit)), true)
            }
            return (String(localized: .aboutPlanFree(transitions, FreePlan.transitionLimit)), true)
        case .pro(.lifetime):
            return (String(localized: .aboutPlanLifetime), false)
        case .pro:
            guard let renewal = pro.renewal else { return (String(localized: .aboutPlanPro), false) }
            let date = day(renewal.date)
            return (String(localized: renewal.willRenew ? .aboutPlanRenews(date) : .aboutPlanEnds(date)), false)
        case .lapsed:
            guard let ended = pro.endedAt else { return (String(localized: .aboutPlanLapsedUndated), true) }
            return (String(localized: .aboutPlanLapsed(day(ended))), true)
        }
    }

    /// "Dec 12", with the year when it isn't this one ("Nov 20, 2025"), held together with no-break spaces so
    /// a wrapping line never leaves "Nov" at the end of one line and "20." at the start of the next.
    private static func day(_ date: Date) -> String {
        let format = Calendar.current.isDate(date, equalTo: .now, toGranularity: .year)
            ? Date.FormatStyle.dateTime.month(.abbreviated).day()
            : Date.FormatStyle.dateTime.month(.abbreviated).day().year()
        return date.formatted(format).replacingOccurrences(of: " ", with: "\u{00A0}")
    }
}

/// A row that opens a page in the browser: the words, and the arrow that says it leaves the app.
private struct AboutLinkRow: View {
    let title: LocalizedStringResource
    let url: URL
    let identifier: String

    var body: some View {
        Link(destination: url) {
            AboutRowLabel(title: title, glyph: "arrow.up.right")
        }
        .foregroundStyle(.primary)
        .accessibilityIdentifier(identifier)
    }
}

/// Give a Friend Two Weeks of Pro (`GiftOffer`): in Support's type, with the gift as its glyph where Support has
/// its arrow, opening the system's share sheet with the offer's words and link. The Mac's rows are plain, as
/// the purchase rows are: a share link's own style there is a push button.
private struct AboutGiftRow: View {
    var body: some View {
        GiftShareLink {
            AboutRowLabel(title: .giftTitle, glyph: "gift")
        }
        .foregroundStyle(.primary)
        #if os(macOS)
        .buttonStyle(.plain)
        #endif
        .accessibilityIdentifier("about.gift")
    }
}

/// An About row's words, and the glyph at its end that says what a tap does, quiet in `ink3`.
private struct AboutRowLabel: View {
    let title: LocalizedStringResource
    let glyph: String

    var body: some View {
        HStack {
            Text(title)
            Spacer(minLength: 8)
            Image(systemName: glyph)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color.ink3)
                .accessibilityHidden(true)
        }
        .contentShape(Rectangle())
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
/// follows in type and colour. One modifier on the sidebar list is all `RegularRoot` carries. At accessibility
/// sizes it isn't pinned (`isPinned` false): `RegularRoot` puts `AboutSidebarButton` in the list's last rows,
/// with sync's status.
struct AboutSidebarFoot: ViewModifier {
    var isPinned = true

    func body(content: Content) -> some View {
        content
            // A bar, as the sync line above it is (RegularRoot): the sidebar's rows scroll under it behind the
            // scroll edge effect, not through its words.
            .safeAreaBar(edge: .bottom, spacing: 0) {
                if isPinned {
                    AboutSidebarButton()
                        .padding(.leading, 31)
                        .padding(.trailing, 20)
                }
            }
    }
}

/// "About Starhop" in the sidebar's quiet footnote type, opening About as a sheet.
struct AboutSidebarButton: View {
    @State private var showing = false

    var body: some View {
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
        .accessibilityIdentifier("sidebar.about")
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

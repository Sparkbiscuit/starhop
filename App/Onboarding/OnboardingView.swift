import StarhopCore
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// How onboarding was left from page 4 (docs/design/onboarding.md, How it ends).
enum OnboardingExit: Equatable, Sendable {
    /// Not Now, or Esc on the Mac's page 4: onto the empty map.
    case notNow
    /// One of Bring's ways in: it opens over the app once onboarding has gone.
    case bring(OnboardingWayIn)
}

/// Page 4's ways in, in the house order (Jot, Apple Music, Paste Notes, a file, djay), and last on page 4 and the
/// empty Star Map's welcome, the sample sky (docs/design/sample-sky.md, Where it's offered).
enum OnboardingWayIn: String, CaseIterable, Sendable {
    case jot
    case appleMusic
    case pasteNotes
    case screenshots
    case file
    case djay
    /// Explore a Sample Sky: not a way their songs come in, so never in Add Songs (`available`); onboarding's page 4
    /// and the empty Star Map's welcome add it last (`withSample`).
    case sample

    /// The ways their songs come in on this platform: djay is the Mac's.
    static var available: [OnboardingWayIn] {
        // Read Screenshots follows Paste Notes (docs/design/screenshot-import.md). It was dropped once when this
        // list stopped being allCases (the sample sky's merge); keep every way their songs come in here.
        #if os(macOS)
        [.jot, .appleMusic, .pasteNotes, .screenshots, .file, .djay]
        #else
        [.jot, .appleMusic, .pasteNotes, .screenshots, .file]
        #endif
    }

    /// The ways in, then Explore a Sample Sky last.
    static var withSample: [OnboardingWayIn] {
        available + [.sample]
    }

    var title: LocalizedStringResource {
        switch self {
        case .jot: .jotTitle
        case .appleMusic: .addFromAppleMusic
        case .pasteNotes: .addPasteNotes
        case .screenshots: .addReadScreenshots
        case .file: .addImportFile
        case .djay: .addFromDjay
        case .sample: .sampleExplore
        }
    }

    var subtitle: LocalizedStringResource {
        switch self {
        case .jot: .onboardingBringJot
        case .appleMusic: .onboardingBringAppleMusic
        case .pasteNotes: .onboardingBringPasteNotes
        case .screenshots: .onboardingBringScreenshots
        case .file: .onboardingBringFile
        case .djay: .onboardingBringDjay
        case .sample: .sampleExploreLine
        }
    }

    var glyph: String {
        switch self {
        case .jot: "square.and.pencil"
        case .appleMusic: "music.note.list"
        case .pasteNotes: "note.text"
        // Live Text's glyph: words read off a picture.
        case .screenshots: "text.viewfinder"
        case .file: "doc"
        case .djay: "dial.medium"
        // The Star Map's own tab glyph, the hop: it opens the map.
        case .sample: AppSection.map.systemImage
        }
    }
}

/// The first run (docs/design/onboarding.md): three pages over a real sample sky teach what Starhop is, and
/// the fourth asks for the DJ's own songs. The layout follows the window, never the device: Stacked under
/// 600pt wide, Side by side when wider than tall, Over and under when as tall as wide or taller; the Mac is a
/// sheet, 760 × 540, side by side.
struct OnboardingView: View {
    /// Page 4 lists Explore a Sample Sky last: only when the sample can come in (`SampleSky.canExplore`), so not
    /// when Show Welcome opens onboarding over a library with songs.
    let offersSample: Bool
    let onExit: (OnboardingExit) -> Void

    @State private var page: OnboardingPage
    @State private var sky: OnboardingSkyModel
    /// Which way the words slide: forward (from trailing) or back.
    @State private var forward = true
    /// The top of page 4's heading in `space`, once page 4 has been laid out: a stacked sky frames itself above it.
    @State private var bringTitleTop: CGFloat?

    /// The window's safe area, whose top is the status bar's foot: page 4's heading and its sky meet in it.
    nonisolated static let space = "onboarding"
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(startPage: OnboardingPage = .map, opensSettled: Bool = false, offersSample: Bool = true,
         onExit: @escaping (OnboardingExit) -> Void) {
        self.offersSample = offersSample
        self.onExit = onExit
        _page = State(initialValue: startPage)
        _sky = State(initialValue: OnboardingSkyModel(page: startPage, opensSettled: opensSettled))
    }

    var body: some View {
        content
            .background(Color.nightNavy)
            .environment(\.colorScheme, .dark)
            .preferredColorScheme(.dark)
            // The rating prompt never comes up over the first run (App/Model/ReviewPrompt.swift).
            .holdsReviewPrompt(.onboarding)
            .onChange(of: page) { _, new in sky.go(to: new) }
            // A swipe turns the page, on a touch Mac too.
            .simultaneousGesture(
                DragGesture(minimumDistance: 24).onEnded { value in
                    let dx = value.translation.width, dy = value.translation.height
                    guard abs(dx) > 50, abs(dx) > abs(dy) * 1.5 else { return }
                    if dx < 0 { advance() } else { goBack() }
                }
            )
            .accessibilityScrollAction { edge in
                switch edge {
                case .trailing: advance()
                case .leading: goBack()
                default: break
                }
            }
            // A container, so its pieces keep their own identifiers.
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("onboarding")
    }

    // MARK: - Moving

    private var turn: Animation { Motion.standard.animation(reduceMotion: reduceMotion) }

    private func advance() {
        guard let next = page.next else { return }
        forward = true
        withAnimation(turn) { page = next }
    }

    private func goBack() {
        guard let previous = page.previous else { return }
        forward = false
        withAnimation(turn) { page = previous }
    }

    /// Skip: straight to page 4, not out; the songs are what the DJ needs either way.
    private func skip() {
        forward = true
        withAnimation(turn) { page = .bring }
    }

    /// The words slide 24pt and crossfade; with Reduce Motion they only crossfade.
    private var wordsTransition: AnyTransition {
        guard !reduceMotion else { return .opacity }
        let shift: CGFloat = forward ? 24 : -24
        return .asymmetric(
            insertion: .offset(x: shift).combined(with: .opacity),
            removal: .offset(x: -shift).combined(with: .opacity)
        )
    }

    // MARK: - Layouts

    @ViewBuilder
    private var content: some View {
        #if os(macOS)
        macLayout
        #else
        GeometryReader { proxy in
            let safe = proxy.safeAreaInsets
            let window = CGSize(width: proxy.size.width + safe.leading + safe.trailing, height: proxy.size.height + safe.top + safe.bottom)
            // Tabletop: B. The iPhone Duo half open puts the sky on the upper screen and the words on the lower
            // one, split at the hinge's rect from track B's posture signal (branch duo-tabletop). Until that's on
            // main, a half-open Duo gets the layout its window's size calls for, Stacked when closed.
            //
            // At accessibility sizes every layout drops its sky and the words scroll in one column, at most 680pt
            // wide (`accessible`). Each layout does that itself rather than handing over to another view: pages 1 to
            // 3's words, Continue and Skip stay the same views at every size, so they follow the text all the way to
            // AX5. Swapped for other views at AX1, the ones the accessibility audit had found kept AX1's size, and
            // it failed them on Dynamic Type (OnboardingTests, 2026-12-02: page 1, and page 3 on iPad).
            Group {
                switch OnboardingLayout(window: window) {
                case .stacked: stacked(window: window, safe: safe)
                case .sideBySide: sideBySide(window: window, safe: safe, width: proxy.size.width)
                case .overAndUnder: overAndUnder(window: window, safe: safe, width: proxy.size.width)
                }
            }
            .coordinateSpace(.named(Self.space))
        }
        #endif
    }

    #if os(iOS)
    @Environment(\.dynamicTypeSize) private var typeSize

    /// Accessibility sizes: no sky (it only fought the words for room), each page's words in a scroll view
    /// above the dots, and Continue pinned under them; page 4's choices and Not Now scroll as one page.
    private var accessible: Bool { typeSize.isAccessibilitySize }

    /// The accessible column's widest.
    private static let accessibleWidth: CGFloat = 680

    /// Words scrolling up stop at the status bar's foot rather than running under its clock: clipped at
    /// accessibility sizes, and not at all otherwise (a rectangle far wider than the screen).
    private var accessibleClip: some InsettableShape {
        Rectangle().inset(by: accessible ? 0 : -10_000)
    }

    /// Page 4's band over a stacked sky (docs/design/onboarding.md, Page 4 with six ways in): its six ways in
    /// push the heading up into the sky, so the camera frames the sky between the status bar's foot and 16pt
    /// above the heading's cap top. Nil until page 4 has been laid out.
    private var stackedBand: OnboardingSkyBand? {
        bringTitleTop.map { OnboardingSkyBand(top: 0, bottom: $0 + titleCapInset - 16) }
    }

    /// How far under the top of its line the heading's capitals start: `.title`'s ascender less its cap height,
    /// at this text size.
    private var titleCapInset: CGFloat {
        let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(typeSize))
        let font = UIFont.preferredFont(forTextStyle: .title1, compatibleWith: traits)
        return font.ascender - font.capHeight
    }

    /// Under 600pt wide: the sky over the top 56%, the words under it in a 20pt column, the dots and Continue at
    /// the foot. At accessibility sizes, no sky, and the words scroll from 64pt down.
    private func stacked(window: CGSize, safe: EdgeInsets) -> some View {
        let skyHeight = window.height * 0.56
        return ZStack(alignment: .top) {
            if !accessible {
                OnboardingSky(sky: sky, insets: EdgeInsets(top: safe.top + 52, leading: 0, bottom: 0, trailing: 0), band: stackedBand)
                    .frame(height: skyHeight)
                    .frame(maxWidth: .infinity)
                    .ignoresSafeArea(edges: .top)
            }
            VStack(spacing: 0) {
                if page == .bring {
                    if accessible {
                        accessibleBring
                        dots
                    } else {
                        // Page 4's choices take the room the sky leaves; it stays behind them as texture.
                        Spacer(minLength: 0)
                        bring
                            .padding(.horizontal, 20)
                            .id(page)
                            .transition(wordsTransition)
                    }
                } else {
                    Color.clear.frame(height: accessible ? 0 : max(0, skyHeight - safe.top) + 24)
                    ScrollView {
                        words
                            .padding(.horizontal, 20)
                            .padding(.top, accessible ? 64 : 0)
                            .padding(.bottom, accessible ? 12 : 0)
                            .id(page)
                            .transition(wordsTransition)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .scrollDisabled(!accessible)
                    .clipShape(accessibleClip)
                    // The dots, then about 16pt, then Continue (the dots' own element is 44pt tall).
                    dots
                    controls
                        .padding(.horizontal, 20)
                }
                if page == .bring && !accessible {
                    dots
                        .padding(.bottom, -14)
                }
            }
            .padding(.bottom, 8)
            if page < .bring {
                skipButton
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.trailing, 16)
                    .padding(.top, 4)
            }
        }
    }

    /// Page 4 at accessibility sizes: the title, the ways in and Not Now scroll as one page.
    private var accessibleBring: some View {
        ScrollView {
            OnboardingBring(
                onPick: { onExit(.bring($0)) }, notNow: notNowButton, offersSample: offersSample, wholePage: true
            )
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .id(page)
                .transition(wordsTransition)
        }
        .scrollBounceBehavior(.basedOnSize)
        .clipped()
    }

    /// 600pt or wider and wider than tall: the sky leading 58%, the words in a column on night, centred. At
    /// accessibility sizes, no sky, and the column is centred in the window.
    private func sideBySide(window: CGSize, safe: EdgeInsets, width: CGFloat) -> some View {
        HStack(spacing: 0) {
            if !accessible {
                OnboardingSky(sky: sky, insets: EdgeInsets(top: safe.top, leading: safe.leading, bottom: safe.bottom, trailing: 0))
                    .frame(width: window.width * 0.58)
                    .ignoresSafeArea()
            }
            column(maxWidth: accessible ? Self.accessibleWidth : 420)
                .padding(.trailing, accessible ? 0 : 40)
                .padding(.leading, accessible ? 0 : 32)
                .frame(maxWidth: .infinity)
        }
        .overlay(alignment: .topTrailing) {
            skipOverColumn(width: width)
        }
    }

    /// 600pt or wider and at least as tall as wide: the sky over the top 55%, the column under it. At
    /// accessibility sizes, no sky.
    private func overAndUnder(window: CGSize, safe: EdgeInsets, width: CGFloat) -> some View {
        VStack(spacing: 0) {
            if !accessible {
                OnboardingSky(sky: sky, insets: EdgeInsets(top: safe.top + 52, leading: 0, bottom: 0, trailing: 0))
                    .frame(height: window.height * 0.55 - (page == .bring ? window.height * 0.2 : 0))
                    .frame(maxWidth: .infinity)
                    .ignoresSafeArea(edges: .top)
            }
            column(maxWidth: accessible ? Self.accessibleWidth : 520)
                .padding(.horizontal, accessible ? 0 : 40)
                .frame(maxWidth: .infinity)
        }
        .overlay(alignment: .topTrailing) {
            skipOverColumn(width: width)
        }
    }

    /// Skip on Side by side and Over and under: 20pt in from the window's top trailing corner, or at
    /// accessibility sizes 16pt in from the accessible column's, 4pt down.
    @ViewBuilder
    private func skipOverColumn(width: CGFloat) -> some View {
        if page < .bring {
            skipButton
                .padding(.trailing, accessible ? max(0, (width - Self.accessibleWidth) / 2) + 16 : 20)
                .padding(.top, accessible ? 4 : 8)
        }
    }

    /// Side by side's and Over and under's column: the words or Bring's choices, then the dots and Continue.
    /// The words sit in a scroll view at every size, hugging them and still until accessibility sizes, where
    /// it takes the column's height and scrolls.
    private func column(maxWidth: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer(minLength: accessible ? 0 : 24)
            if page == .bring {
                Group {
                    if accessible {
                        accessibleBring
                    } else {
                        bring
                            .id(page)
                            .transition(wordsTransition)
                    }
                }
                .layoutPriority(accessible ? 1 : 0)
            } else {
                ScrollView {
                    words
                        .padding(.horizontal, accessible ? 20 : 0)
                        .padding(.top, accessible ? 64 : 0)
                        .padding(.bottom, accessible ? 12 : 0)
                        .id(page)
                        .transition(wordsTransition)
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollDisabled(!accessible)
                .scrollClipDisabled(!accessible)
                .clipShape(accessibleClip)
                .fixedSize(horizontal: false, vertical: !accessible)
                .layoutPriority(accessible ? 1 : 0)
                // Page 3 to 4 and back: the words slide as they did on their own.
                .transition(wordsTransition)
            }
            Spacer(minLength: accessible ? 0 : 24)
            VStack(spacing: 0) {
                dots
                if page < .bring {
                    continueButton
                        .padding(.horizontal, accessible ? 20 : 0)
                }
            }
            // At accessibility sizes the words' scroll view takes the room first; Continue keeps its own height.
            .fixedSize(horizontal: false, vertical: accessible)
            .padding(.bottom, accessible ? 8 : (page < .bring ? 24 : 6))
        }
        .frame(maxWidth: maxWidth)
    }

    /// Four dots, 7pt, 9pt apart: the current one ink1, the others ink3. Not tappable. VoiceOver reads them as
    /// a paging view's "Page 2 of 4".
    private var dots: some View {
        HStack(spacing: 9) {
            ForEach(OnboardingPage.allCases, id: \.self) { each in
                Circle()
                    .fill(each == page ? Color.ink1 : Color.ink3)
                    .frame(width: 7, height: 7)
            }
        }
        .accessibilityHidden(true)
        // 18pt above and below make the element VoiceOver lands on 44pt tall; the layouts count them in.
        .padding(.vertical, 18)
        .frame(maxWidth: .infinity)
        .overlay {
            Color.clear
                .frame(width: 88)
                .contentShape(Rectangle())
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(.onboardingPage(page.rawValue, OnboardingPage.allCases.count)))
        }
    }

    /// Pages 1 to 3: Continue, full width.
    @ViewBuilder
    private var controls: some View {
        if page < .bring {
            continueButton
        }
    }

    /// A plain text button over the stars, on a glass capsule so it reads over them.
    private var skipButton: some View {
        Button(action: skip) {
            Text(.onboardingSkip)
                .font(.body.weight(.semibold))
                .foregroundStyle(Color.ink1)
                .padding(.horizontal, 16)
                .frame(minHeight: 44)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        // Interactive, so it answers a touch as the system's glass buttons do.
        .glassEffect(.regular.tint(Color.surface1.opacity(0.55)).interactive(), in: Capsule())
        .accessibilityIdentifier("onboarding.skip")
    }
    #endif

    #if os(macOS)
    /// The Mac: a sheet, 760 × 540, not resizable. The sky leading 440pt; the column trailing with Back and
    /// Continue at its foot (Return is Continue, ← is Back, Esc is Skip or Not Now). No dots and no close.
    private var macLayout: some View {
        HStack(spacing: 0) {
            OnboardingSky(sky: sky)
                .frame(width: 440)
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Spacer()
                    if page < .bring {
                        // The system's glass button (2026-11-29; a bare word until then): the native macOS 26
                        // control, not the filled pill art-bar.md 16 means.
                        Button(action: skip) {
                            Text(.onboardingSkip)
                                .foregroundStyle(Color.ink1)
                        }
                        .buttonStyle(.glass)
                        .keyboardShortcut(.cancelAction)
                        .accessibilityIdentifier("onboarding.skip")
                    }
                }
                .frame(height: 28)
                Spacer(minLength: 12)
                Group {
                    if page == .bring {
                        bring
                    } else {
                        words
                    }
                }
                .id(page)
                .transition(wordsTransition)
                Spacer(minLength: 12)
                // Back and Not Now are the system's glass buttons, like Skip: neither is the page's action
                // (Continue, or page 4's rows), so neither is gold. Glass buttons are the native macOS 26
                // control, not the filled pills art-bar.md 16 means (words on the night until 2026-11-29).
                HStack(spacing: 12) {
                    if page > .map {
                        macGlass(.onboardingBack, action: goBack)
                            .accessibilityIdentifier("onboarding.back")
                    }
                    Spacer()
                    if page < .bring {
                        continueButton
                            .frame(width: 160)
                    } else {
                        macGlass(.onboardingNotNow) { onExit(.notNow) }
                            .keyboardShortcut(.cancelAction)
                            .accessibilityIdentifier("onboarding.notNow")
                    }
                }
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 22)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: 760, height: 540)
        // ← is Back and → is Continue; the sheet holds the keyboard so the keys reach it.
        .focusable()
        .focusEffectDisabled()
        .focused($hasKeys)
        .onAppear { hasKeys = true }
        .onKeyPress(.leftArrow) {
            guard page > .map else { return .ignored }
            goBack()
            return .handled
        }
        .onKeyPress(.rightArrow) {
            guard page < .bring else { return .ignored }
            advance()
            return .handled
        }
    }

    @FocusState private var hasKeys: Bool

    /// Back or Not Now at the column's foot: the system's glass button, large, as Continue is beside it, with
    /// `ink1` words.
    private func macGlass(_ words: LocalizedStringResource, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(words)
                .foregroundStyle(Color.ink1)
        }
        .buttonStyle(.glass)
        .controlSize(.large)
    }
    #endif

    // MARK: - Pieces

    /// The page's title and the line under it, leading-aligned.
    private var words: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title(page))
                .font(.title.bold())
                .foregroundStyle(Color.ink1)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("onboarding.title")
            Text(message(page))
                .font(.body)
                .foregroundStyle(Color.ink2)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Page 4: the title and line, the ways in, then Not Now (iOS; the Mac's is at the column's foot).
    private var bring: some View {
        OnboardingBring(
            onPick: { onExit(.bring($0)) }, notNow: notNowButtonIfInline, offersSample: offersSample,
            onTitleTop: titleTopChanged
        )
    }

    /// Where page 4's heading sits, for a stacked sky to frame itself above (iOS; the Mac's sky is beside it).
    private var titleTopChanged: ((CGFloat) -> Void)? {
        #if os(iOS)
        return { bringTitleTop = $0 }
        #else
        return nil
        #endif
    }

    @ViewBuilder
    private var notNowButtonIfInline: some View {
        #if os(iOS)
        notNowButton
        #endif
    }

    private var notNowButton: some View {
        Button {
            onExit(.notNow)
        } label: {
            Text(.onboardingNotNow)
                .font(.body)
                .foregroundStyle(Color.ink2)
                .frame(minWidth: 88, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("onboarding.notNow")
    }

    /// The gold Continue: goldInk words on starGold, the page's one gold fill.
    private var continueButton: some View {
        Button(action: advance) {
            Text(.onboardingContinue)
                .font(.body.weight(.semibold))
                .foregroundStyle(Color.goldInk)
                .frame(maxWidth: .infinity, minHeight: platformButtonHeight)
        }
        .buttonStyle(.glassProminent)
        .tint(.starGold)
        #if os(macOS)
        // A capsule, large, as on iPhone, not the Mac's default rounded rectangle.
        .buttonBorderShape(.capsule)
        .controlSize(.large)
        #endif
        .keyboardShortcut(.defaultAction)
        .accessibilityIdentifier("onboarding.continue")
    }

    /// The Mac's is the large control's own height, as Back's beside it is (a minimum of 28 made Continue
    /// taller than Back once both were large glass, 2026-11-29).
    private var platformButtonHeight: CGFloat? {
        #if os(macOS)
        nil
        #else
        50
        #endif
    }

    private func title(_ page: OnboardingPage) -> LocalizedStringResource {
        switch page {
        case .map: .onboardingMapTitle
        case .path: .onboardingPathTitle
        case .keys: .onboardingKeysTitle
        case .bring: .onboardingBringTitle
        }
    }

    private func message(_ page: OnboardingPage) -> LocalizedStringResource {
        switch page {
        case .map: .onboardingMapMessage
        case .path: .onboardingPathMessage
        case .keys: .onboardingKeysMessage
        case .bring: .onboardingBringMessage
        }
    }
}

/// Which arrangement a window gets (docs/design/onboarding.md, Layout). By the window's size alone.
enum OnboardingLayout: Equatable {
    case stacked
    case sideBySide
    case overAndUnder

    init(window: CGSize) {
        if window.width < 600 {
            self = .stacked
        } else if window.height < window.width {
            self = .sideBySide
        } else {
            self = .overAndUnder
        }
    }
}

/// Page 4, Bring your songs: the title and line, then the ways in as rows of type on the night (rows.md 6:
/// `WayInRow`, the same rows as Add Songs, grouped by space, with no card), then Not Now. In a short window
/// the rows scroll and the title stays.
struct OnboardingBring<NotNow: View>: View {
    let onPick: (OnboardingWayIn) -> Void
    let notNow: NotNow
    /// Explore a Sample Sky, last: only when the sample can come in (`OnboardingView.offersSample`).
    var offersSample = true
    /// Accessibility sizes: the page scrolls as a whole in its parent's scroll view, so the rows don't scroll
    /// inside it.
    var wholePage = false
    /// The heading's top in `OnboardingView.space`, as it moves.
    var onTitleTop: ((CGFloat) -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 10) {
                Text(.onboardingBringTitle)
                    .font(.title.bold())
                    .foregroundStyle(Color.ink1)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("onboarding.title")
                    .onGeometryChange(for: CGFloat.self) { proxy in
                        proxy.frame(in: .named(OnboardingView.space)).minY
                    } action: { top in
                        onTitleTop?(top)
                    }
                Text(.onboardingBringMessage)
                    .font(.body)
                    .foregroundStyle(Color.ink2)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.bottom, 20)
            if wholePage {
                choices
            } else {
            // One scroll view, as tall as the rows or the room, whichever is less: it scrolls only when they
            // don't fit. (A ViewThatFits swapped in a second copy of the rows at larger text, and the audit
            // read them as not growing with the text size.) It reaches the rows' highlight bleed past the
            // column on each side, so a pressed row's highlight isn't cut at the column's edge.
            ScrollView {
                choices
                    .padding(.horizontal, WayInRow.bleed)
                    .onGeometryChange(for: CGFloat.self) { proxy in
                        proxy.size.height
                    } action: { height in
                        choicesHeight = height
                    }
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(maxHeight: choicesHeight)
            .padding(.horizontal, -WayInRow.bleed)
            }
        }
    }

    @State private var choicesHeight: CGFloat?

    private var choices: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(offersSample ? OnboardingWayIn.withSample : OnboardingWayIn.available, id: \.self) { way in
                WayInRow(way: way, identifier: "onboarding.row.\(way.rawValue)", footnote: way == .djay ? .importHomeDjayNotAffiliated : nil) {
                    onPick(way)
                }
            }
            notNow
                .frame(maxWidth: .infinity)
                .padding(.top, 8)
        }
    }
}

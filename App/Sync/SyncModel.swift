import CloudKit
import Foundation
import GRDB
import Observation
import StarhopStore
#if os(macOS)
import Security
#endif

/// iCloud sync for the whole app (docs/plans/sync.md): one `CloudSyncEngine` over the library's database,
/// for every window, started once the library opens, unless the launch says not to (`SyncLaunch`: a
/// Release build before `SyncLaunch.isOnInRelease` flips, a Debug build on the real library rather than a
/// `-StarhopSyncOff` kill switch, a simulator, a build signed without iCloud, or no Starhop Pro).
/// When it doesn't start, nothing here touches CloudKit. Everything else is the engine's: local edits are
/// marked by the database's triggers and go up on their own.
///
/// Sync is Pro (docs/spec/monetization.md). The decision is asked again whenever Pro changes
/// (`proChanged(_:)`): buying or restoring Pro starts the engine, and Pro lapsing stops it, with this
/// device's changes waiting in its pending table until Pro is back. The status row says which.
///
/// This model only wires it to the app: pushes go to the engine, the app coming to the front retries
/// (`SyncCoordinator.retry()`, so a full iCloud tries again once there's room), and the status row, the two
/// questions and the debug row read it. The status is read again whenever the engine's bookkeeping tables
/// change (`SyncStore.statusTables`), when the app comes to the front, and after an answer.
@Observable @MainActor
final class SyncModel {
    /// The app's one model: the app delegates hand it pushes, and every window and the Mac's Settings read it.
    static let shared = SyncModel()

    /// Whether sync runs: made at startup from the Pro the last launch knew, and again when Pro changes.
    private(set) var decision: SyncLaunch.Decision
    /// Whether this launch would sync on Pro. The app delegates register for pushes on it, so a purchase
    /// later in the launch hears the other device at once; with no engine, a push goes unanswered.
    let syncsOnPro: Bool
    private(set) var display: SyncDisplay
    /// The question on screen, if any. A pause asks once per launch on its own; Not Now leaves sync paused,
    /// and the status row's Resume Sync… asks again.
    var asking: SyncQuestion?
    /// An answer is being carried out (the engine starting again).
    private(set) var isAnswering = false
    #if DEBUG
    /// For the debug row (the soak): changes iCloud hasn't taken, the last error, and the raw status.
    private(set) var pendingCount: Int?
    private(set) var lastError: String?
    private(set) var rawStatus = "not started"
    #endif

    @ObservationIgnored private var engine: CloudSyncEngine?
    @ObservationIgnored private var isStarting = false
    @ObservationIgnored private var startFailed = false
    @ObservationIgnored private var status: SyncStatus?
    /// The question this launch already asked on its own, so a refresh doesn't ask it again.
    @ObservationIgnored private var asked: SyncQuestion?
    @ObservationIgnored private var observation: AnyDatabaseCancellable?
    @ObservationIgnored private var pendingRefresh: Task<Void, Never>?
    @ObservationIgnored private var plan: SyncLaunch.Plan

    #if DEBUG
    /// The running engine, for the two-device soak's driver (App/Debug/SoakDriver.swift).
    var debugEngine: CloudSyncEngine? { engine }
    /// `CloudSyncEngine.start()` threw, for the soak's driver.
    var debugStartFailed: Bool { startFailed }
    #endif

    init(plan: SyncLaunch.Plan = SyncModel.plan(ProStore.rememberedStatus())) {
        self.plan = plan
        let decision = Self.launchDecision(plan: plan)
        self.decision = decision
        self.syncsOnPro = plan == .pro ? decision == .start : Self.launchDecision(plan: .pro) == .start
        self.display = SyncDisplay(decision: decision, status: nil)
        #if DEBUG
        if case let .off(reason) = decision { rawStatus = "off: \(reason.why)" }
        #endif
    }

    /// Whether sync runs now.
    var isEnabled: Bool {
        decision == .start
    }

    /// Starhop Pro changed (StoreKit's first answer at launch, a purchase, a restore, a lapse): decides again.
    /// Pro lapsing stops the engine; `start(library:)` starts it again once Pro is back.
    func proChanged(_ status: ProStore.Status) async {
        let plan = Self.plan(status)
        guard plan != self.plan else { return }
        self.plan = plan
        decision = Self.launchDecision(plan: plan)
        #if DEBUG
        if case let .off(reason) = decision { rawStatus = "off: \(reason.why)" }
        #endif
        if !isEnabled, let engine {
            self.engine = nil
            observation = nil
            pendingRefresh?.cancel()
            pendingRefresh = nil
            await engine.stop()
            self.status = nil
        }
        update()
    }

    /// Starhop Pro as sync sees it.
    static func plan(_ status: ProStore.Status) -> SyncLaunch.Plan {
        switch status {
        case .pro: .pro
        case .free: .free
        case .lapsed: .lapsed
        }
    }

    // MARK: - Starting

    /// Starts the engine once the library is open. Every window's first appearance calls it; only the first
    /// call does anything. A library that didn't open is tried again when the app next comes to the front.
    func start(library: LibraryModel) async {
        // Never the sample sky's library (App/Sample/SampleSky.swift); its database refuses sync besides.
        guard isEnabled, engine == nil, !isStarting, !startFailed, !library.isSample else { return }
        isStarting = true
        defer { isStarting = false }
        await library.open()
        guard let database = library.database else { return }
        let context = SyncMergeContext(conflictCopyName: { name in String(localized: .syncConflictCopyName(name)) })
        let engine = CloudSyncEngine(database: database, context: context)
        do {
            try await engine.start()
        } catch {
            await engine.stop()
            startFailed = true
            #if DEBUG
            lastError = String(describing: error)
            #endif
            update()
            return
        }
        self.engine = engine
        watch(database)
        await refresh()
    }

    /// The app came to the front: a full iCloud tries again, anything the engine dropped is handed over
    /// again, the other device's changes are fetched, and the status is read afresh.
    func appBecameActive(library: LibraryModel) {
        guard isEnabled else { return }
        guard let engine else {
            Task { await start(library: library) }
            return
        }
        Task {
            try? await engine.coordinator.retry()
            // What the other device changed while this app was in the background: a push may not have
            // woken it (SyncScheduler).
            await engine.syncNow()
            await refresh()
        }
    }

    /// A remote notification. CKSyncEngine listens for CloudKit's pushes itself; this fetches as well when
    /// one is for Starhop's container, so a push that woke the app in the background is answered before the
    /// system suspends it again. Returns whether the push was Starhop's.
    func handleRemoteNotification(containerIdentifier: String?) async -> Bool {
        guard let engine, containerIdentifier == CloudSyncEngine.defaultContainerIdentifier else { return false }
        try? await engine.fetchChanges()
        return true
    }

    /// Registering for pushes failed (no network, or a build without the push entitlement). Sync still
    /// works; it hears the other device's changes when it next fetches (at launch and when the app comes
    /// to the front).
    func remoteNotificationRegistrationFailed(_ error: any Error) {
        #if DEBUG
        lastError = "push registration: \(error.localizedDescription)"
        #endif
    }

    // MARK: - The status

    /// Reads the coordinator's status (and, in Debug builds, the debug row's numbers) and asks a pause's
    /// question the first time it's seen this launch.
    func refresh() async {
        if let engine {
            let coordinator = engine.coordinator
            status = try? await coordinator.status
            #if DEBUG
            pendingCount = try? await coordinator.pendingCount()
            if let error = await coordinator.lastError { lastError = error }
            rawStatus = status.map { String(describing: $0) } ?? "unreadable"
            #endif
        }
        update()
    }

    private func update() {
        display = SyncDisplay(decision: decision, status: status, startFailed: startFailed)
        if let question = display.question {
            if asked != question {
                asked = question
                asking = question
            }
        } else {
            asked = nil
            asking = nil
        }
    }

    /// The engine's bookkeeping changed (a pause, the account, an event's saved state, a pending change):
    /// read the status again, at most twice a second.
    private func watch(_ database: StarhopDatabase) {
        let tables: [any DatabaseRegionConvertible] = SyncStore.statusTables.map { Table($0) }
        let observation = DatabaseRegionObservation(tracking: tables)
        self.observation = observation.start(in: database.writer, onError: { _ in }, onChange: { [weak self] _ in
            Task { @MainActor in self?.scheduleRefresh() }
        })
    }

    private func scheduleRefresh() {
        guard pendingRefresh == nil else { return }
        pendingRefresh = Task {
            try? await Task.sleep(for: .milliseconds(500))
            pendingRefresh = nil
            await refresh()
        }
    }

    // MARK: - The two questions

    /// The status row's Resume Sync…: asks the pause's question again.
    func ask() {
        asking = display.question
    }

    /// Not Now: sync stays paused; the status row says so and can ask again.
    func notNow() {
        asking = nil
    }

    /// A different iCloud account: keep this device's library and add it to the new account.
    func keepLibrary() async {
        await answer { try await $0.keepLocalLibrary() }
    }

    /// A different iCloud account: remove this device's library and take the new account's. The old
    /// account's iCloud copy isn't touched.
    func removeLibrary() async {
        await answer { try await $0.removeLocalLibrary() }
    }

    /// Starhop's iCloud data was deleted: upload this device's library again.
    func uploadAgain() async {
        await answer { try await $0.uploadLibraryAgain() }
    }

    private func answer(_ choice: (SyncCoordinator) async throws -> Void) async {
        guard let engine, !isAnswering else { return }
        asking = nil
        isAnswering = true
        defer { isAnswering = false }
        do {
            try await choice(engine.coordinator)
        } catch {
            #if DEBUG
            lastError = String(describing: error)
            #endif
        }
        await refresh()
    }

    // MARK: - The launch's decision

    nonisolated static func launchDecision(plan: SyncLaunch.Plan) -> SyncLaunch.Decision {
        #if targetEnvironment(simulator)
        let isSimulator = true
        #else
        let isSimulator = false
        #endif
        #if DEBUG
        let isDebugBuild = true
        // Debug builds sync only a scratch library: a launch with no arguments (a silent push waking the app
        // in the background) opens the real one, and must not sync it (SyncLaunch.OffReason.realLibraryInDebug).
        // The demo store's library (`-StarhopDemoStore`, the store screenshots) never syncs: it reads as not
        // scratch here, so the decision is off whatever the signing.
        let isScratchLibrary = LibraryModel.opensScratchLibrary && !DebugFlags.isDemoStore
        #else
        // Release: only when SyncLaunch.isOnInRelease is on (it is since the schema went to CloudKit's
        // Production environment, 2026-11-29). Off, the entitlement isn't even read.
        let isDebugBuild = false
        let isScratchLibrary = false
        guard SyncLaunch.isOnInRelease else { return .off(.notYetInRelease) }
        #endif
        return SyncLaunch.decide(
            arguments: ProcessInfo.processInfo.arguments, defaults: UserDefaults.standard,
            isSimulator: isSimulator, isEntitled: hasICloudEntitlement(), isDebugBuild: isDebugBuild,
            isScratchLibrary: isScratchLibrary, plan: plan
        )
    }

    /// Whether this build was signed with Starhop's iCloud entitlement. On the Mac an ad hoc build
    /// (`CODE_SIGN_IDENTITY=-`, project.yml) leaves it out, and CloudKit would stop the app at the first
    /// touch of the container. An iOS device build always carries it; the simulator stays off by default
    /// (`SyncLaunch.simulatorFlag`).
    private nonisolated static func hasICloudEntitlement() -> Bool {
        #if os(macOS)
        guard let task = SecTaskCreateFromSelf(nil) else { return false }
        let services = SecTaskCopyValueForEntitlement(task, "com.apple.developer.icloud-services" as CFString, nil)
        return (services as? [String])?.contains("CloudKit") == true
        #else
        return true
        #endif
    }
}

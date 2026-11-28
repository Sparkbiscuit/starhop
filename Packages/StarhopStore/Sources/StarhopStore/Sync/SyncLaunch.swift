import Foundation

/// Whether the app starts iCloud sync at launch, and what its quiet status row says (docs/plans/sync.md,
/// What's wired). Plain values, so the app's wiring is tested here with the engine.
public enum SyncLaunch {
    /// **The one switch for Release builds** (TestFlight and the App Store). False until the CloudKit
    /// schema is deployed to Production, after the two-device soak (docs/plans/sync.md, steps 6 and 7):
    /// TestFlight builds only ever talk to Production, where the record types don't exist yet. While it's
    /// false a Release build never makes a `CloudSyncEngine`, never touches CloudKit (so no account
    /// check), never registers for pushes, and the status line says sync is coming soon. Debug builds
    /// sync either way, for the soak, but only a scratch library (`OffReason.realLibraryInDebug`). To ship
    /// sync: set it to true, and change the pin in SyncLaunchTests ("Release builds keep sync off") in the
    /// same commit.
    public static let isOnInRelease = false

    /// `-StarhopSyncOff YES`, or the same key in UserDefaults (`defaults write com.christoforakis.starhop
    /// StarhopSyncOff -bool YES`): the engine never starts on this launch, in any build. The UI tests pass
    /// it, and so does any run that mustn't reach iCloud.
    public static let offFlag = "StarhopSyncOff"
    /// `-StarhopSyncOn YES`: start sync on a simulator, which otherwise never does. The shots and the UI
    /// tests run there, on builds made without signing, and none of them should talk to iCloud.
    public static let simulatorFlag = "StarhopSyncOn"

    public enum Decision: Sendable, Hashable {
        case start
        case off(OffReason)
    }

    /// Starhop Pro, as sync sees it: sync is Pro (docs/spec/monetization.md), so it starts only on Pro, and
    /// stops when Pro lapses, with changes waiting on the device until Pro is back.
    public enum Plan: Sendable, Hashable {
        case pro
        /// Never had Pro on this Apple Account.
        case free
        /// Had Pro, and doesn't now.
        case lapsed
    }

    /// Why sync didn't start. The status row says "off" for each but the first and the last; the debug row
    /// says which.
    public enum OffReason: Sendable, Hashable {
        /// A Release build while `isOnInRelease` is false: the status line says "coming soon".
        case notYetInRelease
        /// `-StarhopSyncOff`.
        case turnedOff
        /// A simulator, without `-StarhopSyncOn`.
        case simulator
        /// Signed without the iCloud entitlement (an ad hoc Mac build): CloudKit would stop the app.
        case notEntitled
        /// A Debug build on the real library (`Library.sqlite`, not a `-StarhopScratch` one), whatever the
        /// flags say. The system launches the app with no arguments (a CloudKit silent push wakes it in the
        /// background), and on a device that also holds Nick's library that opened his real library with
        /// sync on: the soak's scratch data merged into it (docs/plans/sync.md, 2026-11-18). Debug builds
        /// sync only a scratch library, so a launch without arguments fails closed.
        case realLibraryInDebug
        /// Everything else says go, but this isn't Starhop Pro (`Plan`): the status row offers the plans, and
        /// says sync is paused when Pro `lapsed`. Asked last, so it only ever stands between Pro and syncing.
        case notPro(lapsed: Bool)

        /// Why, for the debug row and the soak's log (never translated).
        public var why: String {
            switch self {
            case .notYetInRelease: "a Release build, before sync ships (SyncLaunch.isOnInRelease)"
            case .turnedOff: "-StarhopSyncOff"
            case .simulator: "a simulator (-StarhopSyncOn YES turns it on)"
            case .notEntitled: "signed without the iCloud entitlement"
            case .realLibraryInDebug: "a Debug build on the real library; Debug builds sync only -StarhopScratch YES"
            case .notPro(lapsed: false): "not Starhop Pro (-StarhopPro pro in a Debug build)"
            case .notPro(lapsed: true): "Starhop Pro lapsed; sync waits for it (-StarhopPro pro in a Debug build)"
            }
        }
    }

    /// The build first: the Release switch (no flag turns a Release build on), and a Debug build's library
    /// (no flag lets a Debug build sync the real one). Then the kill switch, the simulator and the
    /// entitlement, and last Starhop Pro. The app asks again whenever Pro changes.
    /// - Parameters:
    ///   - isDebugBuild: the app's `DEBUG` condition.
    ///   - isScratchLibrary: the library this launch opens is a scratch one (`-StarhopScratch YES`), not
    ///     `Library.sqlite`. Read only for a Debug build: a Release build has no scratch library.
    ///   - plan: Starhop Pro now.
    ///   - isOnInRelease: the Release switch, `SyncLaunch.isOnInRelease` unless a test says otherwise.
    public static func decide(
        arguments: [String], defaults: UserDefaults, isSimulator: Bool, isEntitled: Bool,
        isDebugBuild: Bool, isScratchLibrary: Bool, plan: Plan, isOnInRelease: Bool = SyncLaunch.isOnInRelease
    ) -> Decision {
        if !isDebugBuild, !isOnInRelease { return .off(.notYetInRelease) }
        if isDebugBuild, !isScratchLibrary { return .off(.realLibraryInDebug) }
        if isOn(offFlag, arguments: arguments, defaults: defaults) { return .off(.turnedOff) }
        if isSimulator, !isOn(simulatorFlag, arguments: arguments, defaults: defaults) { return .off(.simulator) }
        if !isEntitled { return .off(.notEntitled) }
        switch plan {
        case .pro: return .start
        case .free: return .off(.notPro(lapsed: false))
        case .lapsed: return .off(.notPro(lapsed: true))
        }
    }

    /// `-<key> value` from the arguments first, then UserDefaults (a launch argument doesn't always reach
    /// UserDefaults on newer simulators, as DebugFlags notes). YES, 1 or true, in any case, is on.
    static func isOn(_ key: String, arguments: [String], defaults: UserDefaults) -> Bool {
        let value: String?
        if let index = arguments.firstIndex(of: "-" + key), index + 1 < arguments.count {
            value = arguments[index + 1]
        } else {
            value = defaults.string(forKey: key)
        }
        guard let value = value?.lowercased() else { return false }
        return value == "yes" || value == "1" || value == "true"
    }
}

/// What the status row shows: "iCloud sync is on", off (no iCloud account, or not started), "iCloud is
/// full", paused with one of the two questions, or waiting on Starhop Pro. Quiet: nothing here interrupts
/// except a pause, which asks (docs/spec/data-model.md).
public enum SyncDisplay: Sendable, Hashable {
    /// Started, with no word from the engine yet.
    case checking
    case on
    /// Not started on this launch (`SyncLaunch.OffReason`), or the engine failed to start.
    case off
    /// A Release build before sync ships (`SyncLaunch.isOnInRelease`).
    case comingSoon
    /// No iCloud account on this device: everything works locally.
    case noAccount
    /// iCloud storage is full; changes wait on this device until there's room.
    case iCloudFull
    /// Waiting on the person's answer to a question.
    case paused(SyncQuestion)
    /// Off because sync is Pro and this isn't (`OffReason.notPro`): the row offers the plans.
    case needsPro
    /// Paused because Starhop Pro lapsed: changes wait on this device until it's back.
    case proEnded

    /// - Parameters:
    ///   - decision: the launch's decision.
    ///   - status: the coordinator's status, nil until it's been read.
    ///   - startFailed: `CloudSyncEngine.start()` threw.
    public init(decision: SyncLaunch.Decision, status: SyncStatus?, startFailed: Bool = false) {
        if decision == .off(.notYetInRelease) {
            self = .comingSoon
            return
        }
        if case let .off(.notPro(lapsed)) = decision {
            self = lapsed ? .proEnded : .needsPro
            return
        }
        guard decision == .start, !startFailed else {
            self = .off
            return
        }
        switch status {
        case nil: self = .checking
        case .on: self = .on
        case .signedOut: self = .noAccount
        case .iCloudFull: self = .iCloudFull
        case .paused(.accountChanged): self = .paused(.accountChanged)
        case .paused(.iCloudDataDeleted): self = .paused(.iCloudDataDeleted)
        }
    }

    /// The question a pause asks, if this is one.
    public var question: SyncQuestion? {
        if case let .paused(question) = self { question } else { nil }
    }
}

extension SyncStore {
    /// The tables whose changes can change the status row or the debug row: the state (a pause, the
    /// account, the engine's state after each event) and the pending changes. The app watches them.
    public static let statusTables = [SyncTables.state, SyncTables.pending]
}

/// The two questions sync asks (docs/plans/sync.md, What's left to wire, 4).
public enum SyncQuestion: Sendable, Hashable {
    /// A different iCloud account than the library last synced with: keep this device's library and merge
    /// it into the new account (`SyncCoordinator.keepLocalLibrary()`), or remove it from this device and
    /// take the new account's (`removeLocalLibrary()`).
    case accountChanged
    /// Starhop's data was deleted from iCloud: upload this device's library again
    /// (`uploadLibraryAgain()`), or leave sync paused.
    case iCloudDataDeleted
}

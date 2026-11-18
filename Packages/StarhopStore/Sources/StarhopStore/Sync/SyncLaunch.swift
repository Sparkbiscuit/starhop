import Foundation

/// Whether the app starts iCloud sync at launch, and what its quiet status row says (docs/plans/sync.md,
/// What's wired). Plain values, so the app's wiring is tested here with the engine.
public enum SyncLaunch {
    /// **The one switch for Release builds** (TestFlight and the App Store). False until the CloudKit
    /// schema is deployed to Production, after the two-device soak (docs/plans/sync.md, steps 6 and 7):
    /// TestFlight builds only ever talk to Production, where the record types don't exist yet. While it's
    /// false a Release build never makes a `CloudSyncEngine`, never touches CloudKit (so no account
    /// check), never registers for pushes, and the status line says sync is coming soon. Debug builds
    /// sync either way, for the soak. To ship sync: set it to true, and change the pin in
    /// SyncLaunchTests ("Release builds keep sync off") in the same commit.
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

    /// Why sync didn't start. The status row says "off" for each but the first; the debug row says which.
    public enum OffReason: Sendable, Hashable {
        /// A Release build while `isOnInRelease` is false: the status line says "coming soon".
        case notYetInRelease
        /// `-StarhopSyncOff`.
        case turnedOff
        /// A simulator, without `-StarhopSyncOn`.
        case simulator
        /// Signed without the iCloud entitlement (an ad hoc Mac build): CloudKit would stop the app.
        case notEntitled
    }

    /// The Release switch first (no flag turns a Release build on), then the kill switch, the simulator
    /// and the entitlement.
    /// - Parameters:
    ///   - isDebugBuild: the app's `DEBUG` condition.
    ///   - isOnInRelease: the Release switch, `SyncLaunch.isOnInRelease` unless a test says otherwise.
    public static func decide(
        arguments: [String], defaults: UserDefaults, isSimulator: Bool, isEntitled: Bool,
        isDebugBuild: Bool, isOnInRelease: Bool = SyncLaunch.isOnInRelease
    ) -> Decision {
        if !isDebugBuild, !isOnInRelease { return .off(.notYetInRelease) }
        if isOn(offFlag, arguments: arguments, defaults: defaults) { return .off(.turnedOff) }
        if isSimulator, !isOn(simulatorFlag, arguments: arguments, defaults: defaults) { return .off(.simulator) }
        if !isEntitled { return .off(.notEntitled) }
        return .start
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
/// full", or paused with one of the two questions. Quiet: nothing here interrupts except a pause, which
/// asks (docs/spec/data-model.md).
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

    /// - Parameters:
    ///   - decision: the launch's decision.
    ///   - status: the coordinator's status, nil until it's been read.
    ///   - startFailed: `CloudSyncEngine.start()` threw.
    public init(decision: SyncLaunch.Decision, status: SyncStatus?, startFailed: Bool = false) {
        if decision == .off(.notYetInRelease) {
            self = .comingSoon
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

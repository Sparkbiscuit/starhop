import Foundation
import Testing
@testable import StarhopStore

/// A UserDefaults of its own for each test, emptied after.
private func withDefaults(_ body: (UserDefaults) throws -> Void) rethrows {
    let name = "SyncLaunchTests." + UUID().uuidString
    let defaults = UserDefaults(suiteName: name)!
    defer { defaults.removePersistentDomain(forName: name) }
    try body(defaults)
}

@Suite("Sync: the app's launch switch and status row")
struct SyncLaunchTests {
    @Test("Release builds keep sync off: the one switch is off until the schema is in Production (pinned)")
    func releaseDefault() {
        // Pinned on purpose. Flipping it ships sync in TestFlight, which talks only to CloudKit's Production
        // environment: deploy the schema there first (docs/plans/sync.md, step 7), then change both lines.
        #expect(SyncLaunch.isOnInRelease == false)
        withDefaults { defaults in
            let release = SyncLaunch.decide(arguments: [], defaults: defaults, isSimulator: false, isEntitled: true, isDebugBuild: false, isScratchLibrary: false)
            #expect(release == .off(.notYetInRelease))
            #expect(SyncDisplay(decision: release, status: nil) == .comingSoon)
            // No flag turns a Release build on.
            let asked = SyncLaunch.decide(
                arguments: ["-StarhopSyncOn", "YES", "-StarhopSyncOff", "NO"], defaults: defaults,
                isSimulator: true, isEntitled: true, isDebugBuild: false, isScratchLibrary: false
            )
            #expect(asked == .off(.notYetInRelease))
            // A Debug build of the same device syncs a scratch library, for the soak.
            #expect(SyncLaunch.decide(arguments: [], defaults: defaults, isSimulator: false, isEntitled: true, isDebugBuild: true, isScratchLibrary: true) == .start)
        }
    }

    @Test("Once the switch flips, a Release build syncs as a Debug build does, kill switch and all")
    func releaseOnceFlipped() {
        withDefaults { defaults in
            #expect(
                SyncLaunch.decide(arguments: [], defaults: defaults, isSimulator: false, isEntitled: true, isDebugBuild: false, isScratchLibrary: false, isOnInRelease: true)
                    == .start
            )
            #expect(
                SyncLaunch.decide(
                    arguments: ["-StarhopSyncOff", "YES"], defaults: defaults, isSimulator: false, isEntitled: true,
                    isDebugBuild: false, isScratchLibrary: false, isOnInRelease: true
                ) == .off(.turnedOff)
            )
        }
    }

    @Test("A signed device build with no flag starts sync")
    func startsByDefault() {
        withDefaults { defaults in
            #expect(SyncLaunch.decide(arguments: ["Starhop"], defaults: defaults, isSimulator: false, isEntitled: true, isDebugBuild: true, isScratchLibrary: true) == .start)
        }
    }

    @Test("-StarhopSyncOff YES keeps sync off, in any spelling of yes, and before every other flag")
    func killSwitchArgument() {
        withDefaults { defaults in
            for value in ["YES", "yes", "1", "true", "TRUE"] {
                let decision = SyncLaunch.decide(
                    arguments: ["Starhop", "-StarhopSyncOff", value], defaults: defaults, isSimulator: false, isEntitled: true,
                    isDebugBuild: true, isScratchLibrary: true
                )
                #expect(decision == .off(.turnedOff), "\(value)")
            }
            // On a simulator with -StarhopSyncOn too, the kill switch still wins.
            let both = SyncLaunch.decide(
                arguments: ["-StarhopSyncOn", "YES", "-StarhopSyncOff", "YES"], defaults: defaults, isSimulator: true, isEntitled: true,
                isDebugBuild: true, isScratchLibrary: true
            )
            #expect(both == .off(.turnedOff))
        }
    }

    @Test("-StarhopSyncOff NO, or a flag with no value, doesn't turn sync off")
    func killSwitchOtherValues() {
        withDefaults { defaults in
            for arguments in [["-StarhopSyncOff", "NO"], ["-StarhopSyncOff", "0"], ["-StarhopSyncOff"]] {
                let decision = SyncLaunch.decide(arguments: arguments, defaults: defaults, isSimulator: false, isEntitled: true, isDebugBuild: true, isScratchLibrary: true)
                #expect(decision == .start, "\(arguments)")
            }
        }
    }

    @Test("The hidden UserDefaults key turns sync off as the argument does")
    func killSwitchDefaults() {
        withDefaults { defaults in
            defaults.set(true, forKey: SyncLaunch.offFlag)
            #expect(SyncLaunch.decide(arguments: [], defaults: defaults, isSimulator: false, isEntitled: true, isDebugBuild: true, isScratchLibrary: true) == .off(.turnedOff))
            // The argument is read first: -StarhopSyncOff NO overrides the stored key for one launch.
            #expect(SyncLaunch.decide(arguments: ["-StarhopSyncOff", "NO"], defaults: defaults, isSimulator: false, isEntitled: true, isDebugBuild: true, isScratchLibrary: true) == .start)
        }
    }

    @Test("A simulator stays off unless -StarhopSyncOn YES, so the shots and UI tests never reach iCloud")
    func simulator() {
        withDefaults { defaults in
            #expect(SyncLaunch.decide(arguments: [], defaults: defaults, isSimulator: true, isEntitled: true, isDebugBuild: true, isScratchLibrary: true) == .off(.simulator))
            #expect(SyncLaunch.decide(arguments: ["-StarhopSyncOn", "YES"], defaults: defaults, isSimulator: true, isEntitled: true, isDebugBuild: true, isScratchLibrary: true) == .start)
            // -StarhopSyncOn means nothing on a device: it's already on there.
            #expect(SyncLaunch.decide(arguments: ["-StarhopSyncOn", "NO"], defaults: defaults, isSimulator: false, isEntitled: true, isDebugBuild: true, isScratchLibrary: true) == .start)
        }
    }

    @Test("A build signed without iCloud (an ad hoc Mac build) never starts sync")
    func notEntitled() {
        withDefaults { defaults in
            #expect(SyncLaunch.decide(arguments: [], defaults: defaults, isSimulator: false, isEntitled: false, isDebugBuild: true, isScratchLibrary: true) == .off(.notEntitled))
            #expect(
                SyncLaunch.decide(arguments: ["-StarhopSyncOn", "YES"], defaults: defaults, isSimulator: true, isEntitled: false, isDebugBuild: true, isScratchLibrary: true)
                    == .off(.notEntitled)
            )
        }
    }

    @Test("A Debug build never syncs the real library, whatever the flags say (pinned)")
    func debugRealLibrary() {
        // Pinned on purpose (docs/lessons.md, 2026-11-18): a CloudKit silent push launches the app with no
        // arguments, so a Debug build installed over TestFlight opened Nick's real library with sync on and
        // the soak's scratch data merged into it. Debug builds sync only a -StarhopScratch library.
        withDefaults { defaults in
            let flags: [[String]] = [
                [], ["Starhop"], ["-StarhopSyncOn", "YES"], ["-StarhopSyncOff", "NO"],
                ["-StarhopSyncOn", "YES", "-StarhopSyncOff", "NO"],
            ]
            for arguments in flags {
                for isSimulator in [false, true] {
                    let decision = SyncLaunch.decide(
                        arguments: arguments, defaults: defaults, isSimulator: isSimulator, isEntitled: true,
                        isDebugBuild: true, isScratchLibrary: false
                    )
                    #expect(decision == .off(.realLibraryInDebug), "\(arguments) simulator=\(isSimulator)")
                }
            }
            // Nor the stored key: a defaults write can't turn it on either.
            defaults.set(false, forKey: SyncLaunch.offFlag)
            defaults.set(true, forKey: SyncLaunch.simulatorFlag)
            #expect(
                SyncLaunch.decide(arguments: [], defaults: defaults, isSimulator: false, isEntitled: true, isDebugBuild: true, isScratchLibrary: false)
                    == .off(.realLibraryInDebug)
            )
            // The same launch on a scratch library syncs, for the soak.
            #expect(
                SyncLaunch.decide(arguments: [], defaults: defaults, isSimulator: false, isEntitled: true, isDebugBuild: true, isScratchLibrary: true)
                    == .start
            )
            // The rule is the Debug build's: once the Release switch flips, Release syncs its one library.
            #expect(
                SyncLaunch.decide(
                    arguments: [], defaults: defaults, isSimulator: false, isEntitled: true, isDebugBuild: false,
                    isScratchLibrary: false, isOnInRelease: true
                ) == .start
            )
            // Until then a Release build still says "coming soon", not this.
            #expect(
                SyncLaunch.decide(arguments: [], defaults: defaults, isSimulator: false, isEntitled: true, isDebugBuild: false, isScratchLibrary: false)
                    == .off(.notYetInRelease)
            )
        }
    }

    @Test("The debug row says why sync is off, in words the soak can act on")
    func offReasonWords() {
        #expect(SyncLaunch.OffReason.realLibraryInDebug.why.contains("-StarhopScratch YES"))
        #expect(SyncLaunch.OffReason.turnedOff.why.contains("-StarhopSyncOff"))
        #expect(SyncLaunch.OffReason.simulator.why.contains("-StarhopSyncOn YES"))
        let reasons: [SyncLaunch.OffReason] = [.notYetInRelease, .turnedOff, .simulator, .notEntitled, .realLibraryInDebug]
        #expect(Set(reasons.map(\.why)).count == reasons.count)
    }

    @Test("The status row: each coordinator status, before it's read, and off")
    func display() {
        #expect(SyncDisplay(decision: .start, status: nil) == .checking)
        #expect(SyncDisplay(decision: .start, status: .on) == .on)
        #expect(SyncDisplay(decision: .start, status: .signedOut) == .noAccount)
        #expect(SyncDisplay(decision: .start, status: .iCloudFull) == .iCloudFull)
        #expect(SyncDisplay(decision: .start, status: .paused(.accountChanged(newAccountID: "_b"))) == .paused(.accountChanged))
        #expect(SyncDisplay(decision: .start, status: .paused(.iCloudDataDeleted)) == .paused(.iCloudDataDeleted))
        for reason in [SyncLaunch.OffReason.turnedOff, .simulator, .notEntitled, .realLibraryInDebug] {
            #expect(SyncDisplay(decision: .off(reason), status: nil) == .off)
            #expect(SyncDisplay(decision: .off(reason), status: .on) == .off, "a status can't turn a switched-off launch on")
        }
        #expect(SyncDisplay(decision: .start, status: .on, startFailed: true) == .off)
    }

    @Test("Only a pause asks a question")
    func questions() {
        #expect(SyncDisplay.paused(.accountChanged).question == .accountChanged)
        #expect(SyncDisplay.paused(.iCloudDataDeleted).question == .iCloudDataDeleted)
        for display in [SyncDisplay.checking, .on, .off, .comingSoon, .noAccount, .iCloudFull] {
            #expect(display.question == nil)
        }
    }
}

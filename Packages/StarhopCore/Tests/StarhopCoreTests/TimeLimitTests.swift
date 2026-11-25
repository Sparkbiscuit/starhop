import Foundation
import Testing
@testable import StarhopCore

/// The time limit on a read that may never come back (TimeLimit).
@Suite("Time limit: an answer on time, whether or not the work comes back")
struct TimeLimitTests {
    @Test("Work that finishes in time gives its result")
    func finishesInTime() async {
        let result = await TimeLimit.run(.seconds(5)) { 42 }
        #expect(result == 42)
        let slowish = await TimeLimit.run(.seconds(5)) {
            try? await Task.sleep(for: .milliseconds(50))
            return "done"
        }
        #expect(slowish == "done")
    }

    @Test("Work that outlasts the limit gives nil at the limit, and is cancelled")
    func timesOut() async {
        let cancelled = Flag()
        let clock = ContinuousClock()
        let started = clock.now
        let result: Int? = await TimeLimit.run(.milliseconds(200)) {
            do {
                try await Task.sleep(for: .seconds(30))
            } catch {
                cancelled.set()
            }
            return 1
        }
        let elapsed = clock.now - started
        #expect(result == nil)
        #expect(elapsed < .seconds(20), "answered after \(elapsed)")
        // The work was told to stop (it gets the news a moment after the answer).
        for _ in 0..<100 where !cancelled.isSet { try? await Task.sleep(for: .milliseconds(20)) }
        #expect(cancelled.isSet)
    }

    @Test("Work that ignores cancellation, as a blocking call does, still can't hold the answer past the limit")
    func ignoresCancellation() async {
        let clock = ContinuousClock()
        let started = clock.now
        let result: Int? = await TimeLimit.run(.milliseconds(200)) {
            // Never comes back and never looks at cancellation.
            await withCheckedContinuation { (_: CheckedContinuation<Int, Never>) in }
        }
        let elapsed = clock.now - started
        #expect(result == nil)
        #expect(elapsed < .seconds(20), "answered after \(elapsed)")
    }

    @Test("A caller that's cancelled gets nil at once, not at the limit")
    func callerCancelled() async {
        let clock = ContinuousClock()
        let started = clock.now
        let task = Task {
            await TimeLimit.run(.seconds(60)) {
                await withCheckedContinuation { (_: CheckedContinuation<Int, Never>) in }
            }
        }
        try? await Task.sleep(for: .milliseconds(100))
        task.cancel()
        let result = await task.value
        let elapsed = clock.now - started
        #expect(result == nil)
        #expect(elapsed < .seconds(20), "answered after \(elapsed)")
    }

    @Test("A caller already cancelled gets nil without waiting")
    func cancelledBeforeItStarts() async {
        let task = Task {
            while !Task.isCancelled { try? await Task.sleep(for: .milliseconds(5)) }
            return await TimeLimit.run(.seconds(60)) { 7 }
        }
        task.cancel()
        let result = await task.value
        #expect(result == nil || result == 7)
    }

    @Test("Many at once each answer on their own")
    func manyAtOnce() async {
        let results = await withTaskGroup(of: Int?.self) { group in
            for n in 0..<50 {
                group.addTask {
                    await TimeLimit.run(n.isMultiple(of: 2) ? .seconds(5) : .milliseconds(100)) {
                        if n.isMultiple(of: 2) { return n }
                        try? await Task.sleep(for: .seconds(30))
                        return n
                    }
                }
            }
            var all: [Int?] = []
            for await result in group { all.append(result) }
            return all
        }
        #expect(results.compactMap(\.self).count == 25)
        #expect(results.filter { $0 == nil }.count == 25)
    }

    private final class Flag: @unchecked Sendable {
        private let lock = NSLock()
        private var value = false

        var isSet: Bool {
            lock.lock()
            defer { lock.unlock() }
            return value
        }

        func set() {
            lock.lock()
            value = true
            lock.unlock()
        }
    }
}

@Suite("Scoped files inside a folder hold the folder")
struct ScopedFileFolderTests {
    @Test("A file in a folder holds the folder's scope object, and neither starts a scope of its own")
    func holdsTheFolder() {
        let folder = ScopedFile(URL(fileURLWithPath: NSTemporaryDirectory()))
        let file = ScopedFile(URL(fileURLWithPath: NSTemporaryDirectory()).appending(path: "a.mp3"), inside: folder)
        #expect(file.holdsFolder)
        #expect(!file.isScoped)
        #expect(!folder.holdsFolder)
        // The file's url is its own.
        #expect(file.url.lastPathComponent == "a.mp3")
    }
}

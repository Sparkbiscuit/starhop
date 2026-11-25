import Foundation
import Testing
@testable import StarhopCore

@Suite("Analyzer estimates and the source ladder")
struct AnalyzerEstimatesTests {
    let then = Date(timeIntervalSince1970: 1_794_000_000)
    let now = Date(timeIntervalSince1970: 1_795_000_000)
    let aMinor = MusicalKey(tonic: 9, mode: .minor)
    let cMajor = MusicalKey(tonic: 0, mode: .major)
    /// Version 2 changed only energy, as the real one did.
    let versions = AnalyzerVersions(current: 2, bpm: 1, key: 1, energy: 2)

    func estimate<V>(_ value: V, version: Int? = 2, confidence: Double = 0.6) -> ResolvedValue<V> {
        ResolvedValue(value: value, source: .previewEstimate, confidence: confidence, date: now, analyzerVersion: version)
    }

    /// An estimate from the web's analyzer, which recorded no version.
    func webEstimate<V>(_ value: V) -> ResolvedValue<V> {
        ResolvedValue(value: value, source: .previewEstimate, confidence: 0.5, date: then)
    }

    func song(previewURL: String? = "https://example.com/p.m4a") -> Song {
        Song(id: "am:1", title: "Spring", artist: "Mr. Polska", previewURL: previewURL, addedAt: then)
    }

    @Test("An estimate fills a gap")
    func fillsGaps() {
        let applied = song().applyingEstimates(AnalyzerEstimates(bpm: estimate(155.0), key: estimate(aMinor), energy: estimate(10)), versions: versions)
        #expect(applied.bpm?.value == 155)
        #expect(applied.key?.value == aMinor)
        #expect(applied.energy?.value == 10)
        #expect(applied.energy?.analyzerVersion == 2)
    }

    @Test("Never replaces a better source, and never touches an override")
    func keepsBetterSources() {
        var s = song()
        s.bpm = ResolvedValue(value: 154.9, source: .djay, confidence: 0.95, date: then)
        s.key = ResolvedValue(value: cMajor, source: .fileTags, confidence: 0.5, date: then)
        s.energy = ResolvedValue(value: 7, source: .web, confidence: 0, date: then)
        s.bpmOverride = 77.5
        s.energyOverride = 9
        let applied = s.applyingEstimates(AnalyzerEstimates(bpm: estimate(155.0), key: estimate(aMinor), energy: estimate(10)), versions: versions, refresh: true)
        #expect(applied == s)
        #expect(applied.effectiveBPM == 77.5)
        #expect(applied.effectiveEnergy == 9)
    }

    @Test("A version bump replaces only the measure it changed")
    func versionBump() {
        var seeded = song()
        seeded.bpm = webEstimate(160.0)
        seeded.key = webEstimate(aMinor)
        seeded.energy = webEstimate(8)
        let applied = seeded.applyingEstimates(AnalyzerEstimates(bpm: estimate(80.0), key: estimate(cMajor), energy: estimate(10)), versions: versions)
        #expect(applied.bpm == seeded.bpm, "the same tempo code, read off another decoder, isn't news")
        #expect(applied.key == seeded.key)
        #expect(applied.energy?.value == 10)
        #expect(applied.energy?.analyzerVersion == 2)
    }

    @Test("An older analyzer never replaces a newer one's estimate")
    func noDowngrade() {
        let v3 = estimate(6, version: 3)
        #expect(ResolvedValue.keeping(v3, orEstimate: estimate(5), oldestCurrent: 2, refresh: true) == v3)
    }

    @Test("A current estimate stays; the debug refresh swaps in a different reading, and never the same one")
    func refresh() {
        let stored = ResolvedValue(value: 128.0, source: .previewEstimate, confidence: 0.7, date: then, analyzerVersion: 2)
        let different = ResolvedValue(value: 127.0, source: .previewEstimate, confidence: 0.7, date: now, analyzerVersion: 2)
        let same = ResolvedValue(value: 128.0, source: .previewEstimate, confidence: 0.7, date: now, analyzerVersion: 2)
        #expect(ResolvedValue.keeping(stored, orEstimate: different, oldestCurrent: 2) == stored)
        #expect(ResolvedValue.keeping(stored, orEstimate: different, oldestCurrent: 2, refresh: true) == different)
        #expect(ResolvedValue.keeping(stored, orEstimate: same, oldestCurrent: 2, refresh: true) == stored)
    }

    @Test("Another weak source of the same tier stays; a full-track analysis beats a preview")
    func sameTier() {
        let getSongBPM = ResolvedValue(value: 126.0, source: .getSongBPM, confidence: 0.5, date: then)
        #expect(ResolvedValue.keeping(getSongBPM, orEstimate: estimate(128.0), oldestCurrent: 1, refresh: true) == getSongBPM)
        let fullTrack = ResolvedValue(value: 128.0, source: .fullTrackAnalysis, confidence: 0.8, date: now, analyzerVersion: 2)
        #expect(ResolvedValue.keeping(estimate(127.0), orEstimate: fullTrack, oldestCurrent: 1) == fullTrack)
        #expect(ResolvedValue.keeping(fullTrack, orEstimate: estimate(127.0), oldestCurrent: 1, refresh: true) == fullTrack)
    }

    @Test("Wants analysis for a gap or a stale estimate, with a preview and no override")
    func wants() {
        #expect(song().wantsPreviewAnalysis(versions))
        #expect(!song(previewURL: nil).wantsPreviewAnalysis(versions))
        #expect(!song(previewURL: "").wantsPreviewAnalysis(versions))

        var seeded = song()
        seeded.bpm = webEstimate(160.0)
        seeded.key = webEstimate(aMinor)
        seeded.energy = webEstimate(8)
        #expect(seeded.wantsPreviewAnalysis(versions), "the web's energy is stale")
        seeded.energyOverride = 5
        #expect(!seeded.wantsPreviewAnalysis(versions), "but Nick set his own")

        var done = song()
        done.bpm = estimate(155.0)
        done.key = estimate(aMinor)
        done.energy = estimate(10)
        #expect(!done.wantsPreviewAnalysis(versions))
        #expect(done.wantsPreviewAnalysis(AnalyzerVersions(current: 3, bpm: 1, key: 3, energy: 2)))

        var djay = song()
        djay.bpm = ResolvedValue(value: 155, source: .djay, confidence: 0.95, date: then)
        djay.key = ResolvedValue(value: aMinor, source: .djay, confidence: 0.95, date: then)
        #expect(djay.wantsPreviewAnalysis(versions), "djay gives no energy")
        djay.energy = ResolvedValue(value: 7, source: .web, confidence: 0, date: then)
        #expect(!djay.wantsPreviewAnalysis(versions))

        var deleted = song()
        deleted.deletedAt = now
        #expect(!deleted.wantsPreviewAnalysis(versions))
    }

    @Test("A whole-file reading never counts as a stale preview estimate, whatever the preview floors say")
    func wantsSkipsWholeFiles() {
        func whole<V>(_ value: V, version: Int = 3) -> ResolvedValue<V> {
            ResolvedValue(value: value, source: .fullTrackAnalysis, confidence: 0.8, date: now, analyzerVersion: version)
        }
        // Preview floors far past the whole-file reading's version: before the fix all three looked stale, and
        // the preview queue fetched this song's preview on every launch, only for the ladder to refuse it.
        let raised = AnalyzerVersions(current: 9, bpm: 9, key: 9, energy: 9)
        var read = song()
        read.bpm = whole(124.0)
        read.key = whole(aMinor)
        read.energy = whole(7)
        #expect(!read.wantsPreviewAnalysis(versions))
        #expect(!read.wantsPreviewAnalysis(raised))

        // An old whole-file reading isn't the preview's to redo either.
        var old = song()
        old.bpm = whole(124.0, version: 1)
        old.key = whole(aMinor, version: 1)
        old.energy = whole(7, version: 1)
        #expect(!old.wantsPreviewAnalysis(raised))

        // A gap the whole file left (no tempo found) is still the preview's to fill.
        var noTempo = read
        noTempo.bpm = nil
        #expect(noTempo.wantsPreviewAnalysis(versions))

        // A preview estimate beside whole-file values goes stale as before.
        var mixed = read
        mixed.energy = estimate(6)
        #expect(!mixed.wantsPreviewAnalysis(versions), "the estimate is current")
        #expect(mixed.wantsPreviewAnalysis(raised), "the estimate is stale; the whole-file values aren't")

        // Tier 2 or better on all three measures, an override counting: nothing to add.
        var settled = song()
        settled.bpm = ResolvedValue(value: 124.0, source: .djay, confidence: 0.95, date: then)
        settled.key = whole(aMinor)
        settled.energyOverride = 6
        #expect(!settled.wantsPreviewAnalysis(raised))
        settled.energyOverride = nil
        settled.energy = estimate(6)
        #expect(settled.wantsPreviewAnalysis(raised), "a stale estimate with no override over it")

        // A bare tag (tier 3) isn't the analyzer's, so it never goes stale: only gaps count.
        var tagged = song()
        tagged.bpm = ResolvedValue(value: 124.0, source: .fileTags, confidence: 0.5, date: then)
        tagged.key = whole(aMinor)
        tagged.energy = whole(7)
        #expect(!tagged.wantsPreviewAnalysis(raised))
    }

    @Test("A file is read again only where a raised floor meets a measure the reading could replace")
    func wantsWholeFileReading() {
        func whole<V>(_ value: V, version: Int = 3) -> ResolvedValue<V> {
            ResolvedValue(value: value, source: .fullTrackAnalysis, confidence: 0.8, date: now, analyzerVersion: version)
        }
        let files = AnalyzerVersions(current: 3, bpm: 3, key: 3, energy: 3)
        let keyRaised = AnalyzerVersions(current: 4, bpm: 3, key: 4, energy: 3)
        var read = song()
        read.bpm = whole(124.0)
        read.key = whole(aMinor)
        read.energy = whole(7)

        // Never tried: anything missing or weaker goes, whatever the floors.
        #expect(song().wantsWholeFileReading(triedVersion: nil, versions: files))
        #expect(read.wantsWholeFileReading(triedVersion: nil, versions: keyRaised), "the key is from before its floor")
        #expect(!read.wantsWholeFileReading(triedVersion: nil, versions: files), "every value is current")
        // Tried at this version: once per version, whatever the song lacks.
        #expect(!song().wantsWholeFileReading(triedVersion: 3, versions: files))
        // The key floor rose past the try: only the key counts.
        #expect(read.wantsWholeFileReading(triedVersion: 3, versions: keyRaised))
        #expect(!read.wantsWholeFileReading(triedVersion: 4, versions: keyRaised), "tried at 4 already")

        // A newer reading synced from another device's copy: nothing to add.
        var synced = read
        synced.key = whole(aMinor, version: 4)
        #expect(!synced.wantsWholeFileReading(triedVersion: 3, versions: keyRaised))

        // An override, the user's DJ software or the community's value on the raised measure: left alone,
        // even with the other measures missing (their floors didn't move, so their reading wouldn't).
        var overridden = song()
        overridden.keyOverride = cMajor
        #expect(!overridden.wantsWholeFileReading(triedVersion: 3, versions: keyRaised))
        var djay = song()
        djay.key = ResolvedValue(value: cMajor, source: .djay, confidence: 0.95, date: then)
        #expect(!djay.wantsWholeFileReading(triedVersion: 3, versions: keyRaised))
        var community = song()
        community.key = ResolvedValue(value: cMajor, source: .community, confidence: 0.7, date: then)
        #expect(!community.wantsWholeFileReading(triedVersion: 3, versions: keyRaised))
        #expect(djay.wantsWholeFileReading(triedVersion: nil, versions: keyRaised), "never tried: the BPM gap counts")

        // Tags, a web backup's value and a preview estimate on the raised measure: all replaceable.
        for source in [ValueSource.fileTags, .web, .previewEstimate] {
            var weaker = read
            weaker.key = ResolvedValue(value: cMajor, source: source, confidence: 0.5, date: then, analyzerVersion: source == .previewEstimate ? 3 : nil)
            #expect(weaker.wantsWholeFileReading(triedVersion: 3, versions: keyRaised), "\(source)")
        }
        // A missing key under a raised floor: no tempo or key found before, worth another try.
        var noKey = read
        noKey.key = nil
        #expect(noKey.wantsWholeFileReading(triedVersion: 3, versions: keyRaised))

        var deleted = song()
        deleted.deletedAt = now
        #expect(!deleted.wantsWholeFileReading(triedVersion: nil, versions: files))
    }

    /// Version 4 stores no preview tempo when the beat is weak, and raised only the preview BPM floor.
    let v4 = AnalyzerVersions(current: 4, bpm: 4, key: 1, energy: 2)

    /// A version 4 preview reading that heard no tempo worth keeping.
    var noTempoReading: AnalyzerEstimates {
        AnalyzerEstimates(key: estimate(aMinor, version: 4), energy: estimate(8, version: 4), noTempo: .previewEstimate)
    }

    @Test("A preview that heard no tempo takes away the older preview's wrong one, and isn't fetched again for it")
    func noTempoClearsAnOldPreviewTempo() {
        var seeded = song()
        seeded.bpm = estimate(176.0, version: 3)
        seeded.key = estimate(aMinor, version: 3)
        seeded.energy = estimate(8, version: 3)
        #expect(seeded.wantsPreviewAnalysis(v4), "the BPM floor rose")
        let applied = seeded.applyingEstimates(noTempoReading, versions: v4)
        #expect(applied.bpm == nil)
        #expect(applied.key?.value == aMinor)
        #expect(applied.key?.analyzerVersion == 4, "the key carries the reading's version")
        #expect(applied.energy?.analyzerVersion == 4)
        #expect(!applied.wantsPreviewAnalysis(v4), "the BPM was looked for at this floor")
        // Until the BPM floor rises again.
        #expect(applied.wantsPreviewAnalysis(AnalyzerVersions(current: 5, bpm: 5, key: 1, energy: 2)))
        // A key floor rising alone re-reads the key, not because of the missing tempo.
        #expect(applied.wantsPreviewAnalysis(AnalyzerVersions(current: 5, bpm: 4, key: 5, energy: 2)))
        #expect(!applied.wantsPreviewAnalysis(AnalyzerVersions(current: 5, bpm: 4, key: 1, energy: 2)))
        // A song never read fills its key and energy and doesn't come back for the BPM either.
        let fresh = song().applyingEstimates(noTempoReading, versions: v4)
        #expect(fresh.bpm == nil && fresh.key != nil && fresh.energy != nil)
        #expect(!fresh.wantsPreviewAnalysis(v4))
    }

    @Test("A preview that heard no tempo never takes a tempo from another source, a newer analyzer or the user")
    func noTempoKeepsOtherTempos() {
        var djay = song()
        djay.bpm = ResolvedValue(value: 128, source: .djay, confidence: 0.95, date: then)
        djay.key = estimate(aMinor, version: 3)
        let fromDJ = djay.applyingEstimates(noTempoReading, versions: v4)
        #expect(fromDJ.bpm == djay.bpm)

        var file = song()
        file.bpm = ResolvedValue(value: 128, source: .fullTrackAnalysis, confidence: 0.8, date: then, analyzerVersion: 3)
        #expect(file.applyingEstimates(noTempoReading, versions: v4).bpm == file.bpm)

        var newer = song()
        newer.bpm = estimate(128.0, version: 5)
        #expect(newer.applyingEstimates(noTempoReading, versions: v4).bpm == newer.bpm, "another device's newer build read it")

        var current = song()
        current.bpm = estimate(128.0, version: 4)
        #expect(current.applyingEstimates(noTempoReading, versions: v4).bpm == current.bpm, "the same version's reading isn't news")
        #expect(current.applyingEstimates(noTempoReading, versions: v4, refresh: true).bpm == nil, "unless the debug re-read asks")

        var overridden = song()
        overridden.bpm = estimate(176.0, version: 3)
        overridden.bpmOverride = 128
        let kept = overridden.applyingEstimates(noTempoReading, versions: v4)
        #expect(kept.effectiveBPM == 128)
        #expect(!kept.wantsPreviewAnalysis(v4))

        // A reading with a tempo never counts as having heard none, whatever it says.
        var both = noTempoReading
        both.bpm = estimate(126.0, version: 4)
        var stale = song()
        stale.bpm = estimate(176.0, version: 3)
        #expect(stale.applyingEstimates(both, versions: v4).bpm?.value == 126)
    }

    @Test("A missing tempo with only an older preview reading, or none from a preview, is still wanted")
    func missingTempoStillWanted() {
        var old = song()
        old.key = estimate(aMinor, version: 3)
        old.energy = estimate(8, version: 3)
        #expect(old.wantsPreviewAnalysis(v4))
        var djayKey = song()
        djayKey.key = ResolvedValue(value: aMinor, source: .djay, confidence: 0.9, date: then)
        djayKey.energy = ResolvedValue(value: 7, source: .djay, confidence: 0.9, date: then)
        #expect(djayKey.wantsPreviewAnalysis(v4), "no preview reading says the tempo was looked for")
    }

    @Test("The analyzer version round-trips, and a value without one encodes as before")
    func coding() throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        encoder.dateEncodingStrategy = .millisecondsSince1970
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .millisecondsSince1970
        let value = estimate(10, version: 2)
        let decoded = try decoder.decode(ResolvedValue<Int>.self, from: encoder.encode(value))
        #expect(decoded == value)
        let plain = ResolvedValue(value: 7, source: .djay, confidence: 0.9, date: then)
        let text = String(decoding: try encoder.encode(plain), as: UTF8.self)
        #expect(!text.contains("analyzerVersion"))
        #expect(try decoder.decode(ResolvedValue<Int>.self, from: Data(text.utf8)) == plain)
    }
}

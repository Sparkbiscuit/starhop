You are implementing one DEBUG-only feature in Starhop, a SwiftUI app for iOS, iPadOS and macOS 26+, built with XcodeGen. You're in a git worktree on branch `take-director`, cut from `release-1.0.1`, which already has the new rating star and Booth v3.1. The lead reviews your diff and commits it, so **don't commit**.

# The task: the take director

The App Store preview videos are recordings of the app cut on the music's beat. A UI test's taps jitter by 100 ms or more, so instead the app performs each take itself: a DEBUG-only director runs a scripted list of real state changes on a beat clock.

**The spec is `docs/marketing/store/video.md`, section "The take director (new, DEBUG only)", and the table of takes after it.** Read all of `video.md` for context, then build exactly that section:
- `-StarhopTake <name>`, `-StarhopTakeBPM <bpm>` and `-StarhopTakeLead <seconds>`;
- the white sync flash two beats before beat 0;
- each script as `beat: action`, where actions call **the same model methods the UI calls**: choose a song, fire Mixed In, light a route, switch views, and the rest the table needs;
- `-StarhopRouteHopSeconds <s>` (new);
- `-StarhopBoothUpNext <title>`, which extends the existing flag: it takes a song title as well as `YES`, `proven` and `predicted` today;
- every take in the table, by its name, on the devices it lists.

Find the existing debug flags in `App/Debug/` (`DebugLaunch.swift`, `DebugFlags`) and Booth's own (`App/Features/Booth/BoothDebugLaunch.swift`), and follow their pattern. Booth's Mixed In is now a crossfader with an accessibility action named "Mixed In". The director fires Mixed In through the same model call that action makes, and animates the cap the way a real completion does.

## Rules

- **Everything is inside `#if DEBUG`.** Nothing changes in a Release build, and no user-facing strings are added. The flash and any overlay are DEBUG-only.
- **Timing:** schedule from one monotonic clock (`ContinuousClock` or `CACurrentMediaTime`) anchored at the first frame. Don't chain sleeps that drift. Each action fires within one frame of its beat.
- **Takes run with the demo library** (`-StarhopDemoStore YES`), which is scratch, and the Mac also takes `-StarhopScratch YES`. Note both in the doc comment at the top of the director.
- **Tests:** unit-test the beat clock and the script parser (beat to time, lead, BPM) where the app's or the packages' tests can reach them.
- **Match the surrounding code's style:** doc comments in plain prose saying what and why, pointing at video.md.
- **After adding Swift files, run `xcodegen generate`.**
- **Never launch the app or boot simulators;** the art director runs the takes. Don't touch `~/.appstoreconnect`, `~/.anthropic` or any `.p8` file.
- **`Tools/verify.sh` can't run in your sandbox,** so don't try it. Type-check against the iOS and macOS SDKs, run any package tests you add with the module caches pointed inside the worktree (`CLANG_MODULE_CACHE_PATH=$PWD/build/cache/clang`), and the lead runs verify.

## Your final message

1. Files changed and added, one line each.
2. Each take's name and the launch line to run it, copied from the spec's table or corrected if the spec's flags didn't fit.
3. What you checked, and what only a recorded run can confirm.
4. Anything in the spec you couldn't build or weren't sure of.

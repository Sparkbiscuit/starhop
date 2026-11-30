#if DEBUG && os(macOS)
import AppKit

/// Debug builds on the Mac only, from Lagoon Air's WindowSnapshot: launched with `-StarhopSnapshot
/// <file.png>`, the app draws its own window into that file after `-StarhopSnapshotDelay` seconds (3 by
/// default) and quits. Capturing another app's window needs Screen Recording permission; drawing our own
/// doesn't. The app is sandboxed, so the path must be inside its container (Tools/shots/shoot.sh moves the
/// file out). `-StarhopWindowSize 1280x800` sets the window's content size first. A sheet is its own
/// window on the Mac, so it's drawn over its parent where it sits.
enum WindowSnapshot {
    @MainActor
    static func scheduleIfRequested() {
        // The About panel keeps its own size: the main window's would stretch it.
        if let size = DebugFlags.size("StarhopWindowSize"), !DebugLaunch.opensAboutPanel {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                guard let window = mainWindow else { return }
                window.setContentSize(size)
                window.center()
            }
        }
        // `-StarhopWindowFill <seconds>`: that long after launch, the window grows to fill the screen, as
        // Window > Fill does, so a shot can catch a layout that doesn't follow a live resize (the Star Map
        // stopping short of a filled window, 2026-11-29).
        if let after = DebugFlags.double("StarhopWindowFill") {
            DispatchQueue.main.asyncAfter(deadline: .now() + after) {
                guard let window = mainWindow, let screen = window.screen ?? NSScreen.main else { return }
                window.setFrame(screen.visibleFrame, display: true, animate: true)
            }
        }
        // A window that fills the screen is shot 2 seconds after it does, whatever the delay says.
        let delay = max(DebugFlags.double("StarhopSnapshotDelay") ?? 3, (DebugFlags.double("StarhopWindowFill") ?? -2) + 2)
        // `-StarhopSnapshotWindowID <path>`: after the delay, write the window's number there, so the shoot script can
        // take that one window with `screencapture -l` (the window server draws it, Liquid Glass included, even
        // with other windows over it). The app quits by itself after 30 seconds.
        if let idPath = DebugFlags.string("StarhopSnapshotWindowID") {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                guard let window = mainWindow else { exit(1) }
                window.orderFrontRegardless()
                try? Data(String(window.windowNumber).utf8).write(to: URL(fileURLWithPath: idPath), options: .atomic)
                DispatchQueue.main.asyncAfter(deadline: .now() + 30) { exit(0) }
            }
            return
        }
        if let rectPath = DebugFlags.string("StarhopSnapshotRectFile") {
            scheduleRect(at: rectPath, delay: delay)
            return
        }
        guard let path = DebugFlags.string("StarhopSnapshot") else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            guard let window = mainWindow, let png = render(window) else {
                FileHandle.standardError.write(Data("StarhopSnapshot: no window to draw\n".utf8))
                exit(1)
            }
            do {
                try png.write(to: URL(fileURLWithPath: path))
                exit(0)
            } catch {
                FileHandle.standardError.write(Data("StarhopSnapshot: \(error)\n".utf8))
                exit(1)
            }
        }
    }

    /// `-StarhopSnapshotRectFile <path>`: after the delay, bring the app to the front and write the
    /// window's rect on screen ("x,y,w,h" in points, origin top left, as `screencapture -R` takes it), so
    /// the shoot script captures what the window server draws, Liquid Glass and sheets included, which
    /// `cacheDisplay` can't. The script stops the app; it quits by itself after 30 seconds.
    ///
    /// `screencapture -R` takes whatever is on screen in that rect. On 2026-11-18 the app didn't come to
    /// the front (macOS activation is cooperative, and Nick was using another app), and 16 shots caught his
    /// own windows instead. So the rect is written only while our window is the frontmost one at its
    /// centre and corners, "obscured" otherwise, and `<path>.front` says "1" or "0" every 0.2 seconds after,
    /// so the script can check again after it captures and throw the shot away if anything covered it.
    @MainActor
    private static func scheduleRect(at path: String, delay: Double) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            guard let window = mainWindow, let screen = window.screen ?? NSScreen.screens.first else { exit(1) }
            NSApp.activate()
            window.makeKeyAndOrderFront(nil)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                let primary = NSScreen.screens.first?.frame ?? screen.frame
                let frame = window.frame
                let rect = [frame.minX, primary.maxY - frame.maxY, frame.width, frame.height]
                    .map { String(Int($0.rounded())) }.joined(separator: ",")
                let text = isFrontmost(window) ? rect : "obscured"
                try? Data(text.utf8).write(to: URL(fileURLWithPath: path), options: .atomic)
                reportFront(of: window, to: path + ".front")
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 30) { exit(0) }
        }
    }

    /// Whether this app is active and its own windows are the ones hit at the window's centre and near its
    /// corners (a sheet over it counts as ours; another app's window, or the Dock, doesn't).
    @MainActor
    private static func isFrontmost(_ window: NSWindow) -> Bool {
        guard NSApp.isActive else { return false }
        let ours = Set(NSApp.windows.map(\.windowNumber))
        let f = window.frame
        let inset: CGFloat = 24
        let points = [
            CGPoint(x: f.midX, y: f.midY),
            CGPoint(x: f.minX + inset, y: f.maxY - inset), CGPoint(x: f.maxX - inset, y: f.maxY - inset),
            CGPoint(x: f.minX + inset, y: f.minY + inset), CGPoint(x: f.maxX - inset, y: f.minY + inset),
        ]
        return points.allSatisfy { ours.contains(NSWindow.windowNumber(at: $0, belowWindowWithWindowNumber: 0)) }
    }

    @MainActor
    private static func reportFront(of window: NSWindow, to path: String) {
        try? Data((isFrontmost(window) ? "1" : "0").utf8).write(to: URL(fileURLWithPath: path), options: .atomic)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { reportFront(of: window, to: path) }
    }

    @MainActor
    /// Settings when `-StarhopOpenSettings` or `-StarhopAbout` opened it, the About panel with `-StarhopAboutPanel`,
    /// Booth's own window when it's open (`-StarhopBooth`), else the first: Booth's shots were the Star Map behind
    /// it (2026-11-24).
    private static var mainWindow: NSWindow? {
        let windows = NSApp.windows.filter {
            $0.isVisible && $0.contentView != nil && $0.sheetParent == nil && $0.level == .normal
        }
        if DebugLaunch.opensSettings,
           let settings = windows.first(where: { $0.identifier?.rawValue.contains("Settings") == true }) {
            return settings
        }
        if DebugLaunch.opensAboutPanel, let panel = AboutPanel.window {
            return panel
        }
        return windows.first { $0.identifier?.rawValue.hasPrefix(BoothWindow.id) == true } ?? windows.first
    }

    /// The window's frame view (title bar and toolbar included) as a bitmap.
    @MainActor
    private static func bitmap(of window: NSWindow) -> NSBitmapImageRep? {
        guard let view = window.contentView?.superview ?? window.contentView,
              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
        view.cacheDisplay(in: view.bounds, to: rep)
        return rep
    }

    @MainActor
    private static func render(_ window: NSWindow) -> Data? {
        guard let base = bitmap(of: window) else { return nil }
        guard let sheet = window.attachedSheet, let sheetRep = bitmap(of: sheet) else {
            return base.representation(using: .png, properties: [:])
        }
        // Points to pixels, and the sheet's place in its parent (both frames are in screen points,
        // origin bottom left).
        let scale = CGFloat(base.pixelsWide) / window.frame.width
        let origin = CGPoint(x: sheet.frame.minX - window.frame.minX, y: sheet.frame.minY - window.frame.minY)
        guard let out = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: base.pixelsWide, pixelsHigh: base.pixelsHigh,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ), let context = NSGraphicsContext(bitmapImageRep: out) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        base.draw(in: NSRect(x: 0, y: 0, width: base.pixelsWide, height: base.pixelsHigh))
        sheetRep.draw(in: NSRect(
            x: origin.x * scale, y: origin.y * scale,
            width: sheet.frame.width * scale, height: sheet.frame.height * scale
        ))
        NSGraphicsContext.restoreGraphicsState()
        return out.representation(using: .png, properties: [:])
    }
}
#endif

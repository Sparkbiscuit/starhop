#if DEBUG && os(iOS)
import notify
import UIKit

/// `-StarhopA11yDump <folder>` (iOS, Debug): writes the window's accessibility tree as VoiceOver reads it, on
/// request, for the VoiceOver and Voice Control walk (UITests/AccessibilityWalkTests.swift). XCUITest sees a
/// control's label and value but not its traits, hint, custom actions or Voice Control's input labels, so
/// the app reads them itself. The test writes a name to `<folder>/request`, posts `requestName`; the app
/// writes `<folder>/<name>.txt` and posts `doneName`. One line per element VoiceOver stops on, in its
/// containers' order, indented by container.
enum AccessibilityDump {
    static let requestName = "com.christoforakis.starhop.a11yDump"
    static let doneName = "com.christoforakis.starhop.a11yDumped"

    nonisolated(unsafe) private static var token: Int32 = NOTIFY_TOKEN_INVALID

    static func startIfRequested() {
        guard let folder = DebugFlags.string("StarhopA11yDump"), token == NOTIFY_TOKEN_INVALID else { return }
        notify_register_dispatch(requestName, &token, .main) { _ in
            MainActor.assumeIsolated { write(to: folder) }
        }
    }

    @MainActor
    private static func write(to folder: String) {
        let name = (try? String(contentsOfFile: folder + "/request", encoding: .utf8))?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? "dump"
        var lines: [String] = []
        var records: [[String: Any]] = []
        let windows = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .filter { !$0.isHidden && $0.alpha > 0 }
        for window in windows {
            lines.append("window \(type(of: window)) level=\(window.windowLevel.rawValue)")
            visit(window, depth: 1, into: &lines, records: &records)
        }
        try? (lines.joined(separator: "\n") + "\n").write(toFile: "\(folder)/\(name).txt", atomically: true, encoding: .utf8)
        if let json = try? JSONSerialization.data(withJSONObject: records, options: [.prettyPrinted, .sortedKeys]) {
            try? json.write(to: URL(fileURLWithPath: "\(folder)/\(name).json"), options: .atomic)
        }
        notify_post(doneName)
    }

    @MainActor
    private static func visit(_ object: NSObject, depth: Int, into lines: inout [String], records: inout [[String: Any]]) {
        if let view = object as? UIView, view.isHidden || view.alpha < 0.01 { return }
        if object.accessibilityElementsHidden { return }
        let indent = String(repeating: "  ", count: min(depth, 16))
        if object.isAccessibilityElement {
            lines.append(indent + describe(object))
            records.append(record(object))
            return
        }
        // A container worth naming: one with a label, a modal view, or a declared container type.
        let modal = object.accessibilityViewIsModal
        let containerType = object.accessibilityContainerType
        if let label = object.accessibilityLabel, !label.isEmpty {
            lines.append(indent + "[container '\(label)'\(modal ? " MODAL" : "")\(containerType != .none ? " type=\(containerType.rawValue)" : "")]")
        } else if modal {
            lines.append(indent + "[modal \(type(of: object))]")
        }
        if let elements = object.accessibilityElements as? [NSObject] {
            for element in elements { visit(element, depth: depth + 1, into: &lines, records: &records) }
            return
        }
        let count = object.accessibilityElementCount()
        if count != NSNotFound, count > 0 {
            for index in 0..<count {
                if let element = object.accessibilityElement(at: index) as? NSObject {
                    visit(element, depth: depth + 1, into: &lines, records: &records)
                }
            }
            return
        }
        if let view = object as? UIView {
            for subview in view.subviews { visit(subview, depth: depth + 1, into: &lines, records: &records) }
        }
    }

    @MainActor
    private static func describe(_ object: NSObject) -> String {
        var parts: [String] = ["'\(object.accessibilityLabel ?? "")'"]
        if let value = object.accessibilityValue, !value.isEmpty { parts.append("value='\(value)'") }
        let traits = traitNames(object.accessibilityTraits)
        if !traits.isEmpty { parts.append("traits=" + traits.joined(separator: ",")) }
        if let hint = object.accessibilityHint, !hint.isEmpty { parts.append("hint='\(hint)'") }
        if let actions = object.accessibilityCustomActions, !actions.isEmpty {
            parts.append("actions=[" + actions.map { "'\($0.name)'" }.joined(separator: ", ") + "]")
        }
        let input = object.accessibilityUserInputLabels ?? []
        if !input.isEmpty { parts.append("input=[" + input.map { "'\($0)'" }.joined(separator: ", ") + "]") }
        let identifier = identifier(of: object)
        if !identifier.isEmpty { parts.append("id=\(identifier)") }
        if object.accessibilityRespondsToUserInteraction { parts.append("interactive") }
        let frame = object.accessibilityFrame
        parts.append("@(\(Int(frame.minX)),\(Int(frame.minY)) \(Int(frame.width))x\(Int(frame.height)))")
        return parts.joined(separator: " ")
    }

    /// The same, for a test to read: label, value, traits, hint, actions, input, id, frame.
    @MainActor
    private static func record(_ object: NSObject) -> [String: Any] {
        let frame = object.accessibilityFrame
        return [
            "label": object.accessibilityLabel ?? "",
            "value": object.accessibilityValue ?? "",
            "traits": traitNames(object.accessibilityTraits),
            "hint": object.accessibilityHint ?? "",
            "actions": (object.accessibilityCustomActions ?? []).map(\.name),
            "input": object.accessibilityUserInputLabels ?? [],
            "id": identifier(of: object),
            "frame": [frame.minX, frame.minY, frame.width, frame.height],
        ]
    }

    /// SwiftUI's elements answer `accessibilityIdentifier` without saying they conform to
    /// `UIAccessibilityIdentification`, so it's asked for by name.
    private static func identifier(of object: NSObject) -> String {
        if let identifier = (object as? UIAccessibilityIdentification)?.accessibilityIdentifier { return identifier }
        let selector = NSSelectorFromString("accessibilityIdentifier")
        guard object.responds(to: selector) else { return "" }
        return object.perform(selector)?.takeUnretainedValue() as? String ?? ""
    }

    private static let traitTable: [(UIAccessibilityTraits, String)] = [
        (.button, "button"), (.link, "link"), (.header, "header"), (.searchField, "search"), (.image, "image"),
        (.selected, "selected"), (.playsSound, "sound"), (.keyboardKey, "key"), (.staticText, "text"),
        (.summaryElement, "summary"), (.notEnabled, "disabled"), (.updatesFrequently, "updates"),
        (.startsMediaSession, "media"), (.adjustable, "adjustable"), (.allowsDirectInteraction, "direct"),
        (.causesPageTurn, "pageTurn"), (.tabBar, "tabBar"), (.toggleButton, "toggle"),
        (.supportsZoom, "zoom"),
    ]

    private static func traitNames(_ traits: UIAccessibilityTraits) -> [String] {
        traitTable.filter { traits.contains($0.0) }.map(\.1)
    }
}
#endif

import Foundation

/// A press on Booth's Live Activity: Mixed In or Back in the expanded Dynamic Island
/// (docs/design/booth-live-activity.md, Afternoon ruling). The app runs it on the persisted night as Booth's
/// own buttons do (`BoothModel.perform`); this decides whether the press does anything. A press can come
/// from an activity that's out of date (another night's, or one drawn before the night moved), so each
/// carries the night's ID and is checked against the night as it stands.
public enum BoothRemote {
    public enum Action: String, Sendable, Hashable, CaseIterable {
        case mixIn
        case back
    }

    public enum Outcome: Sendable, Hashable {
        /// The press does what Booth's button would.
        case applies
        /// No night is open (it ended after the activity was drawn).
        case noNight
        /// The press came from another night's activity.
        case otherNight
        /// Mixed In with no Up Next, or Back on the night's first song (or with nothing on).
        case nothingToDo
    }

    public static func check(_ action: Action, nightID: String, night: BoothNight?) -> Outcome {
        guard let night else { return .noNight }
        guard night.id == nightID else { return .otherNight }
        switch action {
        case .mixIn:
            return night.nowID != nil && night.upNext != nil ? .applies : .nothingToDo
        case .back:
            return night.canGoBack ? .applies : .nothingToDo
        }
    }
}

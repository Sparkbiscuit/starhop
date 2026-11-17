import CoreGraphics

/// Where a star sits on screen, for the fly in and out to grow the sky from it. A stand-in until the Star
/// Map's own model says (the Star Map branch adds `NetworkModel.screenPoint(of:)`; delete this file then).
extension NetworkModel {
    func screenPoint(of id: String) -> CGPoint? {
        nil
    }
}

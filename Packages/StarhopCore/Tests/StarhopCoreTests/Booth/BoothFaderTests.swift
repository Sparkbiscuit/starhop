import Testing
@testable import StarhopCore

struct BoothFaderTests {
    @Test func resistanceUsesFingerTravel() {
        #expect(BoothFader.dragPosition(travel: 50, span: 100) == 0.3)
        #expect(BoothFader.dragPosition(travel: -50, span: 100) == -0.3)
        #expect(BoothFader.dragPosition(travel: 50, span: 0) == 0)
    }

    @Test func hysteresisKeepsTheLastSnapBetweenThresholds() {
        #expect(BoothFader.home.snapped(at: 0.5) == .home)
        #expect(BoothFader.home.snapped(at: 0.51) == .mixed)
        #expect(BoothFader.mixed.snapped(at: 0.5) == .mixed)
        #expect(BoothFader.home.snapped(at: 0.45) == .home)
        #expect(BoothFader.mixed.snapped(at: 0.4) == .mixed)
        #expect(BoothFader.mixed.snapped(at: 0.39) == .home)
    }

    @Test func springOvershootIsSoftAndBounded() {
        #expect(BoothFader.capPosition(0) == 0)
        #expect(BoothFader.capPosition(0.45) == 0.45)
        #expect(BoothFader.capPosition(1) == 1)
        let far = BoothFader.capPosition(1.08)
        #expect(abs(far - 1.02095238) < 0.000001)
        #expect(abs(BoothFader.capPosition(-0.16) + 0.0275) < 0.000001)
        #expect(BoothFader.capPosition(100) < 1.04)
        #expect(BoothFader.capPosition(-100) > -0.04)
    }

    @Test func releaseNeedsASnapOrAForwardFlickPastAThird() {
        #expect(BoothFader.mixed.completes(at: 0.45, projected: 0.45))
        #expect(!BoothFader.mixed.completes(at: 0.39, projected: 0.2))
        #expect(BoothFader.home.completes(at: 0.34, projected: 0.51))
        #expect(!BoothFader.home.completes(at: 1.0 / 3, projected: 1))
        #expect(!BoothFader.home.completes(at: 0.45, projected: 0.44))
        #expect(!BoothFader.home.completes(at: 0.45, projected: 0.5))
    }
}

import XCTest

/// The Wheel's ring of codes as obstacles for a selected name (docs/design/map-larger-text.md, fix 3; the Nick pass,
/// 2026-12-02: a selected star near the rim drew "9BGlasshouse"). The gate: in the sample's Keys view, every star near
/// the rim (the major ring, under the codes) selected in turn, at the default size and AX3, each shot for the art
/// director. Glasshouse itself is LargerTextMapTests'. It takes a launch for each star, so the sweep is a class of its own.
final class WheelCodesGateTests: StarhopUITestCase {
    /// Each star near the rim, selected: its name is drawn, and beside its star it keeps 12 pt from the codes.
    @MainActor
    func testRimNamesKeepClearOfTheWheelsCodesAtDefaultSize() throws {
        try rimNamesKeepClearOfTheCodes(at: .standard)
    }

    @MainActor
    func testRimNamesKeepClearOfTheWheelsCodesAtAX3() throws {
        try rimNamesKeepClearOfTheCodes(at: .ax3)
    }

    @MainActor
    private func rimNamesKeepClearOfTheCodes(at size: TextSize) throws {
        try XCTSkipIf(isPad, "the gate's iPhone")
        // The sky as it opens: the stars on screen in the outer part of the dial, by their codes' ring.
        let sky = try launch(.empty, "-StarhopSample", "YES", "-StarhopMapMode", "keys", textSize: size)
        waitFor(sky.staticTexts.matching(NSPredicate(format: "label BEGINSWITH '12B, '")).firstMatch, "the Wheel's 12B", settle: 2)
        let codes = dialCodes(sky).filter { $0.key.hasSuffix("B") }
        XCTAssertEqual(codes.count, 12, "the ring's twelve codes at \(size.shotName)")
        let middles = codes.values.map { CGPoint(x: $0.midX, y: $0.midY) }
        let dial = CGPoint(
            x: middles.map(\.x).reduce(0, +) / CGFloat(middles.count), y: middles.map(\.y).reduce(0, +) / CGFloat(middles.count)
        )
        let ring = middles.map { hypot($0.x - dial.x, $0.y - dial.y) }.reduce(0, +) / CGFloat(middles.count)
        let window = sky.windows.firstMatch.frame
        let stars = sky.buttons.matching(NSPredicate(format: "identifier == '' AND label MATCHES %@", "^.+\\. [0-9]{1,2}[AB], .*"))
        var titles: [String] = []
        for star in stars.allElementsBoundByIndex {
            let frame = star.frame
            guard window.contains(CGPoint(x: frame.midX, y: frame.midY)) else { continue }
            guard hypot(frame.midX - dial.x, frame.midY - dial.y) > 0.66 * ring else { continue }
            guard let title = star.label.components(separatedBy: ", ").first, !title.isEmpty else { continue }
            titles.append(title)
        }
        sky.terminate()
        XCTAssertGreaterThan(titles.count, 8, "the stars near the rim at \(size.shotName): \(titles)")
        print("RIM \(size.shotName): \(titles.joined(separator: " | "))")
        for (n, title) in titles.enumerated() {
            let app = try launch(
                .empty, "-StarhopSample", "YES", "-StarhopMapMode", "keys", "-StarhopNetworkSelect", title, textSize: size
            )
            let star = selectedStar(app, title)
            waitFor(star, "\(title), selected, at \(size.shotName)", settle: 1.5)
            attachShot("keys-rim-\(size.shotName)-\(String(format: "%02d", n + 1))", settle: 0.3)
            assertNameKeepsOffTheCodes(app, star, title, at: size)
            app.terminate()
        }
    }
}

// MARK: - Reading the Wheel

extension StarhopUITestCase {
    /// The selected star's element, named `title`.
    @MainActor
    func selectedStar(_ app: XCUIApplication, _ title: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(
            format: "label BEGINSWITH %@ AND identifier == '' AND selected == true", title + ", "
        )).firstMatch
    }

    /// The dial's codes on screen, by code: each a text whose label is the code and its key ("9B, D-flat major"). The hub's
    /// readout says its tempo too ("9A, E minor. 124 BPM") and isn't one.
    @MainActor
    func dialCodes(_ app: XCUIApplication) -> [String: CGRect] {
        let texts = app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", "^[0-9]{1,2}[AB], [^.]*$"))
        var codes: [String: CGRect] = [:]
        for text in texts.allElementsBoundByIndex {
            codes[String(text.label.prefix { $0 != "," })] = text.frame
        }
        return codes
    }

    /// A selected star's element is the 44 pt round the star joined with its name as placed
    /// (`NetworkModel.refreshAccessibility`), so the name's own rect isn't there for the test, and the corners the join
    /// adds can reach a code the name doesn't (Weekender over 10B, Golden Mile under 8B). What it can check:
    /// - the name is drawn (the element is more than the 44 pt);
    /// - a name beside its star, outward along the radius (the element no taller than the 44 pt), keeps 12 pt
    ///   (`NetworkLabels.codeClearance`) from every code but its star's own key's ("9BGlasshouse" had 3). Its part past
    ///   the 44 pt is surely name, on the row its anchor sets: the star's middle moved out along the radius by the ring
    ///   and the gap.
    /// A name over or under its star keeps from a code by the padding alone, as the label pass has it
    /// (StarMapLabelTests); the shots show those. The dial's middle is its twelve outer codes' middle.
    @MainActor
    func assertNameKeepsOffTheCodes(
        _ app: XCUIApplication, _ star: XCUIElement, _ title: String, at size: TextSize,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        guard star.exists else { return }
        let frame = star.frame
        let own = star.label.components(separatedBy: ". ").lazy
            .map { String($0.prefix { $0 != "," }) }
            .first { $0.range(of: "^[0-9]{1,2}[AB]$", options: .regularExpression) != nil }
        XCTAssertGreaterThan(frame.width * frame.height, 44 * 44 + 1, "\(title)'s name is drawn at \(size.shotName)", file: file, line: line)
        let codes = dialCodes(app)
        let outer = codes.filter { $0.key.hasSuffix("B") }.values
        guard outer.count == 12 else { return XCTFail("the Wheel's twelve outer codes at \(size.shotName)", file: file, line: line) }
        let dial = CGPoint(x: outer.map(\.midX).reduce(0, +) / 12, y: outer.map(\.midY).reduce(0, +) / 12)
        // Beside its star: leading on the dial's right, trailing on its left.
        guard frame.height <= 45, frame.width > 45 else { return }
        let leading = frame.midX > dial.x
        let middle = CGPoint(x: leading ? frame.minX + 22 : frame.maxX - 22, y: frame.midY)
        let out = hypot(middle.x - dial.x, middle.y - dial.y)
        guard out > 1 else { return }
        // The ringed core's reach and the 6 pt gap: about 16 pt.
        let row = middle.y + (middle.y - dial.y) / out * 16
        let name = CGRect(
            x: leading ? frame.minX + 44 : frame.minX, y: row - 5, width: frame.width - 44, height: 10
        )
        for (code, rect) in codes where code != own {
            XCTAssertFalse(
                name.intersects(rect.insetBy(dx: -12, dy: 0)),
                "\(title)'s name (\(name), beside its star) keeps 12 pt from \(code) (\(rect)) at \(size.shotName)",
                file: file, line: line
            )
        }
    }
}

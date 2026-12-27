import XCTest

final class DemoWalkthroughUITests: XCTestCase {
    private let lines = [
        "the quick brown fox jumps over the lazy dog",
        "pack my box with five dozen liquor jugs",
        "sphinx of black quartz judge my vow",
        "how vexingly quick daft zebras jump",
        "two driven jocks help fax my big quiz",
    ]

    private let row0 = Array("qwertyuiop").map(String.init)
    private let row1 = Array("asdfghjkl").map(String.init)
    private let row2 = Array("zxcvbnm").map(String.init)

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testWalkthrough() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-keyfit-demo-reset"]
        app.launch()

        XCTAssertTrue(app.staticTexts["KeyFit"].waitForExistence(timeout: 8))
        pause(2.0)

        // Profile menu, then dismiss.
        let profile = app.buttons["Two-Handed"].firstMatch
        if profile.waitForExistence(timeout: 2) {
            profile.tap()
            pause(1.3)
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.42)).tap()
            pause(0.6)
        }

        app.tabBars.buttons["Train"].tap()
        let frame = element(app, "blindTapFrame")
        XCTAssertTrue(frame.waitForExistence(timeout: 5))
        pause(1.2)

        var tapIndex = 0
        for (lineIndex, line) in lines.enumerated() {
            for ch in line where ch != " " {
                let letter = String(ch)
                let center = standardCenter(letter)
                let offset = fingerOffset(letter: letter, index: tapIndex)
                let dx = min(0.96, max(0.04, center.x + offset.x))
                let dy = min(0.94, max(0.06, center.y + offset.y))
                frame.coordinate(withNormalizedOffset: CGVector(dx: dx, dy: dy)).press(forDuration: 0.01)
                tapIndex += 1
            }
            if lineIndex < lines.count - 1 {
                pause(0.7)
            }
        }

        XCTAssertTrue(app.staticTexts["Layout trained"].waitForExistence(timeout: 6))
        pause(2.6)

        app.buttons["Adjust keys"].tap()
        let adjust = element(app, "adjustKeyboard")
        XCTAssertTrue(adjust.waitForExistence(timeout: 5))
        pause(1.3)

        drag(adjust, letter: "g", dx: 0.045, dy: 0.07)
        pause(0.7)
        drag(adjust, letter: "k", dx: -0.04, dy: -0.055)
        pause(0.8)

        // Tap a key to reveal width and height controls.
        let a = standardCenter("a")
        adjust.coordinate(withNormalizedOffset: CGVector(dx: a.x, dy: a.y)).tap()
        pause(1.2)

        if app.staticTexts["Width"].waitForExistence(timeout: 2) {
            let sliders = app.sliders
            if sliders.count >= 3 {
                sliders.element(boundBy: sliders.count - 2).adjust(toNormalizedSliderPosition: 0.78)
                pause(0.9)
            }
        }

        // Middle-row width slider is the first slider when the key editor is open,
        // otherwise the first slider on the page.
        if app.sliders.count > 0 {
            app.sliders.element(boundBy: 0).adjust(toNormalizedSliderPosition: 0.62)
            pause(1.0)
        }

        app.tabBars.buttons["Play"].tap()
        let keyboard = element(app, "adaptiveKeyboard")
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5))
        pause(1.2)

        typeLetters(keyboard, "hello")
        pause(0.45)
        tapLetterZone(keyboard, nx: 0.067, ny: 5.0 / 6.0) // Shift
        pause(0.35)
        typeLetters(keyboard, "k")
        typeLetters(keyboard, "eyfit")
        tapBottom(keyboard, x: 0.49) // Space
        pause(0.4)
        typeLetters(keyboard, "today")
        pause(0.8)

        tapBottom(keyboard, x: 0.10) // 123
        pause(0.9)
        tapLetterZone(keyboard, nx: 0.15, ny: 1.0 / 6.0) // 2
        tapLetterZone(keyboard, nx: 0.65, ny: 1.0 / 6.0) // 7
        pause(0.7)

        tapLetterZone(keyboard, nx: 0.07, ny: 5.0 / 6.0) // #+=
        pause(0.9)
        tapLetterZone(keyboard, nx: 0.45, ny: 1.0 / 6.0) // #
        tapLetterZone(keyboard, nx: 0.85, ny: 1.0 / 6.0) // +
        pause(0.7)

        tapBottom(keyboard, x: 0.10) // ABC
        pause(0.6)

        // Backspace a couple of characters.
        tapLetterZone(keyboard, nx: 0.93, ny: 5.0 / 6.0)
        pause(0.35)
        tapLetterZone(keyboard, nx: 0.93, ny: 5.0 / 6.0)
        pause(0.8)

        // Typo, backspace, correction so self-adapt can register.
        typeLetters(keyboard, "s")
        pause(0.25)
        tapLetterZone(keyboard, nx: 0.93, ny: 5.0 / 6.0)
        pause(0.3)
        typeLetters(keyboard, "a")
        pause(1.0)

        signalAppearance("dark")
        pause(3.2)
        signalAppearance("light")
        pause(2.0)
        signalAppearance("done")
        pause(0.4)
    }

    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    private func pause(_ seconds: TimeInterval) {
        Thread.sleep(forTimeInterval: seconds)
    }

    private func standardCenter(_ letter: String) -> (x: Double, y: Double) {
        if let idx = row0.firstIndex(of: letter) {
            return ((Double(idx) + 0.5) / 10.0, 1.0 / 6.0)
        }
        if let idx = row1.firstIndex(of: letter) {
            let inset = 0.05
            let span = 1.0 - 2.0 * inset
            return (inset + ((Double(idx) + 0.5) / 9.0) * span, 0.5)
        }
        if let idx = row2.firstIndex(of: letter) {
            let left = 0.135
            let right = 0.865
            return (left + ((Double(idx) + 0.5) / 7.0) * (right - left), 5.0 / 6.0)
        }
        return (0.5, 0.5)
    }

    private func fingerOffset(letter: String, index: Int) -> (x: Double, y: Double) {
        let left = Set(Array("qwertasdfgzxcv").map(String.init))
        let side = left.contains(letter) ? -1.0 : 1.0
        let jitterX = sin(Double(index) * 1.7) * 0.012
        let jitterY = cos(Double(index) * 1.3) * 0.010
        return (side * 0.028 + jitterX, 0.022 + jitterY)
    }

    private func drag(_ preview: XCUIElement, letter: String, dx: Double, dy: Double) {
        let c = standardCenter(letter)
        let start = preview.coordinate(withNormalizedOffset: CGVector(dx: c.x, dy: c.y))
        let end = preview.coordinate(withNormalizedOffset: CGVector(dx: c.x + dx, dy: c.y + dy))
        start.press(forDuration: 0.2, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.25)
    }

    private func typeLetters(_ keyboard: XCUIElement, _ text: String) {
        for ch in text.lowercased() {
            let c = standardCenter(String(ch))
            tapLetterZone(keyboard, nx: c.x, ny: c.y)
            pause(0.12)
        }
    }

    /// Letter-zone normalized point mapped into the full 4-row keyboard view.
    private func tapLetterZone(_ keyboard: XCUIElement, nx: Double, ny: Double) {
        let mapped = mapLetterZone(nx: nx, ny: ny)
        keyboard.coordinate(withNormalizedOffset: CGVector(dx: mapped.x, dy: mapped.y)).press(forDuration: 0.04)
    }

    private func tapBottom(_ keyboard: XCUIElement, x: Double) {
        // Bottom row sits below the 76% letter zone, inside 4pt padding.
        let y = 0.90
        keyboard.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)).press(forDuration: 0.04)
    }

    private func mapLetterZone(nx: Double, ny: Double) -> (x: Double, y: Double) {
        // Matches AdaptiveLayoutEngine padding of 4pt on a 236pt-tall keyboard.
        let height = 236.0
        let width = 393.0
        let padX = 4.0
        let padY = 4.0
        let innerW = width - 2 * padX
        let innerH = height - 2 * padY
        let topH = innerH * 0.76
        let x = (padX + nx * innerW) / width
        let y = (padY + ny * topH) / height
        return (x, y)
    }

    private func signalAppearance(_ value: String) {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("keyfit-demo-appearance")
        try? value.write(to: url, atomically: true, encoding: .utf8)
        print("KEYFIT_DEMO_APPEARANCE=\(value)")
        fflush(stdout)
    }
}

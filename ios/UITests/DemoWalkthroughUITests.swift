import XCTest

final class DemoWalkthroughUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testWalkthrough() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-keyfit-demo-reset", "-keyfit-demo-play"]
        app.launch()
        XCTAssertTrue(app.staticTexts["KeyFit"].waitForExistence(timeout: 8))
        // The app drives the walkthrough itself so the recording stays paced for watching.
        Thread.sleep(forTimeInterval: 48)
        XCTAssertTrue(app.state == .runningForeground)
    }
}

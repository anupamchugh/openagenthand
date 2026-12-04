import XCTest

final class FleetTests: XCTestCase {
    /// Opens the fleet from the main screen's toolbar, takes off, and keeps screenshots as evidence.
    @MainActor
    func testFleetOpensFromMainScreenAndTakesOff() {
        let app = XCUIApplication()
        app.launch()
        let open = app.buttons["open-fleet"]
        XCTAssertTrue(open.waitForExistence(timeout: 30))
        open.tap()

        let status = app.staticTexts["fleet-status"]
        XCTAssertTrue(status.waitForExistence(timeout: 30))
        app.buttons["fleet-takeoff"].tap()
        let hovering = NSPredicate(format: "label CONTAINS %@", "Taking off")
        expectation(for: hovering, evaluatedWith: status)
        waitForExpectations(timeout: 15)
        // Craft rise 1 m at 0.5 m/s.
        sleep(4)
        keepScreenshot("Fleet opened from the main screen, airborne")

        app.swipeUp()
        sleep(2)
        keepScreenshot("Fleet fingers")
    }

    @MainActor
    private func keepScreenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

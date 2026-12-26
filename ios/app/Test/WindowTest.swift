import XCTest

/// Opens the window over other apps on a simulator, where a drawn chat takes the place of the captured screen.
final class WindowTest: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    func testWindow() {
        let app = XCUIApplication()
        app.launch()
        let open = app.buttons["Open the window"]
        XCTAssertTrue(open.waitForExistence(timeout: 20), app.debugDescription)
        for _ in 0..<4 where !open.isHittable { app.swipeUp() }
        shoot("1 app")
        open.tap()
        shoot("2 being tested")
        let report = app.staticTexts["report"], ready = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Ready'")).firstMatch
        let isReady = ready.waitForExistence(timeout: 40)
        shoot("3 ready")
        print("RESULT \(report.exists ? report.label.replacingOccurrences(of: "\n", with: "\nRESULT ") : "no report")")
        XCTAssertTrue(isReady)
        XCUIDevice.shared.press(.home)
        for n in 1...8 { sleep(2); shoot("4 home \(n)") }
        app.activate()
        sleep(3)
        shoot("5 app again")
        print("RESULT \(report.label.replacingOccurrences(of: "\n", with: "\nRESULT "))")
        XCTAssertTrue(report.label.contains("looked under it"))
        XCTAssertTrue(report.label.contains("behind auto") || report.label.contains("behind cpu"), "it goes on reading while another app is in front")
    }

    private func shoot(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}

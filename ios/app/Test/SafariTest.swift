import XCTest

/// Turns Satr on the way a person does, then checks in Safari itself that the words are covered.
/// Needs Test/page.html at http://localhost:8765/page.html
final class SafariTest: XCTestCase {
    private let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
    private let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")

    override func setUp() { continueAfterFailure = false }

    func testSafari() {
        openPage()
        XCTAssertTrue(safari.staticTexts["covered 0"].waitForExistence(timeout: 20), tree(safari))
        XCTAssertEqual(strips(), 0, "nothing may be covered before Satr is on")

        let app = XCUIApplication()
        app.launch()
        shoot("1 app, off")
        app.buttons["Turn on Satr"].tap()
        let allow = settings.switches.firstMatch
        XCTAssertTrue(allow.waitForExistence(timeout: 20), tree(settings))
        shoot("2 settings")
        turnOn(allow)
        let sites = settings.descendants(matching: .any).matching(NSPredicate(format: "label IN {'Other Websites', 'All Websites'}")).firstMatch
        XCTAssertTrue(sites.waitForExistence(timeout: 10), tree(settings))
        sites.tap()
        let yes = settings.descendants(matching: .any).matching(NSPredicate(format: "label == 'Allow'")).firstMatch
        XCTAssertTrue(yes.waitForExistence(timeout: 10), tree(settings))
        yes.tap()
        shoot("3 settings, allowed")
        app.activate()
        XCTAssertTrue(app.staticTexts["Satr is on"].waitForExistence(timeout: 10), tree(app))
        shoot("4 app, on")

        openPage()
        XCTAssertTrue(safari.staticTexts["covered 2"].waitForExistence(timeout: 20), tree(safari))
        shoot("5 page")
        XCTAssertEqual(strips(), 2, "both words have to be painted over")

        // The settings page, with a word of one's own.
        safari.descendants(matching: .any).matching(identifier: "PageFormatMenuButton").firstMatch.tap()
        let satr = safari.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Satr' AND label != 'Satr test'")).firstMatch
        XCTAssertTrue(satr.waitForExistence(timeout: 10), tree(safari))
        shoot("6 menu")
        satr.tap()
        let word = safari.textFields["Word or phrase"]
        XCTAssertTrue(word.waitForExistence(timeout: 10), tree(safari))
        shoot("7 popup")
        word.tap()
        word.typeText("زلمة")
        safari.buttons["Add"].tap()
        shoot("8 popup, word added")
        openPage()
        XCTAssertTrue(safari.staticTexts["covered 3"].waitForExistence(timeout: 20), tree(safari))
        XCTAssertEqual(strips(), 3)
        shoot("9 page, own word")
    }

    private func openPage() {
        XCUIDevice.shared.system.open(URL(string: "http://localhost:8765/page.html?\(UUID())")!)
        XCTAssertTrue(safari.wait(for: .runningForeground, timeout: 30))
    }

    private func turnOn(_ control: XCUIElement) {
        for _ in 0..<3 where control.value as? String != "1" {
            control.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
            sleep(1)
        }
        XCTAssertEqual(control.value as? String, "1", tree(settings))
    }

    private func shoot(_ name: String) {
        sleep(1)
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func tree(_ app: XCUIApplication) -> String {
        shoot("failed here")
        return app.debugDescription
    }

    /// How many strips of cloth are on the screen: groups of rows with a long run of pixels in the colour #26365e.
    private func strips() -> Int {
        sleep(1)
        let image = XCUIScreen.main.screenshot().image.cgImage!
        let width = image.width, height = image.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let context = CGContext(data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let cloth = [0x26, 0x36, 0x5E]
        var count = 0, inside = false
        for y in 0..<height {
            var run = 0, longest = 0
            for x in 0..<width {
                let i = (y * width + x) * 4
                run = (0..<3).allSatisfy { abs(Int(pixels[i + $0]) - cloth[$0]) <= 6 } ? run + 1 : 0
                longest = max(longest, run)
            }
            let covered = longest > 60
            if covered && !inside { count += 1 }
            inside = covered
        }
        return count
    }
}

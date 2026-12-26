import XCTest

/// Turns Satr on the way a person does, then checks in Safari itself that the words are covered.
/// Needs Test/page.html at http://localhost:8765/page.html
final class SafariTest: XCTestCase {
    private let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
    private let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
    private let arabic = Locale.preferredLanguages.first?.hasPrefix("ar") == true

    override func setUp() { continueAfterFailure = false }

    func testSafari() {
        openPage()
        XCTAssertTrue(safari.staticTexts["covered 0"].waitForExistence(timeout: 60), tree(safari))
        XCTAssertEqual(strips(), 0, "nothing may be covered before Satr is on")

        let app = XCUIApplication()
        app.launch()
        shoot("1 app, off")
        app.buttons[arabic ? "شغّل ستر" : "Turn on Satr"].tap()
        if !settings.wait(for: .runningForeground, timeout: 10) {
            shoot("1b app, the button did not work")
            settings.launch()  // so take the way that the app shows now
            for names in [["Apps", "التطبيقات"], ["Safari", "سفاري"], ["Extensions", "الملحقات"]] { find(names, in: settings).tap() }
        }
        let allow = settings.switches.firstMatch
        if !allow.waitForExistence(timeout: 5) { find(["Satr", "ستر"], in: settings).tap() }
        XCTAssertTrue(allow.waitForExistence(timeout: 10), tree(settings))
        shoot("2 settings")
        turnOn(allow)
        shoot("3 settings, on")
        find(["Other Websites", "All Websites", "مواقع الويب الأخرى", "كل مواقع الويب", "جميع مواقع الويب"], in: settings).tap()
        shoot("4 websites")
        find(["Allow", "سماح", "السماح"], in: settings).tap()
        shoot("5 websites, allowed")
        app.activate()
        let knows = app.staticTexts[arabic ? "ستر يعمل" : "Satr is on"].waitForExistence(timeout: 5)
        print("RESULT the app knows that it is on: \(knows)")  // on a simulator Safari does not tell it
        shoot("6 app, on")

        openPage()
        let atOnce = safari.staticTexts["covered 2"].waitForExistence(timeout: 45)  // the first start of the extension is slow here
        print("RESULT the first page was covered without opening it again: \(atOnce)")
        if !atOnce { openPage() }
        XCTAssertTrue(safari.staticTexts["covered 2"].waitForExistence(timeout: 45), tree(safari))
        shoot("7 page")
        XCTAssertEqual(strips(), 2, "both words have to be painted over")

        // The settings page, with a word of one's own.
        safari.descendants(matching: .any).matching(identifier: "PageFormatMenuButton").firstMatch.tap()
        shoot("8 menu")
        find(["Satr", "ستر"], in: safari).tap()
        let word = safari.webViews.textFields.firstMatch
        XCTAssertTrue(word.waitForExistence(timeout: 10), tree(safari))
        shoot("9 popup")
        word.tap()
        word.typeText("زلمة")
        safari.webViews.buttons[arabic ? "أضف" : "Add"].tap()
        shoot("10 popup, word added")
        openPage()
        XCTAssertTrue(safari.staticTexts["covered 3"].waitForExistence(timeout: 20), tree(safari))
        XCTAssertEqual(strips(), 3)
        shoot("11 page, own word")
    }

    /// The control with one of these names (Safari adds " - Trusted" and the like), scrolled to if need be.
    private func find(_ names: [String], in app: XCUIApplication) -> XCUIElement {
        let exact = NSPredicate(format: "label IN %@", names)
        for _ in 0..<8 {
            for type in [XCUIElement.ElementType.button, .cell, .staticText] {
                let all = app.descendants(matching: type)
                for query in [all.matching(exact)] + names.map({ all.matching(NSPredicate(format: "label BEGINSWITH %@ AND NOT label CONTAINS 'test'", $0 + " ")) }) {
                    let found = query.firstMatch
                    if found.exists && found.isHittable { return found }
                }
            }
            app.swipeUp(velocity: .slow)
        }
        XCTFail("no \(names) in " + tree(app))
        return app
    }

    private func openPage() {
        XCUIDevice.shared.system.open(URL(string: "http://localhost:8765/page.html?\(UUID())")!)
        XCTAssertTrue(safari.wait(for: .runningForeground, timeout: 30))
    }

    private func turnOn(_ control: XCUIElement) {
        for _ in 0..<3 where control.value as? String != "1" {
            control.coordinate(withNormalizedOffset: CGVector(dx: arabic ? 0.1 : 0.9, dy: 0.5)).tap()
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

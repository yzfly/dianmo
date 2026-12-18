import XCTest

// Run on a Simplified Chinese simulator with the Dianmo keyboard enabled.
final class Touch: XCTestCase {
    func testDianmo() {
        let app = XCUIApplication(bundleIdentifier: "io.yzfly.dianmo")
        app.launch()
        XCUIDevice.shared.orientation = .landscapeLeft
        let field = app.textViews.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 4))
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.4)).tap()
        if !app.keyboards.firstMatch.waitForExistence(timeout: 2) && !app.buttons["换键盘"].exists {
            field.tap()
        }
        let globe = app.buttons["下一个键盘"]
        if !app.buttons["换键盘"].waitForExistence(timeout: 2) && globe.exists {
            globe.press(forDuration: 1)
            app.cells["点墨, 中文"].tap()
        }
        XCTAssertTrue(app.buttons["换键盘"].waitForExistence(timeout: 4))
        for key in ["返回", "中", "全拼"] where app.buttons[key].exists {
            app.buttons[key].tap()
        }
        for key in ["n", "i", "h", "a", "o", "你好"] {
            app.buttons[key].firstMatch.tap()
        }
        XCTAssertEqual(field.value as? String, "你好")
        app.buttons["九键"].tap()
        for key in ["6MNO", "4GHI", "4GHI", "2ABC", "6MNO", "空格"] {
            app.buttons[key].firstMatch.tap()
        }
        XCTAssertEqual(field.value as? String, "你好你好")
        app.buttons["⌫"].press(forDuration: 1.2)
        XCTAssertEqual(field.value as? String ?? "", "")
        for key in ["英", "⇧", "A", "b", "←", "123", "2"] {
            app.buttons[key].firstMatch.tap()
        }
        XCTAssertEqual(field.value as? String, "A2b")
    }
}

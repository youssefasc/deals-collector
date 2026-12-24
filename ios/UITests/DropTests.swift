import XCTest

final class DropTests: XCTestCase {
    func shot(_ n: String) { try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "/tmp/orood_\(n).png")) }
    func testNotificationArrivesAndOpensProduct() {
        let app = XCUIApplication(), sb = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        app.launchArguments = ["-route", "favs", "-testdrop"]; app.launch()
        let allow = sb.buttons.matching(NSPredicate(format: "label IN {'Allow', 'السماح', 'سماح'}")).firstMatch
        XCTAssertTrue(allow.waitForExistence(timeout: 40), "permission prompt"); shot("ask"); allow.tap()
        let n = sb.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'السعر نزل'")).firstMatch
        XCTAssertTrue(n.waitForExistence(timeout: 40), "notification"); shot("notif"); n.tap()
        let buy = app.buttons.matching(NSPredicate(format: "label CONTAINS 'اشتري من'")).firstMatch
        XCTAssertTrue(buy.waitForExistence(timeout: 20), "product opened"); sleep(3); shot("opened")
        app.navigationBars.buttons.firstMatch.tap(); sleep(3); shot("favs")
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'جرسها شغال'")).firstMatch.waitForExistence(timeout: 8), "alerts row")
        let off = app.buttons["وقّف إشعار السعر"], on = app.buttons["شغّل إشعار السعر"]
        XCTAssertTrue(off.waitForExistence(timeout: 5), "bell"); off.tap()
        XCTAssertTrue(on.waitForExistence(timeout: 5), "bell off"); sleep(1); shot("muted")
        app.terminate(); app.launchArguments = ["-route", "favs"]; app.launch()
        XCTAssertTrue(on.waitForExistence(timeout: 15), "choice survives relaunch"); on.tap(); XCTAssertTrue(off.waitForExistence(timeout: 5), "bell on again")
    }
}

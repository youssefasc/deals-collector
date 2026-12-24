import XCTest

final class DropTests: XCTestCase {
    override func tearDown() { XCUIApplication().terminate(); sleep(3) }
    func shot(_ n: String) { try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "/tmp/orood_\(n).png")) }
    func testNotificationArrivesAndOpensProduct() {
        let app = XCUIApplication(), sb = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        app.launchArguments = ["-route", "favs", "-testdrop"]; app.launch()
        let allow = sb.buttons.matching(NSPredicate(format: "label IN {'Allow', 'السماح', 'سماح'}")).firstMatch
        if allow.waitForExistence(timeout: 30) { allow.tap() }      // لو اختبار قبله وافق خلاص مش هيظهر
        let n = sb.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'السعر نزل'")).firstMatch
        XCTAssertTrue(n.waitForExistence(timeout: 60), "notification"); n.tap()
        let buy = app.buttons.matching(NSPredicate(format: "label CONTAINS 'اشتري من'")).firstMatch
        XCTAssertTrue(buy.waitForExistence(timeout: 20), "product opened"); sleep(3); shot("opened")
        app.navigationBars.buttons.firstMatch.tap(); sleep(3); shot("favs")
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'جرسها شغال'")).firstMatch.waitForExistence(timeout: 8), "alerts row")
        let off = app.buttons["وقّف إشعارات المنتج"], on = app.buttons["شغّل إشعارات المنتج"]
        XCTAssertTrue(off.waitForExistence(timeout: 5), "bell"); off.tap()
        XCTAssertTrue(on.waitForExistence(timeout: 5), "bell off"); sleep(1); shot("muted")
        app.terminate(); app.launchArguments = ["-route", "favs"]; app.launch()
        XCTAssertTrue(on.waitForExistence(timeout: 15), "choice survives relaunch"); on.tap(); XCTAssertTrue(off.waitForExistence(timeout: 5), "bell on again")
    }
    private func el(_ a: XCUIApplication, _ t: String) -> XCUIElement { a.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", t)).firstMatch }
    func testAddFromCardAndNotesLog() {
        let app = XCUIApplication(); app.launchArguments = ["-route", "deals"]; app.launch()
        let add = app.buttons["ضيف لمنتجاتي"].firstMatch; XCTAssertTrue(add.waitForExistence(timeout: 30)); sleep(2)
        for _ in 0..<4 where !add.isHittable { app.swipeUp() }
        add.tap()
        let sb = XCUIApplication(bundleIdentifier: "com.apple.springboard"), allow = sb.buttons.matching(NSPredicate(format: "label IN {'Allow', 'السماح', 'سماح'}")).firstMatch
        if allow.waitForExistence(timeout: 25) { allow.tap() }
        XCTAssertTrue(app.buttons["شيل من منتجاتي"].firstMatch.waitForExistence(timeout: 5), "card shows added"); XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label CONTAINS 'اشتري من'")).firstMatch.exists, "card did not open"); shot("card")
        app.tabBars.buttons["منتجاتي"].firstMatch.tap()
        XCTAssertTrue(app.buttons["وقّف إشعارات المنتج"].firstMatch.waitForExistence(timeout: 8), "in my products")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'الإشعارات'")).firstMatch.tap(); sleep(1)
        XCTAssertTrue(el(app, "امسح السجل").exists || el(app, "لسه مفيش إشعارات").exists, "log")
    }
    func testShoppingList() {
        let app = XCUIApplication(); app.launchArguments = ["-route", "favs", "-sec", "list"]; app.launch()
        app.buttons["ضيف طلبات للقايمة"].firstMatch.tap()
        let f = app.textFields.firstMatch; XCTAssertTrue(f.waitForExistence(timeout: 8)); f.tap(); f.typeText("لبن جهينة")
        let r = app.buttons.matching(NSPredicate(format: "label CONTAINS 'الأرخص من'")).firstMatch; let ok = r.waitForExistence(timeout: 30); shot("add")
        if !ok { print("FIELD", f.value ?? "nil"); app.descendants(matching: .any).allElementsBoundByIndex.prefix(60).forEach { if !$0.label.isEmpty { print("SEEN", $0.elementType.rawValue, $0.label.prefix(90)) } } }
        XCTAssertTrue(ok, "results"); sleep(2); r.tap(); sleep(1)
        app.buttons["تم"].tap()
        XCTAssertTrue(el(app, "القايمة بكام في كل متجر").waitForExistence(timeout: 20), "totals")
        app.buttons["زود الكمية"].firstMatch.tap()
        let s = app.buttons.matching(NSPredicate(format: "label CONTAINS 'كل الطلبات عنده'")).firstMatch; XCTAssertTrue(s.waitForExistence(timeout: 15), "store total"); s.tap(); sleep(2); shot("list_one")
        app.terminate(); app.launch(); XCTAssertTrue(app.buttons["قلل الكمية"].firstMatch.waitForExistence(timeout: 15), "list and quantity survive relaunch")
    }
}

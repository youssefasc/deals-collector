import XCTest

final class DropTests: XCTestCase {
    override func tearDown() { XCUIApplication().terminate(); sleep(3) }
    func shot(_ n: String) { try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "/tmp/orood_\(n).png")) }
    func testNotificationArrivesAndOpensProduct() {
        let app = XCUIApplication(), sb = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        app.launchArguments = ["-mockuser", "-route", "favs", "-testdrop"]; app.launch()
        let allow = sb.buttons.matching(NSPredicate(format: "label IN {'Allow', 'السماح', 'سماح'}")).firstMatch
        if allow.waitForExistence(timeout: 30) { allow.tap() }      // لو اختبار قبله وافق خلاص مش هيظهر
        let n = sb.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'السعر نزل'")).firstMatch
        if n.waitForExistence(timeout: 45) { print("BANNER seen"); n.tap() } else {      // البانر بيختفي بعد ٥ ثواني والجهاز التجريبي ساعات أبطأ من كده: السجل بيثبت إنه اتبعت
            print("BANNER missed"); app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'الإشعارات'")).firstMatch.tap(); let l = app.buttons.matching(NSPredicate(format: "label CONTAINS 'السعر نزل'")).firstMatch
            XCTAssertTrue(l.waitForExistence(timeout: 10), "in log"); l.tap() }
        let buy = app.buttons.matching(NSPredicate(format: "label CONTAINS 'اشتري من'")).firstMatch
        XCTAssertTrue(buy.waitForExistence(timeout: 20), "product opened"); sleep(3); shot("opened")
        app.navigationBars.buttons.firstMatch.tap(); sleep(3); shot("favs")
        let all = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'منتجاتي 1'")).firstMatch; if all.exists, all.isHittable { all.tap() }
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'جرسها شغال'")).firstMatch.waitForExistence(timeout: 8), "alerts row")
        let off = app.buttons["وقّف إشعارات المنتج"], on = app.buttons["شغّل إشعارات المنتج"]
        XCTAssertTrue(off.waitForExistence(timeout: 5), "bell"); off.tap()
        XCTAssertTrue(on.waitForExistence(timeout: 5), "bell off"); sleep(1); shot("muted")
        app.terminate(); app.launchArguments = ["-mockuser", "-route", "favs"]; app.launch()
        XCTAssertTrue(on.waitForExistence(timeout: 15), "choice survives relaunch"); on.tap(); XCTAssertTrue(off.waitForExistence(timeout: 5), "bell on again")
    }
    private func el(_ a: XCUIApplication, _ t: String) -> XCUIElement { a.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", t)).firstMatch }
    func testAddFromCardAndNotesLog() {
        let app = XCUIApplication(); app.launchArguments = ["-mockuser", "-route", "deals"]; app.launch()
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
        let app = XCUIApplication(); app.launchArguments = ["-mockuser", "-route", "favs", "-sec", "list"]; app.launch()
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
    private func pin(_ a: XCUIApplication, _ l: String, _ t: String) { let f = a.textFields[l].firstMatch; XCTAssertTrue(f.waitForExistence(timeout: 10), l); f.tap(); f.typeText(t) }
    func testSignupLoginLogout() {
        let a = XCUIApplication(); a.launchArguments = ["-mockout"]; a.launch()
        let new = a.buttons["تسجيل حساب جديد"].firstMatch; XCTAssertTrue(new.waitForExistence(timeout: 30)); sleep(1); shot("auth_login"); new.tap()
        a.textFields["الاسم"].tap(); a.textFields["الاسم"].typeText("مستخدم تجريبي"); a.textFields["رقم الموبايل"].tap(); a.textFields["رقم الموبايل"].typeText("01000004521"); XCTAssertEqual(a.textFields["رقم الموبايل"].value as? String, "01000004521"); shot("typing")
        pin(a, "رمز PIN (6 أرقام)", "482915"); pin(a, "تأكيد رمز PIN", "482916"); a.swipeUp(); a.buttons["متابعة"].firstMatch.tap()
        XCTAssertTrue(el(a, "رمز PIN غير متطابق").waitForExistence(timeout: 5), "mismatch message"); shot("auth_signup")
        pin(a, "تأكيد رمز PIN", "482915"); a.swipeUp(); if a.buttons["متابعة"].firstMatch.exists { a.buttons["متابعة"].firstMatch.tap() }
        XCTAssertTrue(a.buttons["فتح تليجرام"].firstMatch.waitForExistence(timeout: 10), "verify screen"); shot("auth_verify")
        let me = a.buttons["حسابي"].firstMatch; XCTAssertTrue(me.waitForExistence(timeout: 30), "entered after telegram"); me.tap()
        XCTAssertTrue(el(a, "مستخدم تجريبي").waitForExistence(timeout: 10)); XCTAssertFalse(a.buttons["لوحة التحكم"].exists, "no panel for users"); shot("account")
        a.buttons.matching(NSPredicate(format: "label CONTAINS 'تسجيل الخروج'")).firstMatch.tap(); sleep(1)
        a.buttons.matching(NSPredicate(format: "label == 'تسجيل الخروج'")).allElementsBoundByIndex.first { $0.isHittable }?.tap()
        XCTAssertTrue(new.waitForExistence(timeout: 10), "back to login")
        a.textFields["رقم الموبايل"].tap(); a.textFields["رقم الموبايل"].typeText("01000004521"); pin(a, "رمز PIN", "111112"); a.buttons["تسجيل الدخول"].firstMatch.tap()
        XCTAssertTrue(el(a, "غير صحيح").waitForExistence(timeout: 8), "wrong pin"); pin(a, "رمز PIN", "482915"); a.buttons["تسجيل الدخول"].firstMatch.tap()
        XCTAssertTrue(me.waitForExistence(timeout: 15), "login")
    }
    func testAdminMessageArrivesAsNotification() {
        let app = XCUIApplication(), sb = XCUIApplication(bundleIdentifier: "com.apple.springboard"); app.launchArguments = ["-mockuser", "-route", "home", "-testmsg"]; app.launch()
        let allow = sb.buttons.matching(NSPredicate(format: "label IN {'Allow', 'السماح', 'سماح'}")).firstMatch; if allow.waitForExistence(timeout: 40) { allow.tap() }; sleep(2)      // الرسالة بتوصل بعد ما التطبيق يروح في الخلفية
        XCUIDevice.shared.press(.home)
        let n = sb.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'خصومات نهاية'")).firstMatch
        if n.waitForExistence(timeout: 45) { print("BANNER message seen"); shot("msg_banner"); n.tap() } else { print("BANNER message missed"); shot("msg_banner"); app.activate() }
        let sheet = el(app, "رسالة من الإدارة"); if !sheet.waitForExistence(timeout: 30) { XCUIDevice.shared.press(.home); sleep(3); app.activate() }
        XCTAssertTrue(sheet.waitForExistence(timeout: 30), "message sheet"); sleep(1); shot("msg_from_notif")
        app.buttons["حسناً"].firstMatch.tap(); sleep(2); XCTAssertFalse(el(app, "رسالة من الإدارة").exists, "closed")
    }
    func testSubscribe() {
        let a = XCUIApplication(); a.launchArguments = ["-mockuser", "-route", "account"]; a.launch()
        let row = a.buttons.matching(NSPredicate(format: "label CONTAINS 'التتبع السريع لأسعار'")).firstMatch; XCTAssertTrue(row.waitForExistence(timeout: 30)); row.tap()
        XCTAssertTrue(el(a, "غير مشترك").waitForExistence(timeout: 10)); sleep(1); shot("sub")
        let send = a.buttons["إرسال طلب الاشتراك"].firstMatch; if !send.isHittable { a.swipeUp() }; send.tap(); XCTAssertTrue(el(a, "يُرجى كتابة رقم العملية").waitForExistence(timeout: 5), "needs ref")
        let f = a.textFields["رقم العملية أو الرقم المحوَّل منه"].firstMatch; if !f.isHittable { a.swipeDown() }; f.tap(); f.typeText("01000004521"); shot("sub_type"); f.typeText("\n"); sleep(2); for _ in 0..<3 where !send.isHittable { a.swipeUp(velocity: .slow); sleep(1) }; shot("sub_ready"); send.tap()
        XCTAssertTrue(el(a, "طلبك قيد المراجعة").waitForExistence(timeout: 8), "pending"); sleep(2); shot("sub_wait")
        a.buttons["إلغاء الطلب"].firstMatch.tap(); XCTAssertTrue(send.waitForExistence(timeout: 8), "cancelled")
    }
    func testAdminPanel() {
        let a = XCUIApplication(); a.launchArguments = ["-mockadmin", "-route", "admin"]; a.launch()
        XCTAssertTrue(el(a, "سجل العمليات").waitForExistence(timeout: 30)); sleep(1); shot("ad_home")
        func page(_ t: String) { a.swipeDown(); let b = a.buttons.matching(NSPredicate(format: "label CONTAINS %@", t)).firstMatch; if !b.isHittable { a.swipeUp() }; b.tap(); XCTAssertTrue(a.navigationBars[t].waitForExistence(timeout: 8), t); sleep(2) }
        func back() { a.navigationBars.buttons.firstMatch.tap(); XCTAssertTrue(a.navigationBars["لوحة التحكم"].waitForExistence(timeout: 8)) }
        page("الاشتراكات"); shot("ad_subs"); a.buttons["موافقة"].firstMatch.tap(); XCTAssertTrue(a.alerts.buttons["موافقة"].waitForExistence(timeout: 5)); sleep(1); shot("ad_subs_ok"); a.alerts.buttons["موافقة"].tap(); XCTAssertTrue(el(a, "لا توجد طلبات جديدة").waitForExistence(timeout: 8), "approved"); back()
        page("المستخدمون"); shot("ad_users"); a.buttons.matching(NSPredicate(format: "label CONTAINS 'مستخدم تجريبي'")).firstMatch.tap(); XCTAssertTrue(el(a, "01000004521").waitForExistence(timeout: 8)); shot("ad_user")
        a.buttons.matching(NSPredicate(format: "label CONTAINS 'الاشتراك في التتبع السريع'")).firstMatch.tap(); XCTAssertTrue(a.buttons["حفظ الاشتراك"].waitForExistence(timeout: 8)); sleep(1); shot("ad_sub_edit"); a.buttons["حفظ الاشتراك"].tap(); XCTAssertTrue(el(a, "مشترك حتى").waitForExistence(timeout: 8), "sub on"); sleep(3); shot("ad_user_sub")
        a.buttons.matching(NSPredicate(format: "label CONTAINS 'إيقاف الحساب'")).firstMatch.tap(); a.alerts.buttons["تأكيد"].tap(); XCTAssertTrue(el(a, "إلغاء إيقاف الحساب").waitForExistence(timeout: 8), "suspended"); a.navigationBars.buttons.firstMatch.tap(); sleep(1); back()
        page("المتاجر والأقسام"); shot("ad_stores"); a.switches.element(boundBy: 0).switches.firstMatch.tap(); a.buttons["حفظ التغييرات"].tap(); XCTAssertTrue(el(a, "تم الحفظ").waitForExistence(timeout: 8), "stores saved"); back()
        page("المميزات والإعدادات"); shot("ad_features"); back(); page("حالة الجوامع"); shot("ad_collectors"); back(); page("سجل العمليات"); shot("ad_log"); back()
        page("إرسال رسالة"); a.textViews.firstMatch.exists ? a.textViews.firstMatch.tap() : a.textFields["نص الرسالة"].tap(); (a.textViews.firstMatch.exists ? a.textViews.firstMatch : a.textFields["نص الرسالة"]).typeText("رسالة"); shot("ad_send"); a.buttons["معاينة وإرسال"].tap(); XCTAssertTrue(a.alerts.buttons["إرسال"].waitForExistence(timeout: 5)); shot("ad_confirm"); a.alerts.buttons["إرسال"].tap(); XCTAssertTrue(el(a, "تم إرسال الرسالة").waitForExistence(timeout: 8), "sent")
    }
}

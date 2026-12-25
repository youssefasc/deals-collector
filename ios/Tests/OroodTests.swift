import XCTest
@testable import Orood

final class OroodTests: XCTestCase {
    struct F: Decodable { let t: String, p: Double, s: String, u: String }
    func testSizesMatchSite() throws {
        let d = try Data(contentsOf: XCTUnwrap(Bundle(for: Self.self).url(forResource: "fixture", withExtension: "json")))
        let all = try JSONDecoder().decode([F].self, from: d); var bad: [String] = []
        for f in all { let s = sizeOf(f.t)?.label ?? "", u = unitPrice(f.t, f.p) ?? ""; if s != f.s || u != f.u { bad.append("\(f.t) | \(f.s) ≠ \(s) | \(f.u) ≠ \(u)") } }
        print("SIZES", all.count, "bad", bad.count); bad.prefix(20).forEach { print("BAD", $0) }
        XCTAssertLessThanOrEqual(bad.count, 0)
    }
    func testLenientDecode() throws {
        let j = #"[{"id":"a:1","store":"a","title":"x","price":"12.5","list_price":25,"discount_pct":null,"best":{"id":"b:1","store":"b","title":"x","price":10,"discount_pct":20}},{"bad":1}]"#
        let r = try API.rows(Data(j.utf8)); XCTAssertEqual(r.count, 1); XCTAssertEqual(r[0].pct, 50); XCTAssertEqual(cheapTop(r).first?.id, "b:1")
        let back = try JSONDecoder().decode([Product].self, from: JSONEncoder().encode(r)); XCTAssertEqual(back.map(\.id), r.map(\.id)); XCTAssertEqual(back[0].listPrice, 25)
    }
    func testQueries() {
        var f = Filter(); f.store = "talabat"; f.sort = "pct"
        XCTAssertEqual(f.path(offset: 0, minDiscount: 0, live: ["a"]), "deals_feed?select=\(API.cols)&store=eq.talabat&order=discount_pct.desc.nullslast&limit=30&offset=0")
        XCTAssertNotNil(parseDate("2026-12-24T13:39:33.3591+00:00"))
    }
    @MainActor func testLiveServer() async throws {
        let app = AppState(); await app.refreshHome()
        XCTAssertGreaterThan(app.home?.total ?? 0, 100); XCTAssertGreaterThan(app.best.count, 5); XCTAssertGreaterThan(app.market.count, 50); XCTAssertGreaterThan(app.disc.count, 5); XCTAssertGreaterThan(app.checked.count, 3); XCTAssertGreaterThan(app.cmp.count, 100)
        for s in allSorts.map(\.0) { var f = Filter(); f.sort = s; let r = try await API.feed(f.path(offset: 0, minDiscount: 0, live: app.liveStores.map(\.id))); XCTAssertGreaterThan(r.count, 5, s) }
        var q = Filter(); q.q = "لبن جهينه"; q.sort = "rel"; let r = try await API.feed(q.path(offset: 0, minDiscount: 0, live: [])); XCTAssertGreaterThan(r.count, 3)
        let p = try await API.product(r[0].id); XCTAssertNotNil(p?.url); _ = try await API.history(r[0].id)
        let g = try await API.products(r.prefix(3).map(\.id)); XCTAssertEqual(g.count, 3)
    }
    func testHiddenDoesNotEndTheList() async throws {      // لو المدير خفى منتجات، القايمة تكمل عادي ومتقفش بدري
        var f = Filter(); f.sort = "pct"; let u = f.path(offset: 0, minDiscount: 0, live: []), a = try await API.page(u); XCTAssertEqual(a.n, Filter.page)
        Hide.set(ids: Set(a.rows.prefix(3).map(\.id)), stores: []); let b = try await API.page(u); Hide.set(ids: [], stores: []); print("SIZES hidden", b.rows.count, "of", b.n); XCTAssertEqual(b.n, Filter.page)
    }
    func testAccountHelpers() throws {
        XCTAssertEqual(Acc.phone("+20 101 234 5678"), "01012345678"); XCTAssertEqual(Acc.phone("٠١٠١٢٣٤٥٦٧٨"), "01012345678"); XCTAssertTrue(Acc.validPhone("01512345678")); XCTAssertFalse(Acc.validPhone("01312345678"))
        XCTAssertTrue(newer("1.10.0", than: "1.9.2")); XCTAssertFalse(newer("1.3.0", than: "1.3.0"))
        func p(_ i: String) throws -> Product { try JSONDecoder().decode(Product.self, from: Data(#"{"id":"\#(i)","store":"talabat","title":"x","price":5}"#.utf8)) }
        let a = Saved(favs: [try p("a"), try p("b")], muted: ["a"], bases: ["a": 5], list: [ListItem(p: try p("l"), qty: 2)]), b = Saved(favs: [try p("b"), try p("c")], muted: ["b", "c"], bases: ["c": 4], list: [ListItem(p: try p("l")), ListItem(p: try p("m"))])
        let j = Saved.join(a, b); XCTAssertEqual(j.favs.map(\.id), ["a", "b", "c"]); XCTAssertEqual(j.muted, ["a", "c"]); XCTAssertEqual(j.bases["c"], 4); XCTAssertEqual(j.list.map(\.qty), [2, 1])
        let back = try JSONDecoder().decode(Saved.self, from: JSONEncoder().encode(j)); XCTAssertEqual(back.favs.count, 3); XCTAssertEqual(try JSONDecoder().decode(Saved.self, from: Data("{}".utf8)).favs.count, 0)
        Hide.set(ids: ["a"], stores: ["noon"]); XCTAssertEqual(cheapTop(j.favs).map(\.id), ["b", "c"]); Hide.set(ids: [], stores: [])
    }
    func testRealAccountServer() async throws {      // السيرفر الحقيقي، من غير ما يعمل حساب
        let b = try await Acc.call("boot", [:]); XCTAssertEqual(b["ok"] as? Bool, true); XCTAssertNotNil(b["config"])
        let l = try await Acc.call("login", ["phone": "01000000000", "pin": "135792"]); XCTAssertEqual(l["e"] as? String, "bad")
        let a = try await Acc.call("admin", ["token": String(repeating: "0", count: 64), "act": "users", "a": [String: Any]()]); XCTAssertEqual(a["e"] as? String, "auth"); XCTAssertNil(a["rows"])
        let k = try await Acc.call("bot", ["key": "x", "act": "take"]); XCTAssertEqual(k["e"] as? String, "forbidden")
        let w = try await Acc.call("start", ["kind": "signup", "phone": "01000000000", "pin": "123456", "name": "تجربة"]); XCTAssertEqual(w["e"] as? String, "weak_pin")
    }
}

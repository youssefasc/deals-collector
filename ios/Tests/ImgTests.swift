import XCTest
import UIKit
@testable import Orood

final class ImgTests: XCTestCase {
    func testEveryStoreLoads() async throws {
        let l = try String(contentsOf: XCTUnwrap(Bundle(for: Self.self).url(forResource: "imgs", withExtension: "txt")), encoding: .utf8).split(separator: "\n").map(String.init)
        let t0 = Date()
        let r = await withTaskGroup(of: (String, Bool, Double, String).self) { g in
            for u in l { g.addTask { let t = Date(), i = await ImageStore.shared.load(u, 400); return (URL(string: u)!.host()!, i != nil, Date().timeIntervalSince(t), i.map { "\(Int($0.size.width))x\(Int($0.size.height))" } ?? "") } }
            return await g.reduce(into: []) { $0.append($1) }
        }
        for x in r { print("IMG", x.0, x.1 ? "ok" : "FAIL", String(format: "%.1fs", x.2), x.3) }
        print("IMG TOTAL", r.filter(\.1).count, "of", r.count, String(format: "%.1fs", Date().timeIntervalSince(t0)))
        XCTAssertEqual(r.filter { !$0.1 }.count, 0)
    }
    func testLiveFeedImages() async throws {   // أول ٣٠ عرض من كل متجر، من السيرفر الحقيقي
        for s in AppState.base.map(\.0) {
            var f = Filter(); f.store = s; f.sort = "pct"
            let rows = try await API.feed(f.path(offset: 0, minDiscount: 0, live: [])), t = Date()
            let ok = await withTaskGroup(of: Bool.self) { g in for p in rows { if let u = p.image { g.addTask { await ImageStore.shared.load(u, 400) != nil } } }; return await g.reduce(0) { $0 + ($1 ? 1 : 0) } }
            print("LIVE", s, ok, "of", rows.count, String(format: "%.1fs", Date().timeIntervalSince(t)))
            XCTAssertGreaterThanOrEqual(Double(ok), Double(rows.count) * 0.95, s)
        }
    }
    private func p(_ id: String, _ pr: Double, stock: Bool = true, store: String = "talabat", seen: Double = 1) throws -> Product {
        let d = ISO8601DateFormatter().string(from: .now - seen * 86400)
        return try JSONDecoder().decode(Product.self, from: Data(#"{"id":"\#(id)","store":"\#(store)","title":"x","price":\#(pr),"in_stock":\#(stock),"last_seen":"\#(d)"}"#.utf8))
    }
    private func k(_ n: [Note]) -> [String] { n.map { $0.kind.rawValue + ":" + $0.open } }
    func testDrops() throws {
        let favs = [try p("a", 100), try p("b", 50), try p("c", 30)]
        var (d, m) = FavWatch.diff(favs: favs, marks: [:], now: [try p("a", 90), try p("b", 50), try p("c", 20, stock: false)])
        XCTAssertEqual(k(d), ["drop:a"]); XCTAssertEqual(d[0].old, 100); XCTAssertEqual(d[0].head, "📉 السعر نزل 10 جنيه")
        (d, m) = FavWatch.diff(favs: favs, marks: m, now: [try p("a", 90), try p("b", 55), try p("c", 20)]); XCTAssertEqual(k(d), ["back:c"])     // السعر الثابت مبيتبعتش تاني، واللي رجع بيتبعت مرة
        XCTAssertTrue(d[0].sub.contains("وكان 30"))
        (d, m) = FavWatch.diff(favs: favs, marks: m, now: [try p("a", 89.75), try p("b", 50), try p("c", 20)]); XCTAssertEqual(k(d), ["drop:a", "drop:b"]); XCTAssertEqual(d[0].head, "📉 السعر نزل 0.25 جنيه")   // أي نزول، ولو ربع جنيه
        (d, m) = FavWatch.diff(favs: [favs[0]], marks: m, now: [try p("a", 0)]); XCTAssertTrue(d.isEmpty); XCTAssertEqual(m.count, 1)
        (d, m) = FavWatch.diff(favs: favs, marks: [:], now: [try p("a", 90), try p("b", 40)], muted: ["a"]); XCTAssertEqual(k(d), ["drop:b"]); XCTAssertEqual(m["a"]?.price, 90)
        let old = try JSONDecoder().decode([String: FavWatch.Mark].self, from: Data(#"{"a":{"price":90,"stock":true}}"#.utf8)); XCTAssertNil(old["a"]?.cheap)       // علامات النسخة القديمة بتتقرا
    }
    func testCheaperElsewhere() throws {
        let f = [try p("a", 100)], me = try p("a", 100)
        func g(_ pr: Double, stock: Bool = true, seen: Double = 1) throws -> [String: [Product]] { ["a": [me, try p("z", pr, stock: stock, store: "carrefour", seen: seen)]] }
        var (d, m) = FavWatch.diff(favs: f, marks: [:], now: [me], groups: try g(95)); XCTAssertTrue(d.isEmpty)          // أول مرة: ظاهر في الصفحة، من غير إشعار
        (d, m) = FavWatch.diff(favs: f, marks: m, now: [me], groups: try g(95)); XCTAssertTrue(d.isEmpty)
        (d, m) = FavWatch.diff(favs: f, marks: m, now: [me], groups: try g(92)); XCTAssertEqual(k(d), ["cheaper:z"]); XCTAssertEqual(d[0].head, "💡 أرخص في كارفور بـ 8 جنيه"); XCTAssertEqual(d[0].sub, "92 ج بدل 100 ج في طلبات مارت")
        let past = d
        (d, m) = FavWatch.diff(favs: f, marks: m, now: [me], groups: try g(92, stock: false)); XCTAssertTrue(d.isEmpty); XCTAssertEqual(m["a"]?.cheap, 0)
        var (e, _) = FavWatch.diff(favs: f, marks: m, now: [me], groups: try g(92), past: past); XCTAssertTrue(e.isEmpty)   // نفس الإشعار مبيتكررش
        (e, _) = FavWatch.diff(favs: f, marks: m, now: [me], groups: try g(80, seen: 9)); XCTAssertTrue(e.isEmpty)           // سعر قديم
        (e, _) = FavWatch.diff(favs: f, marks: m, now: [me], groups: try g(90), muted: ["a"]); XCTAssertTrue(e.isEmpty)
        (e, _) = FavWatch.diff(favs: f, marks: m, now: [me]); XCTAssertTrue(e.isEmpty)
    }
    func testShopSums() throws {
        let l = [ListItem(p: try p("a", 10), qty: 2), ListItem(p: try p("b", 30)), ListItem(p: try p("c", 5), qty: 1, done: true), ListItem(p: try p("d", 7, stock: false))]
        let o = ["a": [try p("a", 10), try p("a2", 8, store: "carrefour")], "b": [try p("b", 30), try p("b2", 33.5, store: "carrefour"), try p("b3", 1.5, stock: false, store: "noon_minutes")], "d": [try p("d", 7, stock: false)]]
        let r = shopSums(l, offers: o, stores: ["carrefour", "talabat", "noon_minutes"])
        XCTAssertEqual(r.sums.map(\.id), ["carrefour", "talabat"]); XCTAssertEqual(r.sums.map(\.total), [49.5, 50]); XCTAssertTrue(r.sums.allSatisfy(\.missing.isEmpty))
        XCTAssertEqual(r.split, 46); XCTAssertEqual(r.splitStores, ["carrefour", "talabat"]); XCTAssertEqual(r.none.map(\.id), ["d"])
        let q = shopSums([l[0], l[1]], offers: ["a": o["a"]!, "b": [try p("b", 30)]], stores: ["carrefour", "talabat"])
        XCTAssertEqual(q.sums.map(\.id), ["talabat", "carrefour"]); XCTAssertEqual(q.sums[1].missing.map(\.id), ["b"]); XCTAssertEqual(q.sums[1].total, 16)     // الكامل قبل الأرخص الناقص
    }
}

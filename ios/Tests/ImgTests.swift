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
        let f = [try p("a", 100), try p("b", 50)]
        var (d, m) = FavWatch.diff(favs: f, marks: [:], fam: ["a": [try p("a", 90)], "b": [try p("b", 50, stock: false)]])
        XCTAssertEqual(k(d), ["drop:a"]); XCTAssertEqual(d[0].old, 100); XCTAssertEqual(d[0].head, "📉 السعر نزل 10 جنيه في طلبات مارت"); XCTAssertEqual(d[0].sub, "بقى 90 ج بدل 100 ج")
        (d, m) = FavWatch.diff(favs: f, marks: m, fam: ["a": [try p("a", 90)], "b": [try p("b", 45)]]); XCTAssertEqual(k(d), ["back:b"]); XCTAssertTrue(d[0].sub.contains("وكان 50"))   // الثابت مبيتبعتش تاني، واللي رجع بيتبعت مرة
        (d, m) = FavWatch.diff(favs: f, marks: m, fam: ["a": [try p("a", 89.75)]]); XCTAssertEqual(k(d), ["drop:a"]); XCTAssertTrue(d[0].head.contains("0.25")); XCTAssertEqual(m["b"]?.stock, true)     // أي نزول، ولو ربع جنيه. واللي طلبه فشل حالته زي ما هي
        (d, m) = FavWatch.diff(favs: f, marks: m, fam: ["a": [try p("a", 80)], "b": [try p("b", 40)]], muted: ["a"]); XCTAssertEqual(k(d), ["drop:b"])
        let old = try JSONDecoder().decode([String: FavWatch.Mark].self, from: Data(#"{"a":{"price":90,"stock":true}}"#.utf8))
        (d, m) = FavWatch.diff(favs: [f[0]], marks: old, fam: ["a": [try p("a", 90), try p("z", 70, store: "carrefour")]]); XCTAssertTrue(d.isEmpty)       // التحديث من النسخة القديمة مبيبعتش إشعارات غلط
    }
    func testOneProductManyStores() throws {
        let f = [try p("n", 520, store: "noon_minutes")]
        func g(_ n: Double, _ b: Double, _ s: Double?, sStock: Bool = true) throws -> [String: [Product]] { ["n": [try p("n", n, store: "noon_minutes"), try p("b", b, store: "breadfast")] + (try s.map { [try p("s", $0, stock: sStock, store: "spinneys")] } ?? [])] }
        var (d, m) = FavWatch.diff(favs: f, marks: [:], fam: try g(520, 520, 470)); XCTAssertTrue(d.isEmpty)
        (d, m) = FavWatch.diff(favs: f, marks: m, fam: try g(520, 500, 470)); XCTAssertEqual(k(d), ["drop:b"]); XCTAssertEqual(d[0].sub, "بقى 500 ج بدل 520 ج · الأرخص سبينيس 470 ج")   // نزول في أي متجر
        (d, m) = FavWatch.diff(favs: f, marks: m, fam: try g(510, 490, 460)); XCTAssertEqual(k(d), ["drop:s"]); XCTAssertTrue(d[0].sub.hasSuffix("أرخص متجر"))                    // إشعار واحد للمنتج
        (d, m) = FavWatch.diff(favs: f, marks: m, fam: try g(510, 490, 460, sStock: false)); XCTAssertTrue(d.isEmpty); XCTAssertEqual(m["n"]?.low, 490)
        (d, m) = FavWatch.diff(favs: f, marks: m, fam: try g(510, 490, 460)); XCTAssertEqual(k(d), ["cheaper:s"]); XCTAssertEqual(d[0].head, "💡 أرخص في سبينيس بـ 30 جنيه"); XCTAssertEqual(d[0].sub, "460 ج بدل 490 ج في بريد فاست")
        let past = d
        (d, m) = FavWatch.diff(favs: f, marks: m, fam: try g(510, 490, 460, sStock: false)); (d, m) = FavWatch.diff(favs: f, marks: m, fam: try g(510, 490, 460), past: past); XCTAssertTrue(d.isEmpty)
        // التلاتة المتكررين بيبقوا سطر واحد
        let three = [try p("n", 520, store: "noon_minutes"), try p("b", 520, store: "breadfast"), try p("s", 470, store: "spinneys"), try p("q", 9)], fam = ["n": try g(520, 520, 470)["n"]!, "q": [try p("q", 9)]]
        let r = FavWatch.merge(three, fam: fam, muted: ["n", "q"]); XCTAssertEqual(r.favs.map(\.id), ["n", "q"]); XCTAssertEqual(r.favs[0].price, 470); XCTAssertEqual(r.muted, ["q"])
        XCTAssertEqual(FavWatch.base(three[0], fam["n"]!), 470); XCTAssertEqual(FavWatch.base(three[0], try g(500, 520, 470)["n"]!), 520)
    }
    @MainActor func testMolfixLive() async throws {      // المثال اللي صاحب التطبيق بعته، من السيرفر الحقيقي
        let r = try await API.products(["noon_minutes:Z4511A400F5CE1B36996EZ-1", "breadfast:42373819", "spinneys:461487", "breadfast:1018754", "breadfast:1018625"]); XCTAssertEqual(r.count, 5)
        let fam = await FavWatch.families(r.map(\.id), known: [:]); let f = try XCTUnwrap(fam)
        let m = FavWatch.merge(r, fam: f, muted: []); print("MERGED", r.count, "->", m.favs.count); XCTAssertEqual(m.favs.count, 3)
        let app = AppState(); for x in m.favs { let u = app.picture(x, f[x.id]), t = Date(), i = await ImageStore.shared.load(u ?? "", 400); print("LIVE PIC", x.id, u ?? "-", i != nil, String(format: "%.1fs", Date().timeIntervalSince(t))); XCTAssertNotNil(i) }
    }
    func testChangesOnly() throws {
        let t = parseDate("2026-12-25T00:32:10")!; XCTAssertEqual(FavWatch.window(t), "2026-12-25T00:15:00Z"); XCTAssertEqual(FavWatch.window(t), FavWatch.window(t + 120)); XCTAssertEqual(FavWatch.window(parseDate("2026-12-25T00:24:59")!), "2026-12-25T00:00:00Z")
        let k = [try p("a", 100), try p("b", 90, store: "spinneys"), try p("c", 80, store: "carrefour")]
        let r = FavWatch.apply(k, ["b": try p("b", 70, store: "x"), "c": try p("c", 0, stock: false)])
        XCTAssertEqual(r.map(\.price), [100, 70, 80]); XCTAssertEqual(r.map(\.inStock), [true, true, false]); XCTAssertEqual(r.map(\.store), ["talabat", "spinneys", "carrefour"])
    }
    /// من السيرفر الحقيقي: الفحص الكامل وبعده المتغير بس لازم يدوا نفس الأسعار
    func testChangesLive() async throws {
        let r = try await API.products(["noon_minutes:Z4511A400F5CE1B36996EZ-1", "breadfast:42373819", "spinneys:461487"]); for k in ["full", "chg", "chk"] { Disk.saveRaw(Data("null".utf8), k + "_fam") }
        Disk.save(r, "favs"); Disk.save([String: [Product]](), "fam"); let ids = r.map(\.id), a = try await XCTUnwrapAsync(await FavWatch.current(ids, "fam")); XCTAssertEqual(a.count, 3)
        Disk.saveRaw(Data("null".utf8), "chk_fam"); let t = Date.now, b = try await XCTUnwrapAsync(await FavWatch.current(ids, "fam")); print("LIVE CHANGES", String(format: "%.1fs", Date.now.timeIntervalSince(t)), "skew", Int(API.skew)); XCTAssertNotNil(Disk.load(Date.self, "chk_fam"))
        for i in ids { XCTAssertEqual(Set(a[i]!.map { "\($0.id) \($0.price)" }), Set(b[i]!.map { "\($0.id) \($0.price)" })) }
        Disk.save([Product](), "favs"); Disk.save([String: [Product]](), "fam")
    }
    private func XCTUnwrapAsync<T>(_ v: T?) throws -> T { try XCTUnwrap(v) }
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

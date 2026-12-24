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
    func testDrops() throws {
        func p(_ id: String, _ pr: Double, stock: Bool = true) throws -> Product { try JSONDecoder().decode(Product.self, from: Data(#"{"id":"\#(id)","store":"a","title":"x","price":\#(pr),"in_stock":\#(stock)}"#.utf8)) }
        let favs = [try p("a", 100), try p("b", 50), try p("c", 30)]
        var (d, m) = FavWatch.diff(favs: favs, marks: [:], now: [try p("a", 90), try p("b", 50), try p("c", 20, stock: false)])
        XCTAssertEqual(d.map(\.0.id), ["a"]); XCTAssertEqual(d[0].1, 100)
        (d, m) = FavWatch.diff(favs: favs, marks: m, now: [try p("a", 90), try p("b", 55), try p("c", 20)]); XCTAssertEqual(d.map(\.0.id), ["c"])     // نفس السعر مبيتبعتش تاني، واللي رجع متوفر بأقل يتبعت
        (d, m) = FavWatch.diff(favs: favs, marks: m, now: [try p("a", 89.8), try p("b", 50)]); XCTAssertEqual(d.map(\.0.id), ["b"])
        (d, m) = FavWatch.diff(favs: [favs[0]], marks: m, now: [try p("a", 0)]); XCTAssertTrue(d.isEmpty); XCTAssertEqual(m.count, 1)
        (d, m) = FavWatch.diff(favs: favs, marks: [:], now: [try p("a", 90), try p("b", 40)], muted: ["a"]); XCTAssertEqual(d.map(\.0.id), ["b"]); XCTAssertEqual(m["a"]?.price, 90)   // جرس مقفول = مفيش إشعار
    }
}

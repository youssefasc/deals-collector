import XCTest
import UIKit
@testable import Orood

final class ImgTests: XCTestCase {
    func testImages() async throws {
        let l = try String(contentsOf: XCTUnwrap(Bundle(for: Self.self).url(forResource: "imgs", withExtension: "txt")), encoding: .utf8).split(separator: "\n").map(String.init)
        for mode in ["wsrv", "direct"] {
            let s = URLSession(configuration: .ephemeral)
            await withTaskGroup(of: String.self) { g in
                for u in l { g.addTask {
                    let t = Date(), x = mode == "wsrv" ? thumb(u)! : u
                    do { let (d, r) = try await s.data(from: URL(string: x)!); let i = UIImage(data: d); let p = await i?.byPreparingForDisplay()
                        return "IMG \(mode) \(URL(string: u)!.host()!) \((r as? HTTPURLResponse)?.statusCode ?? 0) \(d.count) \(r.mimeType ?? "") \(i.map { "\(Int($0.size.width))x\(Int($0.size.height))" } ?? "NODECODE") prep=\(p != nil) \(String(format: "%.1f", Date().timeIntervalSince(t)))s \(i == nil ? String(decoding: d.prefix(120), as: UTF8.self) : "")"
                    } catch { return "IMG \(mode) \(URL(string: u)!.host()!) ERR \(error.localizedDescription) \(String(format: "%.1f", Date().timeIntervalSince(t)))s" }
                } }
                for await r in g { print(r) }
            }
        }
    }
}

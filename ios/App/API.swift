import Foundation

// نفس سيرفر الموقع ونفس الطلبات بالظبط — التطبيق مبيغيرش أي حاجة عنده
enum API {
    static let base = "https://orood-eg.vercel.app"
    static let sb = "https://unwzvhdwxmlmknvgvrhp.supabase.co/rest/v1/"
    // مفتاح القراية العام (نفس اللي ظاهر في صفحة الموقع لأي زائر)
    static let key = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InVud3p2aGR3eG1sbWtudmd2cmhwIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTUwMjQ5MzUsImV4cCI6MjExMDYwMDkzNX0.g_500nSaAP5lF6N69ofsvozust1BpzbBU7kZXtooAyM"
    static let cols = "id,store,title,image,price,list_price,prev_price,discount_pct,drop_pct,low_price,score,fake_discount,last_change"

    static let session: URLSession = { let c = URLSessionConfiguration.default; c.timeoutIntervalForRequest = 20; c.waitsForConnectivity = false; return URLSession(configuration: c) }()
    private static let safe = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_.!~*'()")
    static func enc(_ s: String) -> String { s.addingPercentEncoding(withAllowedCharacters: safe) ?? s }

    static func get(_ s: String, headers: [String: String] = [:]) async throws -> Data {
        guard let u = URL(string: s) else { throw URLError(.badURL) }
        var r = URLRequest(url: u); headers.forEach { r.setValue($1, forHTTPHeaderField: $0) }
        let (d, resp) = try await session.data(for: r)
        guard let h = resp as? HTTPURLResponse, 200..<300 ~= h.statusCode else { throw URLError(.badServerResponse) }
        if headers["apikey"] != nil, let t = h.value(forHTTPHeaderField: "Date").flatMap(clock.date(from:)) { skew = t.timeIntervalSinceNow }
        return d
    }
    /// فرق ساعة السيرفر عن ساعة الموبايل (ساعة الموبايل ممكن تبقى غلط)
    nonisolated(unsafe) static var skew: TimeInterval = 0
    private static let clock: DateFormatter = { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "GMT"); f.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"; return f }()
    static func site(_ path: String) async throws -> Data { try await get(base + path) }
    static func rows(_ d: Data) throws -> [Product] { try JSONDecoder().decode([Lossy<Product>].self, from: d).compactMap(\.v).filter(Hide.ok) }

    /// path بصيغة الموقع: deals_feed?... أو products?... أو search?...
    static func feed(_ path: String) async throws -> [Product] { try await page(path).rows }
    /// n = عدد اللي السيرفر بعته قبل ما نشيل المنتجات المخفية، عشان القايمة متقفش بدري لو المدير خفى حاجة
    static func page(_ path: String) async throws -> (rows: [Product], n: Int) {
        let all = try JSONDecoder().decode([Lossy<Product>].self, from: await site(path.hasPrefix("search?") ? "/api/" + path : "/api/feed?p=" + enc(path)))
        return (all.compactMap(\.v).filter(Hide.ok), all.count)
    }
    static func direct(_ path: String) async throws -> Data { try await get(sb + path, headers: ["apikey": key, "Authorization": "Bearer " + key]) }

    static func product(_ id: String) async throws -> Product? { try rows(await direct("products?id=eq.\(enc(id))&select=*")).first }
    static func products(_ ids: [String]) async throws -> [Product] {
        guard !ids.isEmpty else { return [] }
        return try rows(await direct("products?id=in.(\(ids.map { "%22" + enc($0) + "%22" }.joined(separator: ",")))&select=*"))
    }
    static func history(_ id: String) async throws -> [PricePoint] {
        try JSONDecoder().decode([Lossy<PricePoint>].self, from: await direct("price_history?product_id=eq.\(enc(id))&select=price,at&order=at.asc&limit=500")).compactMap(\.v)
    }
    static func compare(_ id: String) async throws -> [Product] { try rows(await site("/api/cmp?id=" + enc(id))) }

    struct Live: Decodable { let ok: Bool, found: Bool?, in_stock: Bool?, price: Double?, list: Double? }
    static func live(_ id: String) async -> Live? { guard let d = try? await site("/api/live?id=" + enc(id)) else { return nil }; return try? JSONDecoder().decode(Live.self, from: d) }
}

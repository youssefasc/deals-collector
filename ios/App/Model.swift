import Foundation

// السيرفر ساعات بيبعت الرقم كرقم وساعات كنص — بنقبل الاتنين
extension KeyedDecodingContainer {
    func num(_ k: Key) -> Double? {
        if let d = try? decode(Double.self, forKey: k) { return d }
        if let s = try? decode(String.self, forKey: k) { return Double(s) }
        return nil
    }
    func str(_ k: Key) -> String? { try? decode(String.self, forKey: k) }
    func bool(_ k: Key) -> Bool? { try? decode(Bool.self, forKey: k) }
}

struct Product: Codable, Identifiable, Hashable {
    var id: String, store: String, title: String
    var image: String?, url: String?, category: String?
    var price: Double
    var listPrice, prevPrice, lowPrice, highPrice, discountPct, dropPct, score: Double?
    var fake: Bool, inStock: Bool
    var lastChange, firstSeen, lastSeen: String?
    var best: [Product] = []

    enum CodingKeys: String, CodingKey {
        case id, store, title, image, url, category, price, score, best
        case listPrice = "list_price", prevPrice = "prev_price", lowPrice = "low_price", highPrice = "high_price"
        case discountPct = "discount_pct", dropPct = "drop_pct", fake = "fake_discount", inStock = "in_stock"
        case lastChange = "last_change", firstSeen = "first_seen", lastSeen = "last_seen"
    }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        store = c.str(.store) ?? ""; title = c.str(.title) ?? ""; image = c.str(.image); url = c.str(.url); category = c.str(.category)
        price = c.num(.price) ?? 0
        listPrice = c.num(.listPrice); prevPrice = c.num(.prevPrice); lowPrice = c.num(.lowPrice); highPrice = c.num(.highPrice)
        discountPct = c.num(.discountPct); dropPct = c.num(.dropPct); score = c.num(.score)
        fake = c.bool(.fake) ?? false; inStock = c.bool(.inStock) ?? true
        lastChange = c.str(.lastChange); firstSeen = c.str(.firstSeen); lastSeen = c.str(.lastSeen)
        if let b = try? c.decode(Product.self, forKey: .best) { best = [b] } else if let b = try? c.decode([Product].self, forKey: .best) { best = b }
    }
    func encode(to e: Encoder) throws {
        var c = e.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id); try c.encode(store, forKey: .store); try c.encode(title, forKey: .title); try c.encode(price, forKey: .price)
        try c.encodeIfPresent(image, forKey: .image); try c.encodeIfPresent(url, forKey: .url); try c.encodeIfPresent(category, forKey: .category)
        try c.encodeIfPresent(listPrice, forKey: .listPrice); try c.encodeIfPresent(prevPrice, forKey: .prevPrice)
        try c.encodeIfPresent(lowPrice, forKey: .lowPrice); try c.encodeIfPresent(highPrice, forKey: .highPrice)
        try c.encodeIfPresent(discountPct, forKey: .discountPct); try c.encodeIfPresent(dropPct, forKey: .dropPct); try c.encodeIfPresent(score, forKey: .score)
        try c.encode(fake, forKey: .fake); try c.encode(inStock, forKey: .inStock)
        try c.encodeIfPresent(lastChange, forKey: .lastChange); try c.encodeIfPresent(firstSeen, forKey: .firstSeen); try c.encodeIfPresent(lastSeen, forKey: .lastSeen)
    }

    // نفس حسبة كارت الموقع
    var was: Double {
        if let l = listPrice, l > price { return l }
        if (dropPct ?? 0) > 0, let p = prevPrice, p > price { return p }
        return 0
    }
    var pct: Int {
        if let d = discountPct, d > 0 { return Int(d.rounded()) }
        return was > 0 ? Int(((1 - price / was) * 100).rounded()) : 0
    }
}

struct Lossy<T: Decodable>: Decodable { let v: T?; init(from d: Decoder) throws { v = try? T(from: d) } }
struct PricePoint: Decodable, Hashable {
    let price: Double, at: Date
    enum K: String, CodingKey { case price, at }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: K.self)
        guard let p = c.num(.price), let t = parseDate(c.str(.at)) else { throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "point")) }
        price = p; at = t
    }
}

private let isoFmt: DateFormatter = { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "UTC"); f.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"; return f }()
func parseDate(_ s: String?) -> Date? { guard let s, s.count >= 19 else { return nil }; return isoFmt.date(from: s.prefix(19).replacingOccurrences(of: " ", with: "T")) }

private let numFmt: NumberFormatter = { let f = NumberFormatter(); f.locale = Locale(identifier: "en_US"); f.numberStyle = .decimal; f.maximumFractionDigits = 0; f.roundingMode = .halfUp; return f }()
func fmt(_ n: Double?) -> String { n.flatMap { numFmt.string(from: NSNumber(value: $0)) } ?? "" }
/// اللي المدير خفاه من لوحة التطبيق
enum Hide {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var ids = Set<String>(), stores = Set<String>()
    static func set(ids i: Set<String>, stores s: Set<String>) { lock.withLock { ids = i; stores = s } }
    static func ok(_ p: Product) -> Bool { lock.withLock { !ids.contains(p.id) && !stores.contains(p.store) } }
}
let appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.3.0"
func newer(_ a: String, than b: String) -> Bool { a.compare(b, options: .numeric) == .orderedDescending }
/// زي fmt بس بيبين القروش لو موجودة (عشان نزول نص جنيه ميتكتبش صفر)
func money(_ n: Double) -> String { abs(n - n.rounded()) < 0.005 ? fmt(n) : String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), n) }
/// متوفر فعلاً: المتجر قايل موجود، وشفناه من أقل من ٦ أيام
func stocked(_ p: Product) -> Bool { p.inStock && p.price >= 1 && (parseDate(p.lastSeen).map { Date().timeIntervalSince($0) < 6 * 86400 } ?? true) }
func ago(_ d: Date?) -> String {
    guard let d else { return "" }
    let s = Date().timeIntervalSince(d)
    if s < 60 { return "دلوقتي" }
    if s < 3600 { return "من \(Int(s / 60)) د" }
    if s < 86400 { return "من \(Int(s / 3600)) س" }
    return "من \(Int(s / 86400)) يوم"
}

// الأرخص هو الأساسي: لو نفس المنتج أرخص في متجر تاني بيظهر مكانه، ومن غير تكرار
func cheapTop(_ rows: [Product], ok: ((Product) -> Bool)? = nil, shown: inout Set<String>) -> [Product] {
    var out: [Product] = []
    for p in rows {
        let b = p.best.first ?? p
        if b.price < 1 || !Hide.ok(b) { continue }   // سعر أقل من جنيه = غلطة في المتجر
        if !p.best.isEmpty, let ok, !ok(b) { continue }
        if shown.insert(b.id).inserted { out.append(b) }
    }
    return out
}
func cheapTop(_ rows: [Product], ok: ((Product) -> Bool)? = nil) -> [Product] { var s = Set<String>(); return cheapTop(rows, ok: ok, shown: &s) }
let okDisc: (Product) -> Bool = { ($0.discountPct ?? 0) > 0 }
let okDrop: (Product) -> Bool = { ($0.dropPct ?? 0) > 0 }
let okLow: (Product) -> Bool = { p in guard let l = p.lowPrice, let h = p.highPrice else { return false }; return p.price <= l && h > p.price }

struct Cat: Identifiable, Hashable { let id: String, icon: String, name: String }
let allCats: [Cat] = [("", "🛍️", "الكل"), ("dairy", "🥛", "ألبان وبيض وجبن"), ("meat", "🍗", "لحوم وفراخ وسمك"), ("fresh", "🥬", "خضار وفاكهة"), ("pantry", "🍚", "بقالة وزيوت ورز"), ("bakery", "🍞", "مخبوزات وفطار"), ("drinks", "🥤", "مشروبات وقهوة وشاي"), ("snacks", "🍫", "سناكس وحلويات"), ("frozen", "🧊", "مجمدات وآيس كريم"), ("cleaning", "🧽", "منظفات ومستلزمات البيت"), ("personal", "🧴", "عناية شخصية وتجميل"), ("baby", "🍼", "أطفال"), ("pets", "🐾", "حيوانات أليفة"), ("other", "📦", "أخرى")].map { Cat(id: $0.0, icon: $0.1, name: $0.2) }
let allSorts: [(String, String)] = [("new", "الأحدث"), ("score", "الأكثر تميزاً"), ("pct", "الأعلى خصماً"), ("drop", "الأكبر انخفاضاً في السعر"), ("low", "أقل سعر مسجّل"), ("cheap", "السعر: من الأقل للأعلى"), ("exp", "السعر: من الأعلى للأقل")]
let allPcts: [(Int, String)] = [(0, "أي خصم"), (20, "+20%"), (40, "+40%"), (60, "+60%"), (80, "+80%")]
let allSince: [(Int, String)] = [(0, "أي وقت"), (1, "آخر ساعة"), (24, "آخر 24 ساعة"), (168, "آخر أسبوع")]

struct Store: Identifiable, Hashable { let id: String, name: String, domain: String, logo: String? ; let on: Bool }

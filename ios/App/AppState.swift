import SwiftUI

struct Home: Decodable {
    var hot, drops, fresh: [Lossy<Product>]?
    var counts, all_counts: [String: Double]?
    var total, all_total, drops_24h: Double?
    var lastseen: [String: String]?
}
enum TabID: String, Hashable { case home, deals, cats, stores, favs }
enum Route: Hashable { case superMarket, product(Product), productID(String) }

@MainActor @Observable final class AppState {
    var tab: TabID = .home
    var paths: [TabID: [Route]] = [:]
    var filter = Filter()
    var home: Home?
    var best: [Product] = []
    var lowest: [Product] = []
    var disc: [Product] = []
    var market: [Product] = []
    var checked: [String: Date] = [:]
    var config: [String: Any] = [:]
    var cmp: [String: (Int, Double, String)] = [:]
    var groups: [String: [Product]] = [:]
    @ObservationIgnored private var asked: Set<String> = []
    var favs: [Product] = []
    var muted: Set<String> = []       // منتجات في منتجاتي صاحبها قافل إشعارها
    var fam: [String: [Product]] = [:]      // كل منتج في منتجاتي بأسعاره في كل المتاجر
    var bases: [String: Double] = [:]       // أرخص سعر وقت الإضافة
    var notes: [Note] = []            // سجل الإشعارات
    var list: [ListItem] = []         // قايمة مشتريات السوبر ماركت
    var offers: [String: [Product]] = [:]   // منتجات القايمة بأسعارها في كل متجر
    var mine: MyTab = .items
    var showList = false
    var failed = false
    var toast: String?

    static let base: [(String, String, String)] = [("carrefour", "كارفور", "carrefouregypt.com"), ("talabat", "طلبات مارت", "talabat.com"), ("noon_minutes", "نون مينتس", "noon.com"), ("spinneys", "سبينيس", "spinneys-egypt.com"), ("hyperone", "هايبر وان", "hyperone.com.eg"), ("breadfast", "بريد فاست", "breadfast.com")]
    static let hidden: Set<String> = ["amazon", "amazon_resale", "amazon_now"]
    static let colors: [String: (UInt, UInt)] = ["breadfast": (0xf6ecf6, 0x7a1f7a), "talabat": (0xfff0e8, 0xc8460a), "carrefour": (0xebf1fb, 0x1f4fa8), "hyperone": (0xeef1fb, 0x0d3aa9), "spinneys": (0xecf6ef, 0x2e7d4f), "noon_minutes": (0xfffbe0, 0x8a7300)]

    init() {
        favs = Disk.load([Product].self, "favs") ?? []
        muted = Disk.load(Set<String>.self, "muted") ?? []
        fam = Disk.load([String: [Product]].self, "fam") ?? [:]
        bases = Disk.load([String: Double].self, "bases") ?? [:]
        notes = Disk.load([Note].self, "notes") ?? []
        list = Disk.load([ListItem].self, "list") ?? []
        offers = Disk.load([String: [Product]].self, "offers") ?? [:]
        if let d = Disk.raw("home") { apply(d) }
        if let d = Disk.raw("sections") { applySections(d) }
        if let d = Disk.raw("cmp") { applyCmp(d) }
    }

    // MARK: المتاجر (الإعدادات من لوحة تحكم الموقع بتمشي على التطبيق كمان)
    private var storeCfg: [String: [String: Any]] { config["stores"] as? [String: [String: Any]] ?? [:] }
    var stores: [Store] {
        let o = storeCfg
        let extra = o.keys.filter { k in !Self.base.contains { $0.0 == k } }.sorted().map { ($0, o[$0]?["name"] as? String ?? $0, o[$0]?["domain"] as? String ?? "") }
        return (Self.base + extra).compactMap { k, n, d in
            let c = o[k]; if Self.hidden.contains(k) || (c?["hidden"] as? Bool ?? false) { return nil }
            let known = Self.base.contains { $0.0 == k }
            return Store(id: k, name: c?["name"] as? String ?? n, domain: d, logo: c?["logo"] as? String, on: c?["on"] as? Bool ?? known)
        }
    }
    var liveStores: [Store] { stores.filter(\.on) }
    func store(_ k: String) -> Store { stores.first { $0.id == k } ?? Store(id: k, name: "المتجر", domain: "", logo: nil, on: true) }
    func logoURL(_ s: Store) -> String { s.logo ?? "https://www.google.com/s2/favicons?domain=\(s.domain)&sz=128" }
    func bg(_ k: String) -> Color { Color(hex: Self.colors[k]?.0 ?? 0xf3f4f6) }
    func fg(_ k: String) -> Color { Color(hex: Self.colors[k]?.1 ?? 0x4b5563) }
    var minDiscount: Int { (config["min_discount"] as? NSNumber)?.intValue ?? 10 }
    var defaultSort: String { config["default_sort"] as? String ?? "new" }
    var channel: URL { URL(string: config["channel_url"] as? String ?? "") ?? URL(string: "https://t.me/offer_egypt")! }
    var bot: URL { URL(string: config["bot_url"] as? String ?? "") ?? URL(string: "https://t.me/AmazonEGOffersBot")! }
    var announcement: String? { guard let a = config["announcement"] as? [String: Any], a["on"] as? Bool == true else { return nil }; return a["text"] as? String }
    var maintenance: String? { guard let m = config["maintenance"] as? [String: Any], m["on"] as? Bool == true else { return nil }; return m["text"] as? String ?? "التطبيق تحت الصيانة — راجعين قريب جداً" }
    var cats: [Cat] { let h = config["hidden_cats"] as? [String] ?? []; return allCats.filter { !h.contains($0.id) } }

    // MARK: التحميل
    private func apply(_ d: Data) {
        if let h = try? JSONDecoder().decode(Home.self, from: d) { home = h }
        if let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any], let c = j["config"] as? [String: Any] { config.merge(c) { $1 } }
    }
    private func applySections(_ d: Data) {
        struct S: Decodable { struct V: Decodable { let best, lowest: [Lossy<Product>]? }; let v: V? }
        guard let v = (try? JSONDecoder().decode([S].self, from: d))?.first?.v else { return }
        func fix(_ r: [Lossy<Product>]?, _ ok: @escaping (Product) -> Bool) -> [Product] {
            cheapTop((r ?? []).compactMap(\.v), ok: ok).map { p in var p = p; if p.listPrice == nil { p.listPrice = p.highPrice }; return p }
        }
        let b = fix(v.best, okDisc), l = fix(v.lowest, okLow)
        if !b.isEmpty { best = b }; if !l.isEmpty { lowest = l }
    }
    private func applyCmp(_ d: Data) {
        guard let v = (try? JSONSerialization.jsonObject(with: d) as? [[String: Any]])?.first?["v"] as? [String: [Any]] else { return }
        cmp = v.compactMapValues { a in guard a.count >= 3, let n = a[0] as? NSNumber, let m = a[1] as? NSNumber, let s = a[2] as? String else { return nil }; return (n.intValue, m.doubleValue, s) }
    }
    func refreshHome() async {
        async let h = API.site("/api/home"), s = API.site("/api/sections")
        async let m: () = loadMarket(), k: () = loadChecked(), c: () = loadConfig()
        if let d = try? await h { apply(d); Disk.saveRaw(d, "home"); failed = false } else if home == nil { failed = true }
        if let d = try? await s { applySections(d); Disk.saveRaw(d, "sections") }
        _ = await (m, k, c)
        let ids = liveStores.map(\.id)
        Disk.save(ids, "live")
        if let r = try? await API.feed("deals_feed?select=\(API.cols)&image=not.is.null&fake_discount=is.false&discount_pct=gte.10&order=discount_pct.desc&limit=20&store=in.(\(ids.joined(separator: ",")))"), !r.isEmpty {
            disc = cheapTop(r, ok: okDisc).sorted { ($0.discountPct ?? 0) > ($1.discountPct ?? 0) }
        }
        if cmp.isEmpty || Date().timeIntervalSince(cmpAt) > 600, let d = try? await API.site("/api/cmp") { applyCmp(d); cmpAt = .now; Disk.saveRaw(d, "cmp") }
    }
    @ObservationIgnored private var cmpAt = Date.distantPast
    func loadMarket() async {
        struct S: Decodable { let v: [Lossy<Product>]? }
        if let d = try? await API.site("/api/super"), let v = (try? JSONDecoder().decode([S].self, from: d))?.first?.v { market = v.compactMap(\.v) }
    }
    func loadChecked() async {
        struct C: Decodable { let store: String, at: String }
        if let d = try? await API.site("/api/live?checked=1"), let r = try? JSONDecoder().decode([C].self, from: d) { checked = Dictionary(r.compactMap { c in parseDate(c.at).map { (c.store, $0) } }, uniquingKeysWith: { $1 }) }
    }
    private func loadConfig() async {
        if let d = try? await API.direct("site_config?select=key,value"), let r = try? JSONSerialization.jsonObject(with: d) as? [[String: Any]] {
            for x in r { if let k = x["key"] as? String, let v = x["value"] { config[k] = v } }
        }
    }

    // MARK: مقارنة الأسعار على الكارت
    func available(_ x: Product) -> Bool { x.inStock && x.price > 0 && Date().timeIntervalSince(parseDate(x.lastSeen) ?? .distantPast) < 6 * 86400 }
    func loadGroup(_ id: String) async {
        guard cmp[id] != nil, groups[id] == nil, asked.insert(id).inserted else { return }
        if let r = try? await API.compare(id) { groups[id] = r } else { asked.remove(id) }
    }
    func others(_ p: Product) -> [Product] {
        let live = Set(liveStores.map(\.id))
        return (groups[p.id] ?? []).filter { $0.store != p.store && live.contains($0.store) && available($0) }.sorted { $0.price < $1.price }
    }

    // MARK: منتجاتي (محفوظة على الموبايل وبتفضل بعد أي تحديث — نفس ملف المفضلة القديمة)
    /// المنتج الواحد سطر واحد: لو مضاف من متجر، نفس المنتج في باقي المتاجر بيعتبر مضاف برضو
    func fav(_ id: String) -> Product? { favs.first { $0.id == id } ?? favs.first { f in fam[f.id]?.contains { $0.id == id } ?? false } }
    func isFav(_ id: String) -> Bool { fav(id) != nil }
    func toggleFav(_ p: Product) {
        if let f = fav(p.id) {
            favs.removeAll { $0.id == f.id }; muted.remove(f.id); fam[f.id] = nil; bases[f.id] = nil; saveFavs(); say("اتشال من منتجاتي")
        } else {
            var q = p; q.best = []; favs.insert(q, at: 0); if let g = groups[p.id], !g.isEmpty { fam[p.id] = g }; saveFavs(); say("اتضاف لمنتجاتي ✓ هنبلغك لو سعره نزل")
            Task { await loadFam([p.id]) }
            Task { if await FavWatch.status() == .notDetermined { _ = await FavWatch.ask() } }
        }
    }
    func saveFavs() { Disk.save(favs, "favs"); Disk.save(muted, "muted"); Disk.save(fam, "fam"); Disk.save(bases, "bases") }
    /// بيجيب الأسعار دلوقتي في كل المتاجر، وبيلم المتكرر في سطر واحد
    func loadFam(_ only: [String]? = nil) async {
        let ids = only ?? favs.map(\.id); guard !ids.isEmpty, let new = await FavWatch.families(ids, known: fam) else { return }
        for (k, v) in new where favs.contains(where: { $0.id == k }) { fam[k] = v }
        let had = favs.count, r = FavWatch.merge(favs, fam: fam, muted: muted)
        favs = r.favs; muted = r.muted
        let keep = Set(favs.map(\.id)); fam = fam.filter { keep.contains($0.key) }; bases = bases.filter { keep.contains($0.key) }
        for f in favs where bases[f.id] == nil { if let g = fam[f.id] { bases[f.id] = FavWatch.base(f, g) } }
        saveFavs()
        if only != nil, favs.count < had { say("المنتج ده موجود في منتجاتي بكل متاجره ✓") }
    }
    /// أرخص متجر متوفر فيه المنتج
    func best(_ f: Product) -> Product? { (fam[f.id] ?? []).filter(stocked).min { ($0.price, $0.store) < ($1.price, $1.store) } }
    /// صور بريدفاست الأصلية بتوصل لـ١٣ ميجا ومفيش منها نسخة صغيرة: لو نفس المنتج في متجر تاني بناخد صورته
    func picture(_ p: Product, _ g: [Product]? = nil) -> String? {
        guard p.store == "breadfast" || p.image == nil else { return p.image }
        let r = g ?? groups[p.id] ?? fam[p.id] ?? offers[p.id] ?? []
        for s in ["hyperone", "spinneys", "carrefour", "talabat", "noon_minutes"] { if let u = r.first(where: { $0.store == s && ($0.image ?? "").hasPrefix("http") })?.image { return u } }
        return p.image
    }
    var unread: Int { notes.count { !$0.read } }
    func loadNotes() { notes = Disk.load([Note].self, "notes") ?? [] }
    func readNotes() { guard unread > 0 else { return }; loadNotes(); for i in notes.indices { notes[i].read = true }; Disk.save(notes, "notes") }
    func clearNotes() { notes = []; Disk.save(notes, "notes") }

    /// جرس الإشعار بتاع المنتج ده لوحده — ملوش علاقة بوجوده في منتجاتي
    func toggleAlert(_ id: String) {
        let on = muted.contains(id)
        if on { muted.remove(id) } else { muted.insert(id) }
        Disk.save(muted, "muted")
        guard on else { say("🔕 مش هيوصلك إشعار للمنتج ده"); return }
        Task {
            var s = await FavWatch.status()
            if s == .notDetermined { _ = await FavWatch.ask(); s = await FavWatch.status() }
            say(s == .denied ? "افتح إشعارات التطبيق من الإعدادات الأول" : "🔔 هيوصلك إشعار لو سعره نزل")
        }
    }
    func say(_ t: String) { toast = t; Task { try? await Task.sleep(for: .seconds(2)); if toast == t { toast = nil } } }

    // MARK: التنقل
    func openDeals(_ make: (inout Filter) -> Void) {
        var f = Filter(); f.sort = defaultSort; make(&f)
        if !f.q.isEmpty && f.sort == defaultSort { f.sort = "rel" }
        filter = f; paths[.deals] = []; tab = .deals
    }
    func path(_ t: TabID) -> Binding<[Route]> { Binding { self.paths[t] ?? [] } set: { self.paths[t] = $0 } }
}

enum Disk {
    private static let dir: URL = { let u = URL.applicationSupportDirectory; try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true); return u }()
    static func raw(_ k: String) -> Data? { try? Data(contentsOf: dir.appending(path: k + ".json")) }
    static func saveRaw(_ d: Data, _ k: String) { try? d.write(to: dir.appending(path: k + ".json"), options: .atomic) }
    static func load<T: Decodable>(_ t: T.Type, _ k: String) -> T? { raw(k).flatMap { try? JSONDecoder().decode(t, from: $0) } }
    static func save<T: Encodable>(_ v: T, _ k: String) { if let d = try? JSONEncoder().encode(v) { saveRaw(d, k) } }
}

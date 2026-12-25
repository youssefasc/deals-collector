import SwiftUI
import BackgroundTasks
import UserNotifications

/// إشعار واحد — بيتبعت وبيتحفظ في السجل
struct Note: Codable, Identifiable, Hashable {
    enum Kind: String, Codable { case drop, back, cheaper }
    var id = UUID().uuidString
    var kind: Kind
    var src: String             // المنتج اللي في منتجاتي
    var open: String            // المنتج اللي بيتفتح (في «أرخص» بيبقى منتج المتجر التاني)
    var title: String, image: String?, store: String, from: String
    var price: Double, old: Double
    var low: String? = nil, lowPrice: Double? = nil     // أرخص متجر دلوقتي
    var at = Date.now, read = false

    static func shop(_ k: String) -> String { AppState.base.first { $0.0 == k }?.1 ?? "متجر تاني" }
    var head: String {
        switch kind {
        case .drop: "📉 السعر نزل \(money(old - price)) جنيه في \(Self.shop(store))"
        case .back: "📦 رجع متوفر في \(Self.shop(store))"
        case .cheaper: "💡 أرخص في \(Self.shop(store)) بـ \(money(old - price)) جنيه"
        }
    }
    var sub: String {
        switch kind {
        case .drop: "بقى \(money(price)) ج بدل \(money(old)) ج" + (low.map { $0 == store ? " · أرخص متجر" : " · الأرخص \(Self.shop($0)) \(money(lowPrice ?? 0)) ج" } ?? "")
        case .back: old - price > 0.005 ? "بـ \(money(price)) ج، وكان \(money(old)) ج" : "بـ \(money(price)) ج"
        case .cheaper: "\(money(price)) ج بدل \(money(old)) ج في \(Self.shop(from))"
        }
    }
}

/// بيتابع «منتجاتي»: أي نزول في السعر، ورجوع منتج خلصان، ومتجر تاني بقى أرخص. الفحص لما التطبيق يتفتح + في الخلفية لما iOS يسمح.
enum FavWatch {
    static let task = "eg.orood.app.refresh"
    /// stores: آخر سعر شفناه في كل متجر (nil = علامة من نسخة قديمة)، low: أرخص سعر كان متوفر
    struct Mark: Codable { var price: Double; var stock: Bool; var stores: [String: Double]? = nil; var low: Double? = nil; var lowStore: String? = nil }

    /// أرخص سعر وقت الإضافة. لو سعر المتجر اللي ضفته منه نزل من ساعتها بنسيب السعر القديم عشان النزول يبان
    static func base(_ f: Product, _ g: [Product]) -> Double {
        let own = g.first { $0.id == f.id }?.price ?? f.price
        return own < f.price - 0.005 ? f.price : min(f.price, g.filter(stocked).map(\.price).min() ?? f.price)
    }
    /// نفس المنتج المضاف من كذا متجر = سطر واحد (الأحدث)، بأقل سعر محفوظ، والجرس شغال لو كان شغال في أي واحد
    static func merge(_ favs: [Product], fam: [String: [Product]], muted: Set<String>) -> (favs: [Product], muted: Set<String>) {
        var out: [Product] = [], m = muted
        for f in favs {
            if let i = out.firstIndex(where: { k in k.id == f.id || (fam[k.id] ?? []).contains { $0.id == f.id } || (fam[f.id] ?? []).contains { $0.id == k.id } }) {
                out[i].price = min(out[i].price, f.price)
                if !muted.contains(f.id) { m.remove(out[i].id) }
                if f.id != out[i].id { m.remove(f.id) }
            } else { out.append(f) }
        }
        return (out, m)
    }
    /// إشعار واحد بالكتير لكل منتج في كل فحص، وكل تغيير بيتبلغ مرة واحدة
    static func diff(favs: [Product], marks: [String: Mark], fam: [String: [Product]], muted: Set<String> = [], past: [Note] = []) -> ([Note], [String: Mark]) {
        var m = marks, out: [Note] = []
        let ids = Set(favs.map(\.id)); m = m.filter { ids.contains($0.key) }
        for f in favs {
            guard let g = fam[f.id], !g.isEmpty else { continue }
            let w = m[f.id], on = !muted.contains(f.id), av = g.filter(stocked).sorted { ($0.price, $0.store) < ($1.price, $1.store) }
            var seen = w?.stores ?? [f.id: w?.price ?? f.price]
            guard let b = av.first else { m[f.id] = Mark(price: w?.price ?? f.price, stock: false, stores: seen, low: w?.low, lowStore: w?.lowStore); continue }
            func note(_ k: Note.Kind, _ x: Product, _ o: Double, _ from: String) -> Note { Note(kind: k, src: f.id, open: x.id, title: f.title, image: f.store == "breadfast" ? (g.first { $0.store != "breadfast" && $0.image != nil }?.image ?? f.image) : f.image ?? x.image, store: x.store, from: from, price: x.price, old: o, low: g.count > 1 ? b.store : nil, lowPrice: b.price) }
            if on {
                if !(w?.stock ?? f.inStock) { out.append(note(.back, b, seen[b.id] ?? b.price, b.store)) }
                else if let d = av.first(where: { (seen[$0.id] ?? 0) - $0.price > 0.005 }) { out.append(note(.drop, d, seen[d.id]!, d.store)) }
                else if let l = w?.low, let ls = w?.lowStore, ls != b.store, b.price < l - 0.005, !past.contains(where: { $0.kind == .cheaper && $0.open == b.id && abs($0.price - b.price) < 0.005 && Date.now.timeIntervalSince($0.at) < 3 * 86400 }) { out.append(note(.cheaper, b, l, ls)) }
            }
            for x in av { seen[x.id] = x.price }
            m[f.id] = Mark(price: seen[f.id] ?? f.price, stock: true, stores: seen, low: b.price, lowStore: b.store)
        }
        return (out, m)
    }
    /// حساب تاني دخل على نفس الموبايل
    static func forget() { for k in ["marks", "notes", "marks_at", "msg_told", "msg_seen", "full_fam", "chg_fam", "chk_fam", "full_offers", "chg_offers", "chk_offers"] { Disk.saveRaw(Data("null".utf8), k) } }
    @MainActor private static var busy = false
    @MainActor private static func enter() -> Bool { if busy { return false }; busy = true; return true }
    @MainActor private static func leave() { busy = false }
    /// فحص واحد بس في نفس الوقت، عشان الإشعار ميتبعتش مرتين
    @discardableResult static func check() async -> Int {
        while !(await enter()) { try? await Task.sleep(for: .milliseconds(300)); if Task.isCancelled { return 0 } }      // فيه فحص شغال: بنستناه، مش بنلغي ده
        let n = await run(); await leave(); return n
    }
    private static func run() async -> Int {
        let all = Disk.load([Product].self, "favs") ?? []
        guard !all.isEmpty, Disk.load(Bool.self, "alerts_on") ?? true else { return 0 }
        guard let fam = await current(all.map(\.id), "fam") else { return -1 }
        await MainActor.run { sink?(fam) }
        let one = merge(all, fam: fam, muted: Disk.load(Set<String>.self, "muted") ?? [])
        let (new, marks) = diff(favs: one.favs, marks: Disk.load([String: Mark].self, "marks") ?? [:], fam: fam, muted: one.muted, past: Disk.load([Note].self, "notes") ?? [])
        Disk.save(marks, "marks"); Disk.save(Date.now, "marks_at")
        guard !new.isEmpty else { return 0 }
        Disk.save(Array((new + (Disk.load([Note].self, "notes") ?? [])).prefix(100)), "notes")
        let each = new.count > 8 ? 7 : new.count      // أكتر من ٨ مرة واحدة: الباقي في إشعار واحد، وكلهم في السجل
        for n in new.prefix(each) { await send(n) }
        if new.count > each { await send(more: new.count - each) }
        if let t = Vault.read() { _ = try? await Acc.call("count", ["token": t, "n": new.count]) }
        return new.count
    }
    // MARK: رسايل الإدارة: إشعار على الموبايل حتى والتطبيق مقفول
    static func inbox() async {
        var t = Vault.read()
        #if DEBUG
        if AccMock.on { t = "mock" }
        #endif
        guard let t, let r = try? await Acc.call("inbox", ["token": t]) else { return }
        let last = Disk.load(Int.self, "msg_told") ?? 0, new = AccMessage.list(r["messages"]).filter { $0.id > last }
        for m in new {
            let c = UNMutableNotificationContent(); c.title = "عروض متتفوتش"; c.body = m.body; c.sound = .default; c.threadIdentifier = "admin"
            try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "msg-\(m.id)", content: c, trigger: nil))
        }
        told(new)
    }
    static func told(_ l: [AccMessage]) { if let x = l.map(\.id).max(), x > (Disk.load(Int.self, "msg_told") ?? 0) { Disk.save(x, "msg_told") } }
    static func clear(_ l: [AccMessage]) { UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: l.map { "msg-\($0.id)" }) }
    /// كل منتج بأسعاره دلوقتي في كل المتاجر. اللي طلبه فشل مبيرجعش هنا، فمبنحكمش عليه غلط. بحد أقصى ٦ طلبات مع بعض
    static func families(_ ids: [String], known: [String: [Product]]) async -> [String: [Product]]? { await fetch(ids, known)?.0 }
    private static func fetch(_ ids: [String], _ known: [String: [Product]]) async -> ([String: [Product]], Bool)? {
        var own: [String: Product] = [:], ok = true
        for i in stride(from: 0, to: ids.count, by: 40) { guard let r = try? await API.products(Array(ids[i..<min(i + 40, ids.count)])) else { return nil }; for p in r { own[p.id] = p } }
        let has = Disk.raw("cmp").flatMap { try? JSONSerialization.jsonObject(with: $0) as? [[String: Any]] }?.first?["v"] as? [String: Any]
        let live = Set(Disk.load([String].self, "live") ?? AppState.base.map(\.0))
        let ask = ids.filter { has == nil || has?[$0] != nil || (known[$0]?.count ?? 0) > 1 }, solo = Set(ids).subtracting(ask)
        var out: [String: [Product]] = [:]
        for id in solo { if let p = own[id] { out[id] = [p] } }
        for i in stride(from: 0, to: ask.count, by: 6) {
            await withTaskGroup(of: (String, [Product]?).self) { g in
                for id in ask[i..<min(i + 6, ask.count)] { g.addTask { (id, try? await API.compare(id)) } }
                for await (id, r) in g { if let r { let a = r.filter { live.contains($0.store) && $0.id != id } + (own[id].map { [$0] } ?? r.filter { $0.id == id }); if !a.isEmpty { out[id] = a } } else { ok = false } }
            }
        }
        return (out, ok)
    }
    // MARK: المتغير بس: الطلب واحد عند كل المستخدمين فبيتخزن في الطريق، وزيادة المستخدمين مبتزودش الضغط على السيرفر
    /// التطبيق المفتوح بياخد الأسعار الجديدة من هنا
    @MainActor static var sink: (([String: [Product]]) -> Void)?
    private static let stamp: DateFormatter = { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "UTC"); f.dateFormat = "yyyy-MM-dd'T'HH:mm:ss'Z'"; return f }()
    /// بداية الفترة متقربة لربع ساعة، عشان كل الموبايلات تطلب نفس اللينك بالظبط
    static func window(_ since: Date) -> String { stamp.string(from: Date(timeIntervalSince1970: ((since.timeIntervalSince1970 - 600) / 900).rounded(.down) * 900)) }
    /// nil = الفترة كبيرة أو النت قطع، فبنعمل الفحص الكامل
    private static func changes(_ stores: Set<String>, _ since: Date) async -> [String: Product]? {
        var out: [String: Product] = [:]
        for s in stores {
            var o = 0
            while true {
                guard let d = try? await API.site("/api/feed?p=" + API.enc("products?select=id,price,in_stock,last_seen&store=eq.\(s)&last_seen=gte.\(window(since))&order=last_seen.desc&limit=1000&offset=\(o)")), let r = try? JSONDecoder().decode([Lossy<Product>].self, from: d) else { return nil }
                for p in r.compactMap(\.v) where out[p.id] == nil { out[p.id] = p }
                if r.count < 1000 { break }
                o += 1000; if o >= 3000 { return nil }
            }
        }
        return out
    }
    static func apply(_ known: [Product], _ ch: [String: Product]) -> [Product] { known.map { x in guard let c = ch[x.id] else { return x }; var x = x; if c.price > 0 { x.price = c.price }; x.inStock = c.inStock; x.lastSeen = c.lastSeen; return x } }
    /// أسعار المنتجات دي دلوقتي في كل المتاجر. مرة كل يوم بنسأل عن كل منتج لوحده، وباقي اليوم بنجيب المتغير بس. file: ملف منتجاتي (fam) أو القايمة (offers)
    static func current(_ ids: [String], _ file: String, full: Bool = false) async -> [String: [Product]]? {
        await gate.enter(file); let r = await now(ids, file, full); await gate.leave(file); return r
    }
    private static func now(_ ids: [String], _ file: String, _ full: Bool) async -> [String: [Product]]? {
        let now = Date.now, known = Disk.load([String: [Product]].self, file) ?? [:]
        func at(_ k: String) -> Date? { Disk.load(Date.self, k + "_" + file) }
        func since(_ d: Date?) -> Double { d.map { now.timeIntervalSince($0) } ?? -1 }
        var out: [String: [Product]]?
        if let chg = at("chg"), ids.allSatisfy({ !(known[$0] ?? []).isEmpty }), 0...(full ? 60 : 86400) ~= since(at("full")) {
            if 0...120 ~= since(at("chk")) { return known.filter { ids.contains($0.key) } }
            if let ch = await changes(Set(ids.flatMap { known[$0] ?? [] }.map(\.store)), chg) {
                if let m = ch.values.compactMap({ parseDate($0.lastSeen) }).max(), m > chg { Disk.save(m, "chg_" + file) }
                out = Dictionary(Set(ids).map { ($0, apply(known[$0] ?? [], ch)) }) { $1 }
            }
        }
        if out == nil {
            guard let (f, ok) = await fetch(ids, known) else { return nil }
            if ok { Disk.save(now, "full_" + file); Disk.save(now.addingTimeInterval(API.skew - 600), "chg_" + file) }
            out = f
        }
        guard let out else { return nil }
        // اللي اتضاف أو اتشال أثناء الفحص مبنلمسوش
        let have = Set(file == "fam" ? (Disk.load([Product].self, "favs") ?? []).map(\.id) : (Disk.load([ListItem].self, "list") ?? []).map(\.id))
        Disk.save((Disk.load([String: [Product]].self, file) ?? [:]).merging(out) { $1 }.filter { have.contains($0.key) }, file); Disk.save(now, "chk_" + file)
        return out
    }
    private actor Gate { var on = Set<String>(); func enter(_ k: String) async { while on.contains(k) { try? await Task.sleep(for: .milliseconds(100)); if Task.isCancelled { break } }; on.insert(k) }; func leave(_ k: String) { on.remove(k) } }
    private static let gate = Gate()
    static func send(_ n: Note) async {
        let c = UNMutableNotificationContent()
        c.title = n.head; c.body = n.title + "\n" + n.sub
        c.sound = .default; c.userInfo = ["id": n.open]; c.threadIdentifier = n.kind.rawValue
        if let u = n.image, let i = await ImageStore.shared.load(u, 400), let d = i.jpegData(compressionQuality: 0.85) {
            let f = URL.temporaryDirectory.appending(path: UUID().uuidString + ".jpg")
            if (try? d.write(to: f)) != nil, let a = try? UNNotificationAttachment(identifier: "img", url: f) { c.attachments = [a] }
        }
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: n.kind.rawValue + "-" + n.src, content: c, trigger: nil))
    }
    static func send(more k: Int) async {
        let c = UNMutableNotificationContent()
        c.title = "🔔 و\(k) إشعار تاني من منتجاتك"; c.body = "افتح «منتجاتي» ← الإشعارات وشوفهم كلهم"; c.sound = .default
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "more", content: c, trigger: nil))
    }
    static func schedule() {
        guard Vault.read() != nil || !(Disk.load([Product].self, "favs") ?? []).isEmpty else { return }
        let r = BGAppRefreshTaskRequest(identifier: task); r.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        try? BGTaskScheduler.shared.submit(r)
    }
    static func status() async -> UNAuthorizationStatus { await UNUserNotificationCenter.current().notificationSettings().authorizationStatus }
    static func ask() async -> Bool { (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false }
}

final class Delegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    @MainActor static var open: ((String) -> Void)? { didSet { if let p = pending { open?(p); pending = nil } } }
    @MainActor static var pending: String?
    func application(_ a: UIApplication, didFinishLaunchingWithOptions o: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool { UNUserNotificationCenter.current().delegate = self; return true }
    func userNotificationCenter(_ c: UNUserNotificationCenter, willPresent n: UNNotification) async -> UNNotificationPresentationOptions { [.banner, .list, .sound] }
    func userNotificationCenter(_ c: UNUserNotificationCenter, didReceive r: UNNotificationResponse) async {
        let q = r.notification.request; guard let id = q.content.userInfo["id"] as? String ?? (q.identifier.hasPrefix("msg-") ? "" : nil) else { return }      // "" = رسالة من الإدارة
        await MainActor.run { if let f = Self.open { f(id) } else { Self.pending = id } }
    }
}

/// حالة التنبيهات فوق «منتجاتي»
struct AlertsRow: View {
    @Environment(\.scenePhase) private var phase
    @Environment(\.openURL) private var open
    @State private var st: UNAuthorizationStatus?
    @State private var at: Date?
    var body: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: 0)      // عشان .task يشتغل حتى والحالة لسه مش معروفة
            if st == .authorized || st == .provisional {
                HStack(spacing: 10) { Image(systemName: "bell.badge.fill").foregroundStyle(Color(hex: 0x0b7a43)); VStack(alignment: .leading, spacing: 0) { Text("هيوصلك إشعار للمنتجات اللي جرسها شغال 🔔").font(.cairo(13, .extra)); if let at { Text("آخر فحص \(ago(at))").font(.cairo(12, .medium)).foregroundStyle(Color.mute) } }; Spacer(minLength: 0) }
                    .foregroundStyle(Color.ink).padding(12).background(Color(hex: 0xe7f6ee), in: .rect(cornerRadius: 14)).accessibilityElement(children: .combine)
            } else if let st {
                Button { Task { if st == .notDetermined { _ = await FavWatch.ask(); await load() } else if let u = URL(string: UIApplication.openNotificationSettingsURLString) { open(u) } } } label: {
                    HStack(spacing: 10) { Image(systemName: "bell.fill"); Text(st == .notDetermined ? "شغّل إشعارات منتجاتك" : "التنبيهات مقفولة — افتحها من الإعدادات").font(.cairo(14, .black)); Spacer(minLength: 0); Image(systemName: "chevron.forward").font(.system(size: 12, weight: .bold)) }
                        .foregroundStyle(.white).padding(.horizontal, 14).frame(minHeight: 50).background(Color(hex: 0xe8501a), in: .rect(cornerRadius: 14))
                }.buttonStyle(Press())
            }
        }.task { await load() }.onChange(of: phase) { _, n in if n == .active { Task { await load() } } }
    }
    private func load() async { st = await FavWatch.status(); at = Disk.load(Date.self, "marks_at") }
}

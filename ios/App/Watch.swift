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
    var at = Date.now, read = false

    static func shop(_ k: String) -> String { AppState.base.first { $0.0 == k }?.1 ?? "متجر تاني" }
    var head: String {
        switch kind {
        case .drop: "📉 السعر نزل \(money(old - price)) جنيه"
        case .back: "📦 رجع متوفر في \(Self.shop(store))"
        case .cheaper: "💡 أرخص في \(Self.shop(store)) بـ \(money(old - price)) جنيه"
        }
    }
    var sub: String {
        switch kind {
        case .drop: "بقى \(money(price)) ج بدل \(money(old)) ج"
        case .back: old - price > 0.005 ? "بـ \(money(price)) ج، وكان \(money(old)) ج" : "بـ \(money(price)) ج"
        case .cheaper: "\(money(price)) ج بدل \(money(old)) ج في \(Self.shop(from))"
        }
    }
}

/// بيتابع «منتجاتي»: أي نزول في السعر، ورجوع منتج خلصان، ومتجر تاني بقى أرخص. الفحص لما التطبيق يتفتح + في الخلفية لما iOS يسمح.
enum FavWatch {
    static let task = "eg.orood.app.refresh"
    /// cheap: آخر سعر أرخص شفناه في متجر تاني (صفر = مفيش أرخص، nil = لسه متفحصش)
    struct Mark: Codable { var price: Double; var stock: Bool; var cheap: Double? = nil }

    /// كل تغيير بيتبلغ مرة واحدة، وبيتحسب من آخر حاجة شفناها
    static func diff(favs: [Product], marks: [String: Mark], now: [Product], groups: [String: [Product]] = [:], muted: Set<String> = [], past: [Note] = []) -> ([Note], [String: Mark]) {
        var m = marks, out: [Note] = []
        let ids = Set(favs.map(\.id)); m = m.filter { ids.contains($0.key) }
        for p in now where ids.contains(p.id) {
            let f = favs.first { $0.id == p.id }, was = m[p.id], on = !muted.contains(p.id), here = stocked(p)
            let old = was?.price ?? f?.price ?? p.price, had = was?.stock ?? f?.inStock ?? true
            func note(_ k: Note.Kind, _ x: Product, _ o: Double) -> Note { Note(kind: k, src: p.id, open: x.id, title: p.title, image: p.image ?? x.image, store: x.store, from: p.store, price: x.price, old: o) }
            if here, on { if !had { out.append(note(.back, p, old)) } else if old - p.price > 0.005 { out.append(note(.drop, p, old)) } }
            var cheap = was?.cheap
            if here, let g = groups[p.id] {
                let b = g.filter { $0.store != p.store && stocked($0) && $0.price < p.price - 0.005 }.min { $0.price < $1.price }
                if let b, on, let c = cheap, c == 0 || b.price < c - 0.005, !past.contains(where: { $0.kind == .cheaper && $0.open == b.id && abs($0.price - b.price) < 0.005 && Date.now.timeIntervalSince($0.at) < 3 * 86400 }) { out.append(note(.cheaper, b, p.price)) }
                cheap = b?.price ?? 0
            }
            m[p.id] = Mark(price: here ? p.price : old, stock: here, cheap: cheap)
        }
        return (out, m)
    }
    @MainActor private static var busy = false
    @MainActor private static func enter() -> Bool { if busy { return false }; busy = true; return true }
    @MainActor private static func leave() { busy = false }
    /// فحص واحد بس في نفس الوقت، عشان الإشعار ميتبعتش مرتين
    @discardableResult static func check() async -> Int {
        guard await enter() else { return 0 }
        let n = await run(); await leave(); return n
    }
    private static func run() async -> Int {
        let favs = Disk.load([Product].self, "favs") ?? []
        guard !favs.isEmpty else { return 0 }
        var now: [Product] = []
        for i in stride(from: 0, to: favs.count, by: 40) { guard let r = try? await API.products(favs[i..<min(i + 40, favs.count)].map(\.id)) else { return -1 }; now += r }
        let groups = await others(favs.map(\.id))
        let past = Disk.load([Note].self, "notes") ?? []
        let (new, marks) = diff(favs: favs, marks: Disk.load([String: Mark].self, "marks") ?? [:], now: now, groups: groups, muted: Disk.load(Set<String>.self, "muted") ?? [], past: past)
        Disk.save(marks, "marks"); Disk.save(Date.now, "marks_at")
        guard !new.isEmpty else { return 0 }
        Disk.save(Array((new + (Disk.load([Note].self, "notes") ?? [])).prefix(100)), "notes")
        let each = new.count > 8 ? 7 : new.count      // أكتر من ٨ مرة واحدة: الباقي في إشعار واحد، وكلهم في السجل
        for n in new.prefix(each) { await send(n) }
        if new.count > each { await send(more: new.count - each) }
        return new.count
    }
    /// نفس المنتج في باقي المتاجر — للمنتجات اللي ليها مقارنة بس، وبحد أقصى ٦ طلبات مع بعض
    static func others(_ ids: [String]) async -> [String: [Product]] {
        let has = Disk.raw("cmp").flatMap { try? JSONSerialization.jsonObject(with: $0) as? [[String: Any]] }?.first?["v"] as? [String: Any]
        let live = Set(Disk.load([String].self, "live") ?? AppState.base.map(\.0)), want = Array(ids.filter { has?[$0] != nil }.prefix(60))
        var out: [String: [Product]] = [:]
        for i in stride(from: 0, to: want.count, by: 6) {
            await withTaskGroup(of: (String, [Product]?).self) { g in
                for id in want[i..<min(i + 6, want.count)] { g.addTask { (id, try? await API.compare(id)) } }
                for await (id, r) in g { if let r { out[id] = r.filter { live.contains($0.store) } } }
            }
        }
        return out
    }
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
        guard !(Disk.load([Product].self, "favs") ?? []).isEmpty else { return }
        let r = BGAppRefreshTaskRequest(identifier: task); r.earliestBeginDate = Date(timeIntervalSinceNow: 30 * 60)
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
        guard let id = r.notification.request.content.userInfo["id"] as? String else { return }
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

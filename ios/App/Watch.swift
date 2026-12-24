import SwiftUI
import BackgroundTasks
import UserNotifications

/// بيتابع أسعار المفضلة ويبعت إشعار لما السعر ينزل. الفحص لما التطبيق يتفتح + في الخلفية لما iOS يسمح.
enum FavWatch {
    static let task = "eg.orood.app.refresh"
    struct Mark: Codable { var price: Double; var stock: Bool }

    /// (اللي نزل سعره، العلامات الجديدة) — كل نزول بيتبلغ مرة واحدة، وبيتحسب من آخر سعر شفناه
    static func diff(favs: [Product], marks: [String: Mark], now: [Product], muted: Set<String> = []) -> ([(Product, Double)], [String: Mark]) {
        var m = marks, out: [(Product, Double)] = []
        let ids = Set(favs.map(\.id)); m = m.filter { ids.contains($0.key) }
        for p in now where ids.contains(p.id) && p.price >= 1 {
            let old = m[p.id]?.price ?? favs.first { $0.id == p.id }?.price ?? p.price
            if p.inStock, !muted.contains(p.id), old - p.price >= max(0.5, old * 0.01) { out.append((p, old)) }
            m[p.id] = Mark(price: p.inStock ? p.price : old, stock: p.inStock)
        }
        return (out, m)
    }
    @discardableResult static func check() async -> Int {
        let favs = Disk.load([Product].self, "favs") ?? []
        guard !favs.isEmpty else { return 0 }
        var now: [Product] = []
        for i in stride(from: 0, to: favs.count, by: 40) { guard let r = try? await API.products(favs[i..<min(i + 40, favs.count)].map(\.id)) else { return -1 }; now += r }
        let (drops, marks) = diff(favs: favs, marks: Disk.load([String: Mark].self, "marks") ?? [:], now: now, muted: Disk.load(Set<String>.self, "muted") ?? [])
        Disk.save(marks, "marks"); Disk.save(Date.now, "marks_at")
        for (p, old) in drops.prefix(5) { await notify(p, old) }
        return drops.count
    }
    static func notify(_ p: Product, _ old: Double) async {
        let c = UNMutableNotificationContent()
        c.title = "📉 السعر نزل \(fmt(old - p.price)) جنيه"
        c.body = "\(p.title)\nبقى \(fmt(p.price)) ج بدل \(fmt(old)) ج"
        c.sound = .default; c.userInfo = ["id": p.id]; c.threadIdentifier = "drops"
        if let u = p.image, let i = await ImageStore.shared.load(u, 400), let d = i.jpegData(compressionQuality: 0.85) {
            let f = URL.temporaryDirectory.appending(path: UUID().uuidString + ".jpg")
            if (try? d.write(to: f)) != nil, let a = try? UNNotificationAttachment(identifier: "img", url: f) { c.attachments = [a] }
        }
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "drop-" + p.id, content: c, trigger: nil))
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

/// حالة التنبيهات فوق صفحة المفضلة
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
                    HStack(spacing: 10) { Image(systemName: "bell.fill"); Text(st == .notDetermined ? "شغّل التنبيهات لما السعر ينزل" : "التنبيهات مقفولة — افتحها من الإعدادات").font(.cairo(14, .black)); Spacer(minLength: 0); Image(systemName: "chevron.forward").font(.system(size: 12, weight: .bold)) }
                        .foregroundStyle(.white).padding(.horizontal, 14).frame(minHeight: 50).background(Color(hex: 0xe8501a), in: .rect(cornerRadius: 14))
                }.buttonStyle(Press())
            }
        }.task { await load() }.onChange(of: phase) { _, n in if n == .active { Task { await load() } } }
    }
    private func load() async { st = await FavWatch.status(); at = Disk.load(Date.self, "marks_at") }
}

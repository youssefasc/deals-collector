import SwiftUI
import Security

struct AccUser: Codable, Equatable { let id: Int; var name: String; let phone: String; let role: String; var admin: Bool { role == "admin" } }
struct AccMessage: Identifiable, Equatable { let id: Int, body: String, at: Date?
    static func list(_ v: Any?) -> [AccMessage] { ((v as? [J]) ?? []).compactMap { m in guard let i = (m["id"] as? NSNumber)?.intValue, let b = m["body"] as? String else { return nil }; return AccMessage(id: i, body: b, at: parseDate(m["at"] as? String)) } }
}
typealias J = [String: Any]

/// كل طلبات الحساب. السيرفر هو اللي بيراجع كل حاجة، والتطبيق مبيقررش صلاحيات
enum Acc {
    static let bot = "AmazonEGOffersBot"
    static func call(_ fn: String, _ body: J) async throws -> J {
        #if DEBUG
        if AccMock.on { return await AccMock.shared.reply(fn, body) }
        #endif
        guard let u = URL(string: API.sb + "rpc/acc_" + fn) else { throw URLError(.badURL) }
        var r = URLRequest(url: u); r.httpMethod = "POST"; r.httpBody = try JSONSerialization.data(withJSONObject: body)
        for (k, v) in ["apikey": API.key, "Authorization": "Bearer " + API.key, "Content-Type": "application/json"] { r.setValue(v, forHTTPHeaderField: k) }
        let (d, resp) = try await API.session.data(for: r)
        guard (resp as? HTTPURLResponse)?.statusCode == 200, let j = try JSONSerialization.jsonObject(with: d) as? J else { throw URLError(.badServerResponse) }
        return j
    }
    static func text(_ r: J) -> String {
        let mins = (r["mins"] as? NSNumber)?.intValue ?? 15
        switch r["e"] as? String {
        case "bad": return (r["left"] as? NSNumber).map { "رقم الموبايل أو رمز PIN غير صحيح. المحاولات المتبقية: \($0.intValue)" } ?? "رقم الموبايل أو رمز PIN غير صحيح."
        case "locked": return "تم إيقاف المحاولات مؤقتاً لحماية الحساب. يُرجى المحاولة بعد \(mins) دقيقة."
        case "suspended": return "هذا الحساب موقوف. يُرجى التواصل مع الإدارة."
        case "slow": return "عدد المحاولات كبير. يُرجى المحاولة لاحقاً."
        case "phone": return "يُرجى كتابة رقم موبايل مصري صحيح من 11 رقماً."
        case "name": return "يُرجى كتابة الاسم بشكل صحيح."
        case "weak_pin": return "رمز PIN سهل التخمين. يُرجى اختيار رمز آخر، وتجنب الأرقام المتكررة أو المتسلسلة."
        case "closed": return "التسجيل مغلق حالياً. يُرجى المحاولة لاحقاً."
        case "expired": return "انتهت صلاحية الطلب. يُرجى المحاولة مرة أخرى."
        case "auth": return "انتهت الجلسة. يُرجى تسجيل الدخول مرة أخرى."
        case "admin": return "لا يمكن تنفيذ هذا الإجراء على حساب المدير."
        case "dup": return "تم إرسال هذه الرسالة بالفعل منذ لحظات."
        case "body": return "يُرجى كتابة نص الرسالة."
        case "way": return "يُرجى اختيار طريقة الإرسال."
        case "sub_closed": return "الاشتراك غير متاح حالياً. يُرجى المحاولة لاحقاً."
        case "sub_ref": return "يُرجى كتابة رقم العملية أو الرقم المحوَّل منه."
        case "sub_wait": return "لديك طلب قيد المراجعة بالفعل."
        case "sub_days": return "يُرجى كتابة عدد أيام من 1 إلى 3650."
        case "sub_limit": return "يُرجى كتابة عدد من 1 إلى 1000، أو تركه فارغاً."
        case "sub_done": return "تمت مراجعة هذا الطلب بالفعل."
        case "sub_cfg": return "يُرجى كتابة السعر وبيانات التحويل أولاً."
        case "gone": return "هذا الحساب لم يعد موجوداً."
        default: return "حدث خطأ مؤقت. يُرجى المحاولة مرة أخرى."
        }
    }
    static let offline = "تعذر الاتصال بالخادم. يُرجى التأكد من الإنترنت والمحاولة مرة أخرى."
    static func digits(_ s: String) -> String { String(s.compactMap { $0.wholeNumberValue }.map { Character(String($0)) }) }
    static func phone(_ s: String) -> String { var d = digits(s); if d.hasPrefix("0020") { d.removeFirst(3) } else if d.hasPrefix("20"), d.count == 12 { d.removeFirst() }; return String(d.prefix(11)) }
    static func validPhone(_ s: String) -> Bool { s.range(of: "^01[0125][0-9]{8}$", options: .regularExpression) != nil }
}

/// مفتاح الجلسة في Keychain بتاع الموبايل. لو مش متاح (تسطيب من غير توقيع) بيتحفظ في ملف محمي
enum Vault {
    private static let q: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: "eg.orood.app", kSecAttrAccount: "session"]
    private static let file = URL.applicationSupportDirectory.appending(path: "session.key")
    static func read() -> String? {
        var r: CFTypeRef?; var g = q; g[kSecReturnData] = true
        if SecItemCopyMatching(g as CFDictionary, &r) == errSecSuccess, let d = r as? Data { return String(data: d, encoding: .utf8) }
        return try? String(contentsOf: file, encoding: .utf8)
    }
    static func write(_ s: String?) {
        SecItemDelete(q as CFDictionary); try? FileManager.default.removeItem(at: file)
        guard let s, let d = s.data(using: .utf8) else { return }
        var a = q; a[kSecValueData] = d; a[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        if SecItemAdd(a as CFDictionary, nil) != errSecSuccess {
            try? FileManager.default.createDirectory(at: URL.applicationSupportDirectory, withIntermediateDirectories: true)
            try? d.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }
    }
}

struct Pending: Codable, Equatable { let kind: String, phone: String, code: String, poll: String, pick: Int, until: Date; var url: URL { URL(string: "https://t.me/\(Acc.bot)?start=app_\(code)")! } }
/// اللي بيتحفظ على الحساب
struct Saved: Codable { var favs: [Product] = []; var muted: Set<String> = []; var bases: [String: Double] = [:]; var list: [ListItem] = []
    init(favs: [Product] = [], muted: Set<String> = [], bases: [String: Double] = [:], list: [ListItem] = []) { self.favs = favs; self.muted = muted; self.bases = bases; self.list = list }
    init(from d: Decoder) throws { let c = try d.container(keyedBy: CodingKeys.self); favs = ((try? c.decode([Lossy<Product>].self, forKey: .favs)) ?? []).compactMap(\.v); muted = (try? c.decode(Set<String>.self, forKey: .muted)) ?? []; bases = (try? c.decode([String: Double].self, forKey: .bases)) ?? [:]; list = ((try? c.decode([Lossy<ListItem>].self, forKey: .list)) ?? []).compactMap(\.v) }
    /// أول دخول على الموبايل: اللي على الموبايل + اللي على الحساب، من غير تكرار
    static func join(_ a: Saved, _ b: Saved) -> Saved {
        var r = a; let have = Set(a.favs.map(\.id)), items = Set(a.list.map(\.id))
        for f in b.favs where !have.contains(f.id) { r.favs.append(f); if b.muted.contains(f.id) { r.muted.insert(f.id) }; r.bases[f.id] = b.bases[f.id] }
        r.list += b.list.filter { !items.contains($0.id) }; return r
    }
}

@MainActor @Observable final class Account {
    var user: AccUser?
    var pending: Pending?
    var messages: [AccMessage] = []
    var ready = false
    @ObservationIgnored private(set) var token: String?
    @ObservationIgnored private var saving: Task<Void, Never>?
    @ObservationIgnored private var dirty: Bool { get { Disk.load(Bool.self, "dirty") ?? false } set { Disk.save(newValue, "dirty") } }
    @ObservationIgnored weak var app: AppState?

    init() {
        token = Vault.read(); user = Disk.load(AccUser.self, "user"); if token == nil { user = nil }
        if let p = Disk.load(Pending.self, "pending"), p.until > .now { pending = p }
        #if DEBUG
        if AccMock.on { token = nil; user = nil; pending = nil; if let r = AccMock.startUser { token = "mock"; user = r } }
        #endif
    }
    func call(_ fn: String, _ b: J = [:]) async throws -> J {
        guard let token else { return ["ok": false, "e": "auth"] }
        let r = try await Acc.call(fn, b.merging(["token": token]) { a, _ in a }); if r["e"] as? String == "auth", self.token == token { drop() }; return r
    }
    func admin(_ act: String, _ a: J = [:]) async -> J { (try? await call("admin", ["act": act, "a": a])) ?? ["ok": false, "e": "net"] }

    // MARK: الدخول
    private var device: String { UIDevice.current.model + " · iOS " + UIDevice.current.systemVersion }
    func login(_ phone: String, _ pin: String) async -> String? {
        guard let r = try? await Acc.call("login", ["phone": phone, "pin": pin, "device": device]) else { return Acc.offline }
        guard r["ok"] as? Bool == true else { return Acc.text(r) }
        await enter(r); return nil
    }
    func start(_ kind: String, _ phone: String, _ pin: String, _ name: String = "") async -> String? {
        guard let r = try? await Acc.call("start", ["kind": kind, "phone": phone, "pin": pin, "name": name]) else { return Acc.offline }
        guard r["ok"] as? Bool == true, let c = r["code"] as? String, let p = r["poll"] as? String else { return Acc.text(r) }
        let x = Pending(kind: kind, phone: phone, code: c, poll: p, pick: (r["pick"] as? NSNumber)?.intValue ?? 0, until: .now + ((r["ttl"] as? NSNumber)?.doubleValue ?? 600)); pending = x; Disk.save(x, "pending"); return nil
    }
    func cancel() { pending = nil; Disk.saveRaw(Data("null".utf8), "pending") }
    /// nil = لسه مستني، نص = الطلب وقف والسبب
    func poll() async -> String? {
        guard let p = pending, let r = try? await Acc.call("poll", ["poll": p.poll, "device": device]) else { return nil }
        guard pending == p else { return nil }
        guard r["ok"] as? Bool == true else { cancel(); return Acc.text(r) }
        switch r["status"] as? String {
        case "ok": cancel(); await enter(r); return nil
        case "mismatch": cancel(); return "الرقم المسجل على تليجرام يختلف عن الرقم المكتوب. يُرجى كتابة نفس الرقم."
        case "exists": cancel(); return "هذا الرقم مسجل بالفعل. يمكنك تسجيل الدخول أو اختيار «نسيت رمز PIN»."
        case "none": cancel(); return "لا يوجد حساب بهذا الرقم. يمكنك تسجيل حساب جديد."
        case "wrong": cancel(); return "الرقم المختار في تليجرام غير صحيح، وتم إلغاء الطلب."
        default: return nil
        }
    }
    private func enter(_ r: J) async {
        guard let t = r["token"] as? String, let u = Self.user(r["user"]) else { return }
        token = t; Vault.write(t); Disk.save(u, "user")
        let owner = Disk.load(Int.self, "owner")
        if let app {
            let remote = await fetch()
            if owner != nil, owner != u.id { app.adopt(remote ?? Saved()); FavWatch.forget(); app.loadNotes(); dirty = false }
            else if let remote { app.adopt(.join(app.saved, remote)); dirty = true } else { dirty = true }
        }
        Disk.save(u.id, "owner"); user = u; await push(); await boot()
        if let app { await app.loadFam() }
    }
    static func user(_ v: Any?) -> AccUser? { (v as? J).flatMap { try? JSONSerialization.data(withJSONObject: $0) }.flatMap { try? JSONDecoder().decode(AccUser.self, from: $0) } }
    func drop() { token = nil; Vault.write(nil); user = nil; messages = []; saving?.cancel(); app?.paths = [:]; app?.tab = .home }
    func logout() async { await push(); if let token { _ = try? await Acc.call("logout", ["token": token]) }; drop() }

    // MARK: حفظ منتجاتي والقايمة على الحساب
    func changed() { guard user != nil else { return }; dirty = true; saving?.cancel(); saving = Task { try? await Task.sleep(for: .seconds(3)); if !Task.isCancelled { await push() } } }
    func push() async {
        guard dirty, token != nil, let app, let d = try? JSONEncoder().encode(app.saved), let j = try? JSONSerialization.jsonObject(with: d) else { return }
        dirty = false; let r = try? await call("save", ["data": j]); if r?["ok"] as? Bool != true, r?["e"] as? String != "big" { dirty = true }
    }
    private func fetch() async -> Saved? { guard let r = try? await call("load"), let d = r["data"] as? J, let x = try? JSONSerialization.data(withJSONObject: d) else { return nil }; return try? JSONDecoder().decode(Saved.self, from: x) }
    /// كل ما التطبيق يتفتح: الإعدادات والرسايل، والبيانات لو اتغيرت من جهاز تاني
    func boot() async {
        guard let r = try? await (token == nil ? Acc.call("boot", [:]) : call("boot")) else { ready = true; return }
        if let c = r["config"] as? J { app?.overlay(c) }
        if token != nil, let u = Self.user(r["user"]) { user = u; Disk.save(u, "user") }
        messages = AccMessage.list(r["messages"]).filter { $0.id > seenID }; FavWatch.told(messages)
        ready = true
        guard token != nil else { return }
        if dirty { await push() } else if let at = r["data_at"] as? String, at != Disk.load(String.self, "data_at") { if let s = await fetch(), !dirty { app?.adopt(s); Disk.save(at, "data_at") } }
    }
    /// آخر رسالة اتقفلت على الموبايل ده: متظهرش تاني حتى لو النت قطع قبل ما السيرفر يعرف
    @ObservationIgnored private var seenID: Int { get { Disk.load(Int.self, "msg_seen") ?? 0 } set { Disk.save(newValue, "msg_seen") } }
    func seen() async { guard let l = messages.map(\.id).max() else { return }; seenID = max(seenID, l); FavWatch.clear(messages); messages = []; _ = try? await call("seen", ["last": l]) }
}

#if DEBUG
/// سيرفر وهمي لاختبار الشاشات بس. مش موجود في النسخة اللي بتتسطب
actor AccMock {
    static let shared = AccMock()
    static let args = ProcessInfo.processInfo.arguments
    static let on = args.contains("-mockuser") || args.contains("-mockadmin") || args.contains("-mockout")
    static let startUser: AccUser? = args.contains("-mockout") ? nil : AccUser(id: 1, name: "يوسف", phone: "01000000000", role: args.contains("-mockadmin") ? "admin" : "user")
    var polls = 0, tries = 0, cfg: J = [:], off = false, fast = false, subReq = false, subCfg: J = ["on": true, "price": 50, "pay": "فودافون كاش 01000000000"], sent = false, asked = false
    private let u: J = ["id": 7, "name": "مستخدم تجريبي", "phone": "01000004521", "role": "user"]
    private var subNow: J { ["active": fast, "until": fast ? "2027-01-27T10:00:00+00:00" as Any : NSNull(), "limit": NSNull(), "used": fast ? 12 : 0] }
    private let speeds: [J] = [["store": "hyperone", "secs": 11, "on": true], ["store": "breadfast", "secs": 55, "on": true], ["store": "noon_minutes", "secs": 217, "on": true], ["store": "talabat", "secs": 375, "on": true], ["store": "spinneys", "secs": 840, "on": false]]
    func reply(_ fn: String, _ b: J) -> J {
        let a = b["a"] as? J ?? [:], now = ISO8601DateFormatter().string(from: .now)
        switch fn {
        case "login": tries += 1; return b["pin"] as? String == "482915" ? ["ok": true, "token": "mock", "user": u] : ["ok": false, "e": "bad", "left": 5 - tries]
        case "start": polls = 0; return ["ok": true, "code": String(repeating: "a", count: 32), "poll": "p", "pick": 47, "ttl": 600]
        case "poll": polls += 1; return polls < 4 ? ["ok": true, "status": "wait"] : ["ok": true, "status": "ok", "token": "mock", "user": u]
        case "boot": return b["token"] == nil ? ["ok": true, "config": cfg] : ["ok": true, "config": cfg, "user": Self.startUser.flatMap { try? JSONSerialization.jsonObject(with: JSONEncoder().encode($0)) } ?? u, "messages": Self.args.contains("-mockmsg") || asked ? [["id": asked ? 3 : 4, "body": "خصومات نهاية الأسبوع بدأت الآن في كل المتاجر.", "at": now]] : []]
        case "load": return ["ok": true, "data": NSNull()]
        case "sub":
            if b["act"] as? String == "request" { subReq = true } else if b["act"] as? String == "cancel" { subReq = false }
            return ["ok": true, "sub": subNow.merging(["open": true, "price": 50, "pay": "فودافون كاش 01000000000 باسم الإدارة", "speed": speeds, "req": subReq ? ["state": "new", "ref": "01000004521", "at": now] as J : NSNull()] as J) { $1 }]
        case "inbox": asked = true; return ["ok": true, "messages": [["id": 3, "body": "خصومات نهاية الأسبوع بدأت الآن في كل المتاجر.", "at": now]]]
        case "admin":
            switch b["act"] as? String {
            case "stats": return ["ok": true, "subs": 1, "users": 3, "today": 1, "active": 2, "tracked": 14, "notes": 5]
            case "users": let r: [J] = [["id": 7, "name": "مستخدم تجريبي", "phone": "010••••4521", "role": "user", "suspended": off, "created_at": now], ["id": 8, "name": "مستخدم ثانٍ", "phone": "011••••8830", "role": "user", "suspended": false, "created_at": "2026-12-20T10:00:00+00:00"], ["id": 1, "name": "يوسف", "phone": "010••••0000", "role": "admin", "suspended": false, "created_at": "2026-12-19T10:00:00+00:00"]]; let q = a["q"] as? String ?? ""; return ["ok": true, "rows": q.isEmpty ? r : r.filter { ($0["name"] as! String).contains(q) }]
            case "user": return ["ok": true, "user": u.merging(["suspended": off, "fast": fast, "sub": subNow, "created_at": now, "seen_at": now, "tracked": 12, "devices": 1]) { $1 }]
            case "suspend": off = true; case "resume": off = false
            case "sub_set": fast = true; case "fast_off": fast = false; case "sub_ok", "sub_no": subReq = false; fast = b["act"] as? String == "sub_ok"
            case "sub_cfg": subCfg = a
            case "subs": return ["ok": true, "cfg": subCfg, "speed": speeds, "members": [["id": 1, "name": "يوسف", "until": NSNull(), "used": 42]] as [J], "rows": fast ? [["id": 2, "user_id": 7, "name": "مستخدم تجريبي", "phone": "01000004521", "ref": "01000004521", "price": 50, "state": "ok", "at": now]] as [J] : [["id": 2, "user_id": 7, "name": "مستخدم تجريبي", "phone": "01000004521", "ref": "01000004521", "price": 50, "state": "new", "at": now]] as [J]]
            case "set": if let k = a["k"] as? String { cfg[k] = a["v"] }
            case "send": sent = true; return ["ok": true, "id": 1, "queued": 3]
            case "sent": return ["ok": true, "rows": sent ? [["id": 1, "body": "رسالة", "at": now, "tg": true, "in_app": true, "total": 3, "sent": 3, "failed": 0]] : []]
            case "log": return ["ok": true, "rows": [["id": 1, "by_name": "يوسف", "what": "suspend", "info": "مستخدم تجريبي · 010••••4521", "at": now], ["id": 0, "by_name": "يوسف", "what": "set", "info": "stores · المتاجر", "at": now]]]
            default: break
            }; return ["ok": true]
        default: return ["ok": true]
        }
    }
}
#endif

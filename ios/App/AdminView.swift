import SwiftUI

/// لوحة التحكم. الإعدادات هنا بتخص التطبيق بس، والموقع ملوش علاقة بيها. السيرفر بيرفض أي طلب من حساب مش مدير
enum AdminPage: String, Hashable { case users, send, stores, products, announce, features, collectors, log, subs }

struct AdminHome: View {
    @Environment(Account.self) private var acc
    @State private var s: J = [:]
    @State private var error: String?
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                ErrorLine(text: error)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    tile("المستخدمون", "users", "+\(n("today")) اليوم"); tile("نشط خلال 24 ساعة", "active"); tile("منتجات متابَعة", "tracked"); tile("إشعارات اليوم", "notes")
                }
                Text("الإدارة").font(.cairo(17, .black))
                VStack(spacing: 0) {
                    go(.users, "person.2", "المستخدمون", "بحث وإيقاف وحذف"); go(.subs, "bolt", "الاشتراكات", newSubs); go(.send, "paperplane", "إرسال رسالة", "إلى الجميع أو مستخدم محدد"); go(.stores, "storefront", "المتاجر والأقسام", "إظهار وإخفاء وترتيب"); go(.products, "shippingbox", "المنتجات", "إخفاء أو تمييز منتج")
                    go(.announce, "megaphone", "الإعلانات", "شريط أعلى الصفحة الرئيسية"); go(.features, "switch.2", "المميزات والإعدادات", "تشغيل وإيقاف والصيانة"); go(.collectors, "chart.bar", "حالة الجوامع", "آخر تحديث لكل متجر"); go(.log, "list.bullet.rectangle", "سجل العمليات", "كل تعديل تم من اللوحة", last: true)
                }.group()
            }.foregroundStyle(Color.ink).padding(16)
        }.background(Color.bg).navigationTitle("لوحة التحكم").navigationBarTitleDisplayMode(.inline).task { await load() }.refreshable { await load() }
    }
    private var newSubs: String { let n = (s["subs"] as? NSNumber)?.intValue ?? 0; return n > 0 ? "طلبات جديدة: \(n)" : "الطلبات والمشتركون والسعر" }
    private func load() async { let r = await acc.admin("stats"); if r["ok"] as? Bool == true { s = r; error = nil } else { error = r["e"] as? String == "net" ? Acc.offline : Acc.text(r) } }
    private func n(_ k: String) -> String { s.isEmpty ? "—" : fmt((s[k] as? NSNumber)?.doubleValue ?? 0) }
    private func tile(_ t: String, _ k: String, _ sub: String = "") -> some View { VStack(alignment: .leading, spacing: 0) { Text(t).font(.cairo(12.5)).foregroundStyle(Color.mute).lineLimit(1).minimumScaleFactor(0.8); Text(n(k)).font(.cairo(24, .black)); Text(sub.isEmpty ? " " : sub).font(.cairo(12, .extra)).foregroundStyle(Color(hex: 0x0b7a43)) }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 14).padding(.vertical, 10).group().accessibilityElement(children: .combine) }
    @ViewBuilder private func go(_ p: AdminPage, _ i: String, _ t: String, _ s: String, last: Bool = false) -> some View { NavigationLink(value: Route.adminPage(p)) { Row(icon: i, title: t, sub: s) }.buttonStyle(.plain); if !last { Divider() } }
}

struct AdminPageView: View {
    let page: AdminPage
    var body: some View {
        Group {
            switch page {
            case .users: AdminUsers(); case .send: AdminSend(to: nil); case .stores: AdminStores(); case .products: AdminProducts()
            case .announce: AdminAnnounce(); case .features: AdminFeatures(); case .collectors: AdminCollectors(); case .log: AdminLog(); case .subs: AdminSubs()
            }
        }.foregroundStyle(Color.ink).background(Color.bg).navigationBarTitleDisplayMode(.inline)
    }
}
struct AUser: Identifiable { let id: Int, name: String, phone: String, admin: Bool, off: Bool, at: Date?
    init?(_ j: J) { guard let i = (j["id"] as? NSNumber)?.intValue, let n = j["name"] as? String else { return nil }; id = i; name = n; phone = j["phone"] as? String ?? ""; admin = j["role"] as? String == "admin"; off = j["suspended"] as? Bool ?? false; at = parseDate(j["created_at"] as? String) } }
struct Tag: View { let t: String, bg: UInt, fg: UInt; var body: some View { Text(t).font(.cairo(11.5, .extra)).foregroundStyle(Color(hex: fg)).padding(.horizontal, 9).padding(.vertical, 1).background(Color(hex: bg), in: .capsule).fixedSize() } }
private func stateTag(_ admin: Bool, _ off: Bool) -> Tag { admin ? Tag(t: "مدير", bg: 0xfff0e8, fg: 0xc2410c) : off ? Tag(t: "موقوف", bg: 0xfdecea, fg: 0xb42318) : Tag(t: "نشط", bg: 0xe7f6ee, fg: 0x0b7a43) }
struct SearchBox: View { let hint: String; @Binding var q: String
    var body: some View { HStack(spacing: 8) { Image(systemName: "magnifyingglass").foregroundStyle(Color.brand); TextField("", text: $q, prompt: Text(hint).foregroundStyle(Color.mute)).font(.cairo(15)).autocorrectionDisabled().accessibilityLabel(hint); if !q.isEmpty { Button { q = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Color(hex: 0x9ca3af)).frame(width: 32, height: 44) }.accessibilityLabel("مسح البحث") } }.padding(.horizontal, 14).frame(height: 48).background(.white, in: .rect(cornerRadius: 14)).overlay(RoundedRectangle(cornerRadius: 14).stroke(Color(hex: 0xe3e6ec))) } }

struct AdminUsers: View {
    @Environment(Account.self) private var acc
    @State private var q = ""
    @State private var f = "all"
    @State private var rows: [AUser] = []
    @State private var more = false
    @State private var error: String?
    @State private var done = false
    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                SearchBox(hint: "بحث بالاسم أو رقم الموبايل", q: $q)
                HStack(spacing: 7) { ForEach([("all", "الكل"), ("active", "نشط"), ("suspended", "موقوف"), ("new", "جديد")], id: \.0) { k, t in Chip(text: t, on: f == k, act: { f = k }) { EmptyView() } } }
                ErrorLine(text: error)
                if rows.isEmpty, done, error == nil { EmptyBox(icon: "👤", text: "لا يوجد مستخدمون بهذا البحث") }
                if !rows.isEmpty {
                    LazyVStack(spacing: 0) { ForEach(rows) { u in
                        if u.id != rows.first?.id { Divider() }
                        NavigationLink(value: Route.adminUser(u.id)) { HStack(spacing: 12) { Avatar(name: u.name); VStack(alignment: .leading, spacing: 0) { Text(u.name).font(.cairo(15, .extra)).lineLimit(1); HStack(spacing: 5) { Text(u.phone).environment(\.layoutDirection, .leftToRight); Text("·"); Text("انضم " + ago(u.at)) }.font(.cairo(12, .medium)).foregroundStyle(Color.mute) }; Spacer(minLength: 4); stateTag(u.admin, u.off) }.padding(.horizontal, 14).padding(.vertical, 8).contentShape(.rect) }.buttonStyle(.plain).accessibilityElement(children: .combine).accessibilityAddTraits(.isButton)
                    } }.group()
                    if more { Button("عرض المزيد") { Task { await load(rows.count) } }.font(.cairo(15, .extra)).frame(maxWidth: .infinity, minHeight: 48) }
                }
            }.padding(16)
        }.navigationTitle("المستخدمون").task(id: q + "|" + f) { try? await Task.sleep(for: .milliseconds(q.isEmpty ? 0 : 350)); if !Task.isCancelled { await load(0) } }.refreshable { await load(0) }
    }
    private func load(_ o: Int) async {
        let d = Acc.digits(q), key = d.count > 2 ? Acc.phone(q) : q
        let r = await acc.admin("users", ["q": key, "f": f, "o": o]); if Task.isCancelled { return }
        done = true; guard let x = r["rows"] as? [J] else { error = r["e"] as? String == "net" ? Acc.offline : Acc.text(r); return }
        error = nil; let n = x.compactMap(AUser.init); rows = o == 0 ? n : rows + n.filter { a in !rows.contains { $0.id == a.id } }; more = n.count == 40
    }
}

struct AdminUser: View {
    @Environment(Account.self) private var acc
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss
    let id: Int
    @State private var j: J?
    @State private var error: String?
    @State private var ask: (String, String, String)?
    @State private var subs = false
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                ErrorLine(text: error)
                if let j, let u = AUser(j) {
                    HStack(spacing: 14) { Avatar(name: u.name, size: 62); VStack(alignment: .leading, spacing: 4) { Text(u.name).font(.cairo(20, .black)); stateTag(u.admin, u.off) } }
                    VStack(spacing: 0) {
                        kv("رقم الموبايل", u.phone, true); Divider(); kv("تليجرام", "مؤكَّد"); Divider(); kv("تاريخ التسجيل", day(u.at)); Divider(); kv("آخر دخول", ago(parseDate(j["seen_at"] as? String))); Divider(); kv("المنتجات المتابَعة", num(j, "tracked")); Divider(); kv("الأجهزة", num(j, "devices"))
                    }.group()
                    Text("الإجراءات").font(.cairo(17, .black))
                    VStack(spacing: 0) {
                        NavigationLink(value: Route.adminSend(id, u.name)) { Row(icon: "paperplane", title: "إرسال رسالة") }.buttonStyle(.plain); Divider()
                        Button { subs = true } label: { Row(icon: "bolt", title: "الاشتراك في التتبع السريع", sub: SubInfo(j["sub"] as? J).state) }.buttonStyle(.plain); Divider()
                        act("logout", "iphone.slash", "تسجيل الخروج من كل الأجهزة", "سيحتاج المستخدم إلى تسجيل الدخول مرة أخرى.")
                        if !u.admin { Divider(); if u.off { act("resume", "checkmark.circle", "إلغاء إيقاف الحساب", "سيتمكن المستخدم من تسجيل الدخول مرة أخرى.") } else { act("suspend", "nosign", "إيقاف الحساب", "سيتم إخراج المستخدم ومنعه من الدخول، ويمكن إلغاء الإيقاف لاحقاً.") } }
                    }.group()
                    if !u.admin { Button { ask = ("delete", "حذف الحساب نهائياً", "سيتم حذف حساب «\(u.name)» وكل بياناته، ولا يمكن التراجع عن ذلك.") } label: { Text("حذف الحساب نهائياً").font(.cairo(16, .black)).foregroundStyle(Color(hex: 0xb42318)).frame(maxWidth: .infinity).frame(height: 52).background(.white, in: .rect(cornerRadius: 15)).overlay(RoundedRectangle(cornerRadius: 15).stroke(Color(hex: 0xf3c4bf), lineWidth: 2)) }.buttonStyle(Press()) }
                } else if error == nil { ProgressView().frame(maxWidth: .infinity).padding(60) }
            }.foregroundStyle(Color.ink).padding(16)
        }.background(Color.bg).navigationTitle("بيانات المستخدم").navigationBarTitleDisplayMode(.inline).task { await load() }
        .sheet(isPresented: $subs) { SubEditSheet(id: id, name: j?["name"] as? String ?? "", now: SubInfo(j?["sub"] as? J), done: load).environment(acc).environment(app).environment(\.layoutDirection, .rightToLeft).presentationDetents([.large]).presentationDragIndicator(.visible) }
        .alert(ask?.1 ?? "", isPresented: Binding { ask != nil } set: { if !$0 { ask = nil } }, presenting: ask) { a in Button("تأكيد", role: a.0 == "resume" ? nil : .destructive) { Task { await run(a.0) } }; Button("إلغاء", role: .cancel) {} } message: { Text($0.2) }
    }
    private func load() async { let r = await acc.admin("user", ["id": id]); if let u = r["user"] as? J { j = u; error = nil } else { error = r["e"] as? String == "net" ? Acc.offline : Acc.text(r) } }
    private func run(_ a: String) async { let r = await acc.admin(a, ["id": id]); guard r["ok"] as? Bool == true else { error = r["e"] as? String == "net" ? Acc.offline : Acc.text(r); return }; app.say("تم التنفيذ"); if a == "delete" { dismiss() } else { await load() } }
    private func act(_ a: String, _ i: String, _ t: String, _ m: String) -> some View { Button { ask = (a, t, m) } label: { Row(icon: i, title: t) }.buttonStyle(.plain) }
    private func num(_ j: J, _ k: String) -> String { "\((j[k] as? NSNumber)?.intValue ?? 0)" }
    private func day(_ d: Date?) -> String { d?.formatted(.dateTime.day().month(.wide).year().locale(Locale(identifier: "ar_EG@numbers=latn"))) ?? "—" }
    private func kv(_ k: String, _ v: String, _ ltr: Bool = false) -> some View { HStack { Text(k).font(.cairo(14.5)); Spacer(); Text(v).font(.cairo(14.5, .black)).environment(\.layoutDirection, ltr ? .leftToRight : .rightToLeft).textSelection(.enabled) }.padding(.horizontal, 14).frame(minHeight: 50).accessibilityElement(children: .combine) }
}

struct AdminSend: View {
    @Environment(Account.self) private var acc
    @Environment(AppState.self) private var app
    let to: (Int, String)?
    @State private var body_ = ""
    @State private var inApp = true
    @State private var tg = true
    @State private var ask = false
    @State private var busy = false
    @State private var error: String?
    @State private var users = 0
    @State private var sent: [J] = []
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 0) { Text("المستلمون").font(.cairo(13)).foregroundStyle(Color.mute); Text(to?.1 ?? "جميع المستخدمين (\(users))").font(.cairo(17, .black)) }.frame(maxWidth: .infinity, alignment: .leading).padding(14).group()
                if to == nil { Text("لإرسال رسالة إلى مستخدم محدد، افتح صفحته من قائمة المستخدمين.").font(.cairo(12.5, .medium)).foregroundStyle(Color.mute) }
                Text("نص الرسالة").font(.cairo(16, .black))
                TextField("", text: $body_, prompt: Text("اكتب الرسالة هنا").foregroundStyle(Color.mute), axis: .vertical).font(.cairo(15.5)).lineLimit(4...12).padding(14).group().accessibilityLabel("نص الرسالة")
                Text("طريقة الإرسال").font(.cairo(16, .black))
                VStack(spacing: 0) { Switch(title: "داخل التطبيق", sub: "إشعار على الموبايل، وتظهر عند فتح التطبيق", on: $inApp); Divider(); Switch(title: "تليجرام", sub: "من بوت عروض متتفوتش", on: $tg) }.group()
                ErrorLine(text: error)
                BigButton(text: "معاينة وإرسال", busy: busy) { error = nil; if body_.trimmingCharacters(in: .whitespacesAndNewlines).count < 2 { error = Acc.text(["e": "body"]) } else if !inApp && !tg { error = Acc.text(["e": "way"]) } else { ask = true } }
                if !sent.isEmpty {
                    Text("آخر الرسائل").font(.cairo(16, .black)).padding(.top, 6)
                    VStack(spacing: 0) { ForEach(Array(sent.enumerated()), id: \.offset) { i, m in if i > 0 { Divider() }; VStack(alignment: .leading, spacing: 2) { Text(m["body"] as? String ?? "").font(.cairo(14)).lineLimit(2); Text(info(m)).font(.cairo(12, .medium)).foregroundStyle(Color.mute) }.frame(maxWidth: .infinity, alignment: .leading).padding(12) } }.group()
                }
            }.foregroundStyle(Color.ink).padding(16)
        }.scrollDismissesKeyboard(.interactively).background(Color.bg).navigationTitle("إرسال رسالة").navigationBarTitleDisplayMode(.inline)
        .task { if to == nil { users = ((await acc.admin("stats"))["users"] as? NSNumber)?.intValue ?? 0 }; await list() }
        .alert("إرسال إلى \(to?.1 ?? "\(users) مستخدم")؟", isPresented: $ask) { Button("إرسال") { Task { await send() } }; Button("إلغاء", role: .cancel) {} } message: { Text(body_ + "\n\n" + [inApp ? "داخل التطبيق" : nil, tg ? "تليجرام" : nil].compactMap { $0 }.joined(separator: " + ")) }
    }
    private func list() async { sent = (await acc.admin("sent"))["rows"] as? [J] ?? [] }
    private func send() async {
        busy = true; defer { busy = false }
        let r = await acc.admin("send", ["body": body_, "in_app": inApp, "tg": tg, "to": to.map { $0.0 as Any } ?? NSNull()])
        guard r["ok"] as? Bool == true else { error = r["e"] as? String == "net" ? Acc.offline : Acc.text(r); return }
        body_ = ""; app.say("تم إرسال الرسالة"); await list(); if inApp { try? await Task.sleep(for: .seconds(2)); await acc.boot() }
    }
    private func info(_ m: J) -> String { func n(_ k: String) -> Int { (m[k] as? NSNumber)?.intValue ?? 0 }; var p = [m["to_name"] as? String ?? "الجميع", ago(parseDate(m["at"] as? String))]; if m["tg"] as? Bool == true { p.append("تليجرام: \(n("sent")) من \(n("total"))"); if n("failed") > 0 { p.append("لم تصل: \(n("failed"))") } }; return p.joined(separator: " · ") }
}
struct Switch: View { let title: String; var sub = ""; @Binding var on: Bool
    var body: some View { Toggle(isOn: $on) { VStack(alignment: .leading, spacing: 0) { Text(title).font(.cairo(15, .extra)); if !sub.isEmpty { Text(sub).font(.cairo(12, .medium)).foregroundStyle(Color.mute) } } }.tint(Color.good).padding(.horizontal, 14).padding(.vertical, 6).frame(minHeight: 54) } }

/// حفظ إعداد واحد وتطبيقه على طول
@MainActor private func put(_ acc: Account, _ app: AppState, _ k: String, _ v: Any, _ note: String) async -> String? {
    let r = await acc.admin("set", ["k": k, "v": v, "note": note]); guard r["ok"] as? Bool == true else { return r["e"] as? String == "net" ? Acc.offline : Acc.text(r) }
    var o = app.over; o[k] = v is NSNull ? nil : v; app.overlay(o); return nil
}

struct AdminStores: View {
    @Environment(Account.self) private var acc
    @Environment(AppState.self) private var app
    struct It: Identifiable, Equatable { let id: String, name: String, icon: String; var on: Bool }
    @State private var tab = 0
    @State private var stores: [It] = []
    @State private var cats: [It] = []
    @State private var error: String?
    @State private var busy = false
    var body: some View {
        VStack(spacing: 0) {
            Picker("", selection: $tab) { Text("المتاجر").tag(0); Text("الأقسام").tag(1) }.pickerStyle(.segmented).padding(.horizontal, 16).padding(.vertical, 10)
            List {
                Section { if tab == 0 { rows($stores) } else { rows($cats) } } footer: { Text("اسحب من العلامة الجانبية لتغيير الترتيب. التغييرات تخص التطبيق فقط، والموقع لا يتأثر.").font(.cairo(12.5, .medium)) }
            }.environment(\.editMode, .constant(.active)).scrollContentBackground(.hidden)
        }.safeAreaInset(edge: .bottom) { VStack(spacing: 8) { ErrorLine(text: error); BigButton(text: "حفظ التغييرات", busy: busy) { Task { await save() } } }.padding(16).background(Color.bg) }
        .navigationTitle("المتاجر والأقسام").onAppear { if stores.isEmpty { fill() } }
    }
    private func rows(_ b: Binding<[It]>) -> some View {
        ForEach(b) { $x in HStack(spacing: 10) { if x.icon.isEmpty { StoreLogo(store: app.store(x.id, all: true), size: 34) } else { Text(x.icon).font(.system(size: 24)).frame(width: 34) }; Toggle(isOn: $x.on) { VStack(alignment: .leading, spacing: 0) { Text(x.name).font(.cairo(15, .extra)); Text(x.on ? "ظاهر في التطبيق" : "مخفي من التطبيق").font(.cairo(12, .medium)).foregroundStyle(Color.mute) } }.tint(Color.good) } }
            .onMove { b.wrappedValue.move(fromOffsets: $0, toOffset: $1) }
    }
    private func fill() {
        let h = app.over["stores"] as? [String: J] ?? [:]; stores = app.siteStores.map { It(id: $0.id, name: $0.name, icon: "", on: !(h[$0.id]?["hidden"] as? Bool ?? false)) }
        let c = Set((app.over["cats"] as? J)?["hidden"] as? [String] ?? []); cats = app.siteCats.dropFirst().map { It(id: $0.id, name: $0.name, icon: $0.icon, on: !c.contains($0.id)) }
    }
    private func save() async {
        if !stores.contains(where: \.on) { error = "يجب إبقاء متجر واحد ظاهراً على الأقل."; return }
        busy = true; defer { busy = false }; error = nil
        error = tab == 0 ? await put(acc, app, "stores", Dictionary(uniqueKeysWithValues: stores.enumerated().map { ($1.id, ["order": $0, "hidden": !$1.on] as J) }), stores.filter { !$0.on }.map { "إخفاء " + $0.name }.joined(separator: "، "))
            : await put(acc, app, "cats", ["order": cats.map(\.id), "hidden": cats.filter { !$0.on }.map(\.id)] as J, cats.filter { !$0.on }.map { "إخفاء " + $0.name }.joined(separator: "، "))
        if error == nil { app.say("تم الحفظ") }
    }
}

struct AdminProducts: View {
    @Environment(Account.self) private var acc
    @Environment(AppState.self) private var app
    @State private var q = ""
    @State private var rows: [Product] = []
    @State private var error: String?
    private func list(_ k: String) -> [[String: String]] { ((app.over["products"] as? J)?[k] as? [J] ?? []).compactMap { a in guard let i = a["id"] as? String else { return nil }; return ["id": i, "title": a["title"] as? String ?? i] } }
    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                SearchBox(hint: "بحث باسم المنتج", q: $q); ErrorLine(text: error)
                ForEach(rows) { p in
                    HStack(spacing: 10) {
                        Pic(url: app.picture(p), size: 24).frame(width: 52, height: 52)
                        VStack(alignment: .leading, spacing: 1) { Text(p.title).font(.cairo(13)).lineLimit(2); Text("\(app.store(p.store).name) · \(money(p.price)) ج").font(.cairo(12, .medium)).foregroundStyle(Color.mute) }
                        Spacer(minLength: 0); btn("star", "تمييز") { Task { await flip("pinned", p.id, p.title) } }; btn("eye.slash", "إخفاء") { Task { await flip("hidden", p.id, p.title) } }
                    }.padding(10).group()
                }
                section("المنتجات المميزة", "pinned", "تظهر في صف أعلى الصفحة الرئيسية"); section("المنتجات المخفية", "hidden", "لا تظهر في التطبيق")
            }.padding(16)
        }.scrollDismissesKeyboard(.immediately).navigationTitle("المنتجات").task(id: q) {
            let s = q.trimmingCharacters(in: .whitespaces); guard s.count > 1 else { rows = []; return }
            try? await Task.sleep(for: .milliseconds(350)); if Task.isCancelled { return }
            do { let r = try await API.feed("search?q=\(API.enc(s))&sort=rel&limit=20&offset=0"); if !Task.isCancelled { rows = r; error = nil } } catch { if !Task.isCancelled { self.error = Acc.offline } }
        }
    }
    private func btn(_ i: String, _ t: String, _ f: @escaping () -> Void) -> some View { Button(action: f) { Image(systemName: i).font(.system(size: 16, weight: .semibold)).foregroundStyle(Color(hex: 0xc2410c)).frame(width: 44, height: 44).background(Color(hex: 0xfff0e8), in: .circle) }.buttonStyle(Press()).accessibilityLabel(t) }
    @ViewBuilder private func section(_ t: String, _ k: String, _ sub: String) -> some View {
        let r = list(k); Text("\(t) (\(r.count))").font(.cairo(16, .black)).padding(.top, 4)
        if r.isEmpty { Text(sub).font(.cairo(13, .medium)).foregroundStyle(Color.mute) } else {
            VStack(spacing: 0) { ForEach(r, id: \.self) { x in if x != r.first { Divider() }; HStack { Text(x["title"]!).font(.cairo(13.5)).lineLimit(2); Spacer(minLength: 6); Button("إلغاء") { Task { await flip(k, x["id"]!, x["title"]!) } }.font(.cairo(13, .extra)).foregroundStyle(Color(hex: 0xb42318)).frame(minWidth: 50, minHeight: 44) }.padding(.horizontal, 14).padding(.vertical, 4) } }.group() }
    }
    private func flip(_ k: String, _ id: String, _ title: String) async {
        var v = ["pinned": list("pinned"), "hidden": list("hidden")]; let had = v[k]!.contains { $0["id"] == id }
        for x in ["pinned", "hidden"] { v[x]!.removeAll { $0["id"] == id } }; if !had { v[k]!.insert(["id": id, "title": String(title.prefix(80))], at: 0) }
        if v[k]!.count > (k == "pinned" ? 20 : 300) { error = k == "pinned" ? "الحد الأقصى 20 منتجاً مميزاً." : "الحد الأقصى 300 منتج مخفي."; return }
        error = await put(acc, app, "products", v, (had ? "إلغاء " : "") + (k == "pinned" ? "تمييز: " : "إخفاء: ") + title); if error == nil { app.say("تم الحفظ"); if k == "hidden", !had { rows.removeAll { $0.id == id } }; await app.loadPinned() }
    }
}

struct AdminAnnounce: View {
    @Environment(Account.self) private var acc
    @Environment(AppState.self) private var app
    @State private var on = false
    @State private var text = ""
    @State private var error: String?
    @State private var busy = false
    var body: some View {
        ScrollView { VStack(alignment: .leading, spacing: 12) {
            VStack(spacing: 0) { Switch(title: "إظهار الإعلان", sub: "شريط أعلى الصفحة الرئيسية", on: $on) }.group()
            Text("نص الإعلان").font(.cairo(16, .black))
            TextField("", text: $text, prompt: Text("اكتب الإعلان هنا").foregroundStyle(Color.mute), axis: .vertical).font(.cairo(15)).lineLimit(2...4).padding(14).group().accessibilityLabel("نص الإعلان")
            if on, !text.isEmpty { Text("معاينة").font(.cairo(16, .black)); Text(text).font(.cairo(13)).foregroundStyle(.white).frame(maxWidth: .infinity).padding(.vertical, 7).padding(.horizontal, 8).background(Color.brand, in: .rect(cornerRadius: 12)) }
            ErrorLine(text: error)
            BigButton(text: "حفظ التغييرات", busy: busy) { Task { if on, text.trimmingCharacters(in: .whitespaces).isEmpty { error = "يُرجى كتابة نص الإعلان."; return }; busy = true; error = await put(acc, app, "announcement", ["on": on, "text": String(text.prefix(200))] as J, on ? text : "إيقاف"); busy = false; if error == nil { app.say("تم الحفظ") } } }
        }.padding(16) }.navigationTitle("الإعلانات").onAppear { let a = app.over["announcement"] as? J; on = a?["on"] as? Bool ?? false; text = a?["text"] as? String ?? "" }
    }
}

struct AdminFeatures: View {
    @Environment(Account.self) private var acc
    @Environment(AppState.self) private var app
    @State private var f: [String: Bool] = [:]
    @State private var disc = 10
    @State private var sort = "new"
    @State private var maint = false
    @State private var mtext = ""
    @State private var minv = ""
    @State private var editV = false
    @State private var error: String?
    @State private var busy = false
    @State private var ask = false
    static let all = [("signup", "تسجيل حسابات جديدة"), ("list", "قائمة المشتريات"), ("alerts", "إشعارات الأسعار"), ("compare", "مقارنة المتاجر")]
    var body: some View {
        ScrollView { VStack(alignment: .leading, spacing: 12) {
            VStack(spacing: 0) { ForEach(Self.all, id: \.0) { k, t in if k != "signup" { Divider() }; Switch(title: t, on: Binding { f[k] ?? true } set: { f[k] = $0 }) } }.group()
            Text("العرض").font(.cairo(16, .black))
            VStack(spacing: 0) {
                Stepper(value: $disc, in: 0...80, step: 5) { HStack { Text("أقل نسبة خصم").font(.cairo(15, .extra)); Spacer(); Text("\(disc)%").font(.cairo(15, .black)) } }.padding(.horizontal, 14).frame(minHeight: 54); Divider()
                HStack { Text("الترتيب الافتراضي").font(.cairo(15, .extra)); Spacer(); Picker("الترتيب الافتراضي", selection: $sort) { ForEach(allSorts, id: \.0) { Text($0.1).tag($0.0) } }.labelsHidden() }.padding(.horizontal, 14).frame(minHeight: 54)
            }.group()
            Text("التشغيل").font(.cairo(16, .black))
            VStack(spacing: 0) {
                Switch(title: "وضع الصيانة", sub: "يغلق التطبيق برسالة، ما عدا المدير", on: $maint)
                if maint { TextField("", text: $mtext, prompt: Text("رسالة الصيانة (اختياري)").foregroundStyle(Color.mute)).font(.cairo(14)).padding(.horizontal, 14).frame(height: 46).accessibilityLabel("رسالة الصيانة") }; Divider()
                HStack { VStack(alignment: .leading, spacing: 0) { Text("إلزام التحديث").font(.cairo(15, .extra)); Text("أقل نسخة مسموح بها. نسختك \(appVersion)").font(.cairo(12, .medium)).foregroundStyle(Color.mute) }; Spacer(); LTRField(text: $minv, editing: $editV, label: "أقل نسخة", hint: "بدون", keyboard: .numbersAndPunctuation, size: 15).frame(width: 80, height: 44) }.padding(.horizontal, 14).frame(minHeight: 58)
            }.group()
            ErrorLine(text: error)
            BigButton(text: "حفظ التغييرات", busy: busy) { error = nil; let v = minv.trimmingCharacters(in: .whitespaces); if !v.isEmpty, v.range(of: "^[0-9]+(\\.[0-9]+){1,2}$", options: .regularExpression) == nil { error = "يُرجى كتابة رقم النسخة بهذا الشكل: 1.3.0" } else if !v.isEmpty, newer(v, than: appVersion) { error = "لا يمكن إلزام المستخدمين بنسخة أحدث من نسختك الحالية." } else if maint { ask = true } else { Task { await save() } } }
        }.padding(16) }.scrollDismissesKeyboard(.interactively).navigationTitle("المميزات والإعدادات").onAppear(perform: fill)
        .alert("تشغيل وضع الصيانة؟", isPresented: $ask) { Button("تشغيل", role: .destructive) { Task { await save() } }; Button("إلغاء", role: .cancel) {} } message: { Text("لن يتمكن أي مستخدم من استخدام التطبيق حتى إيقافه.") }
    }
    private func fill() { let o = app.over; f = Dictionary(uniqueKeysWithValues: Self.all.map { ($0.0, app.feature($0.0)) }); disc = app.minDiscount; sort = app.defaultSort; let m = o["maintenance"] as? J; maint = m?["on"] as? Bool ?? false; mtext = m?["text"] as? String ?? ""; minv = o["min_version"] as? String ?? "" }
    private func save() async {
        busy = true; defer { busy = false }; let o = app.over, m = o["maintenance"] as? J
        if Self.all.contains(where: { app.feature($0.0) != f[$0.0] }) { error = await put(acc, app, "features", f, Self.all.filter { f[$0.0] == false }.map { "إيقاف " + $0.1 }.joined(separator: "، ")); if error != nil { return } }
        if disc != app.minDiscount { error = await put(acc, app, "min_discount", disc, "\(disc)%"); if error != nil { return } }
        if sort != app.defaultSort { error = await put(acc, app, "default_sort", sort, sort); if error != nil { return } }
        if maint != (m?["on"] as? Bool ?? false) || (maint && mtext != m?["text"] as? String ?? "") { error = await put(acc, app, "maintenance", ["on": maint, "text": mtext] as J, maint ? "تشغيل" : "إيقاف"); if error != nil { return } }
        let v = minv.trimmingCharacters(in: .whitespaces); if v != o["min_version"] as? String ?? "" { error = await put(acc, app, "min_version", v.isEmpty ? NSNull() : v, v.isEmpty ? "إلغاء" : v); if error != nil { return } }
        app.say("تم الحفظ")
    }
}

struct AdminCollectors: View {
    @Environment(AppState.self) private var app
    @State private var amz: J?
    var body: some View {
        ScrollView { VStack(alignment: .leading, spacing: 12) {
            VStack(spacing: 0) {
                ForEach(app.siteStores) { s in
                    let at = app.checked[s.id], late = at.map { Date().timeIntervalSince($0) > 2 * 86400 } ?? true
                    HStack(spacing: 12) { StoreLogo(store: s, size: 34); VStack(alignment: .leading, spacing: 0) { Text(s.name).font(.cairo(15, .extra)); Text("\(fmt(app.home?.all_counts?[s.id] ?? 0)) منتج · \(fmt(app.home?.counts?[s.id] ?? 0)) عرض").font(.cairo(12, .medium)).foregroundStyle(Color.mute) }; Spacer(minLength: 4); VStack(alignment: .trailing, spacing: 0) { Tag(t: late ? "متأخر" : "يعمل", bg: late ? 0xfff4d6 : 0xe7f6ee, fg: late ? 0x8a4b00 : 0x0b7a43); Text(at.map { ago($0) } ?? "—").font(.cairo(11.5, .medium)).foregroundStyle(Color.mute) } }.padding(.horizontal, 14).frame(minHeight: 60).accessibilityElement(children: .combine); Divider()
                }
                HStack(spacing: 12) { Image(systemName: "cart").frame(width: 34); VStack(alignment: .leading, spacing: 0) { Text("أمازون").font(.cairo(15, .extra)); Text("للقناة وتطبيق تليجرام").font(.cairo(12, .medium)).foregroundStyle(Color.mute) }; Spacer(); Text(saved.map { fmt($0) + " منتج" } ?? "—").font(.cairo(14, .black)) }.padding(.horizontal, 14).frame(minHeight: 60)
            }.group()
            Text("الوقت الظاهر هو وقت أقدم سعر تم التأكد منه في المتجر، وليس آخر منتج تم تحديثه. اسحب لأسفل للتحديث.").font(.cairo(12.5, .medium)).foregroundStyle(Color.mute)
        }.padding(16) }.navigationTitle("حالة الجوامع").task { await load() }.refreshable { await load() }
    }
    private var saved: Double? { (amz?["saved"] as? NSNumber)?.doubleValue }
    private func load() async { await app.loadChecked(); if let d = try? await API.site("/api/amazon-api?browse=1") { amz = try? JSONSerialization.jsonObject(with: d) as? J } }
}
struct AdminLog: View {
    @Environment(Account.self) private var acc
    @State private var rows: [J] = []
    @State private var error: String?
    @State private var done = false
    private let names = ["suspend": "إيقاف حساب", "resume": "إلغاء إيقاف حساب", "logout": "تسجيل خروج من كل الأجهزة", "fast_on": "تفعيل اشتراك", "fast_off": "إلغاء اشتراك", "sub_set": "تفعيل اشتراك", "sub_ok": "الموافقة على اشتراك", "sub_no": "رفض طلب اشتراك", "delete": "حذف حساب", "send": "إرسال رسالة", "set": "تعديل إعدادات"]
    private let keys = ["stores": "المتاجر", "cats": "الأقسام", "products": "المنتجات", "announcement": "الإعلان", "maintenance": "الصيانة", "min_version": "إلزام التحديث", "min_discount": "أقل نسبة خصم", "default_sort": "الترتيب", "features": "المميزات", "sub": "الاشتراك"]
    var body: some View {
        ScrollView { LazyVStack(alignment: .leading, spacing: 12) {
            ErrorLine(text: error); if rows.isEmpty, done, error == nil { EmptyBox(icon: "🗒️", text: "لا توجد عمليات مسجلة") }
            if !rows.isEmpty { VStack(spacing: 0) { ForEach(Array(rows.enumerated()), id: \.offset) { i, r in if i > 0 { Divider() }; VStack(alignment: .leading, spacing: 0) { Text(names[r["what"] as? String ?? ""] ?? "").font(.cairo(14.5, .extra)); Text(info(r)).font(.cairo(13, .medium)).lineLimit(2); Text("\(r["by_name"] as? String ?? "") · \(ago(parseDate(r["at"] as? String)))").font(.cairo(12, .medium)).foregroundStyle(Color.mute) }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 14).padding(.vertical, 8) } }.group() }
        }.padding(16) }.navigationTitle("سجل العمليات").task { await load() }.refreshable { await load() }
    }
    private func info(_ r: J) -> String { let i = (r["info"] as? String ?? "").replacingOccurrences(of: "([0-9]{3}••••[0-9]{4})", with: "\u{2066}$1\u{2069}", options: .regularExpression); guard r["what"] as? String == "set" else { return i }; let p = i.components(separatedBy: " · "); return ([keys[p[0]] ?? p[0]] + p.dropFirst()).filter { !$0.isEmpty }.joined(separator: " · ") }
    private func load() async { let r = await acc.admin("log"); done = true; if let x = r["rows"] as? [J] { rows = x; error = nil } else { error = r["e"] as? String == "net" ? Acc.offline : Acc.text(r) } }
}

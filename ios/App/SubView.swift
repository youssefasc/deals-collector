import SwiftUI

/// الاشتراك في التتبع السريع. كل القرارات في السيرفر، والشاشة بتعرض وبتبعت الطلب بس
struct SubInfo {
    let active: Bool, until: Date?, limit: Int?, used: Int
    init(_ j: J?) { active = j?["active"] as? Bool ?? false; until = parseDate(j?["until"] as? String); limit = (j?["limit"] as? NSNumber)?.intValue; used = (j?["used"] as? NSNumber)?.intValue ?? 0 }
    var state: String { !active ? "غير مشترك" : until.map { "مشترك حتى " + dayText($0) } ?? "مشترك بدون تاريخ انتهاء" }
}
func dayText(_ d: Date?) -> String { d?.formatted(.dateTime.day().month(.wide).year().locale(Locale(identifier: "ar_EG@numbers=latn"))) ?? "—" }
func everyText(_ s: Int) -> String {
    if s <= 0 { return "جارٍ القياس" }; if s < 60 { return s < 11 ? "كل \(max(s, 3)) ثوانٍ" : "كل \(s) ثانية" }
    let m = Int((Double(s) / 60).rounded()); return m == 1 ? "كل دقيقة" : m == 2 ? "كل دقيقتين" : m < 11 ? "كل \(m) دقائق" : "كل \(m) دقيقة"
}
struct SpeedList: View {
    let rows: [J]
    var body: some View {
        VStack(spacing: 0) { ForEach(Array(rows.enumerated()), id: \.offset) { i, r in
            if i > 0 { Divider() }
            HStack { StoreTag(id: r["store"] as? String ?? ""); Spacer(); Text(r["on"] as? Bool == true ? everyText((r["secs"] as? NSNumber)?.intValue ?? 0) : "متوقفة مؤقتاً").font(.cairo(14, .extra)) }.padding(.horizontal, 14).frame(minHeight: 46).accessibilityElement(children: .combine)
        } }.group()
    }
}
/// خانة أرقام قصيرة (أيام، عدد، سعر)
struct NumField: View { let label: String, hint: String; @Binding var text: String; var max = 4
    @State private var editing = false
    var body: some View { VStack(alignment: .leading, spacing: 6) { Text(label).font(.cairo(15, .extra)).accessibilityHidden(true)
        LTRField(text: $text, editing: $editing, label: label, hint: hint, clean: { String(Acc.digits($0).prefix(max)) }).padding(.horizontal, 16).frame(height: 54).background(.white, in: .rect(cornerRadius: 14)).overlay(RoundedRectangle(cornerRadius: 14).stroke(editing ? Color.brand : Color(hex: 0xe3e6ec), lineWidth: 1.5)).contentShape(.rect).onTapGesture { editing = true } } }
}

struct SubView: View {
    @Environment(Account.self) private var acc
    @Environment(AppState.self) private var app
    @State private var j: J?
    @State private var ref = ""
    @State private var error: String?
    @State private var busy = false
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let j {
                    let s = SubInfo(j), req = j["req"] as? J, wait = req?["state"] as? String == "new", open = j["open"] as? Bool == true
                    HStack(spacing: 14) {
                        Image(systemName: s.active ? "bolt.fill" : "bolt").font(.system(size: 24, weight: .semibold)).foregroundStyle(s.active ? Color(hex: 0x0b7a43) : Color(hex: 0xc2410c)).frame(width: 54, height: 54).background(Color(hex: s.active ? 0xe7f6ee : 0xfff0e8), in: .circle).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) { Text("التتبع السريع").font(.cairo(20, .black)); Text(s.state).font(.cairo(14, .extra)).foregroundStyle(s.active ? Color(hex: 0x0b7a43) : Color.mute); if s.active { Text("المنتجات المتابَعة بسرعة: \(s.used)" + (s.limit.map { " من \($0)" } ?? "")).font(.cairo(13)).foregroundStyle(Color.mute) } }
                        Spacer(minLength: 0)
                    }.padding(16).group().accessibilityElement(children: .combine)
                    VStack(spacing: 0) {
                        Row(icon: "arrow.triangle.2.circlepath", title: "مراجعة متواصلة", sub: "تُراجع أسعار منتجاتك في «منتجاتي» طوال اليوم") { EmptyView() }; Divider()
                        Row(icon: "paperplane", title: "إشعار فوري على تليجرام", sub: "عند تغير السعر، أو نفاد المنتج، أو توفره من جديد") { EmptyView() }; Divider()
                        Row(icon: "storefront", title: "في أكثر من متجر", sub: "يُتابَع المنتج نفسه في كل متجر متاح يبيعه") { EmptyView() }
                    }.group()
                    if let e = req, e["state"] as? String == "no" { ErrorLine(text: "لم تتم الموافقة على طلبك السابق." + ((e["note"] as? String).map { " " + $0 } ?? "")) }
                    if wait { pending(req ?? [:]) }
                    else if open, !s.active || s.until != nil { pay(j, s.active) }
                    else if !s.active { Text("الاشتراك غير متاح حالياً. يُرجى المحاولة لاحقاً.").font(.cairo(14.5)).foregroundStyle(Color.mute).frame(maxWidth: .infinity).padding(16).group() }
                    if wait || !open { ErrorLine(text: error) }
                    if let sp = j["speed"] as? [J], !sp.isEmpty { Text("سرعة المراجعة الحالية").font(.cairo(17, .black)); SpeedList(rows: sp); Text("السرعة تقريبية، وتتغير حسب عدد المنتجات المتابَعة واستجابة كل متجر.").font(.cairo(12.5, .medium)).foregroundStyle(Color.mute) }
                } else if let error { ErrorLine(text: error) } else { ProgressView().frame(maxWidth: .infinity).padding(60) }
            }.foregroundStyle(Color.ink).padding(16)
        }.scrollDismissesKeyboard(.interactively).background(Color.bg).navigationTitle("الاشتراك").navigationBarTitleDisplayMode(.inline).task { await go("get") }.refreshable { await go("get") }
    }
    @ViewBuilder private func pay(_ j: J, _ renew: Bool) -> some View {
        Text(renew ? "تجديد الاشتراك" : "طلب الاشتراك").font(.cairo(17, .black))
        VStack(alignment: .leading, spacing: 0) {
            HStack { Text("السعر").font(.cairo(15)); Spacer(); Text("\(money((j["price"] as? NSNumber)?.doubleValue ?? 0)) جنيه / شهر").font(.cairo(17, .black)).foregroundStyle(Color(hex: 0xe8501a)) }.padding(.horizontal, 14).frame(minHeight: 52); Divider()
            HStack(alignment: .top) { VStack(alignment: .leading, spacing: 2) { Text("بيانات التحويل").font(.cairo(12.5)).foregroundStyle(Color.mute); Text(j["pay"] as? String ?? "").font(.cairo(15, .extra)).textSelection(.enabled) }; Spacer(); Button { UIPasteboard.general.string = j["pay"] as? String; app.say("تم النسخ") } label: { Image(systemName: "doc.on.doc").foregroundStyle(Color(hex: 0xc2410c)).frame(width: 44, height: 44).contentShape(.rect) }.buttonStyle(.plain).accessibilityLabel("نسخ بيانات التحويل") }.padding(.leading, 14).padding(.vertical, 10)
        }.group()
        Field(label: "رقم العملية أو الرقم المحوَّل منه", hint: "بعد إتمام التحويل", text: $ref)
        ErrorLine(text: error)
        BigButton(text: "إرسال طلب الاشتراك", busy: busy) { if ref.trimmingCharacters(in: .whitespaces).count < 4 { error = Acc.text(["e": "sub_ref"]) } else { Task { await go("request", ["ref": ref]) } } }
        Text("تُراجع الإدارة الطلب، ويصلك إشعار عند تفعيله.").font(.cairo(12.5, .medium)).foregroundStyle(Color.mute)
    }
    private func pending(_ r: J) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("طلبك قيد المراجعة").font(.cairo(17, .black)); Text("بيانات التحويل: \(r["ref"] as? String ?? "")\nأُرسل \(ago(parseDate(r["at"] as? String)))").font(.cairo(13.5, .medium)).foregroundStyle(Color.mute)
            Button { Task { await go("cancel") } } label: { Text("إلغاء الطلب").font(.cairo(14.5, .extra)).foregroundStyle(Color(hex: 0xb42318)).frame(minHeight: 44).contentShape(.rect) }.buttonStyle(.plain).disabled(busy)
        }.frame(maxWidth: .infinity, alignment: .leading).padding(14).group()
    }
    private func go(_ act: String, _ a: J = [:]) async {
        busy = act != "get"; defer { busy = false }
        guard let r = try? await acc.call("sub", ["act": act, "a": a]) else { error = Acc.offline; return }
        guard let s = r["sub"] as? J else { error = Acc.text(r); return }
        j = s; error = nil; if act == "request" { ref = ""; app.say("تم إرسال الطلب") }
    }
}

// MARK: لوحة التحكم
struct AdminSubs: View {
    @Environment(Account.self) private var acc
    @Environment(AppState.self) private var app
    @State private var j: J?
    @State private var on = false
    @State private var price = ""
    @State private var pay = ""
    @State private var error: String?
    @State private var busy = false
    @State private var ask: (Bool, J)?
    var body: some View {
        ScrollView { VStack(alignment: .leading, spacing: 12) {
            ErrorLine(text: error)
            if let j {
                let rows = j["rows"] as? [J] ?? [], new = rows.filter { $0["state"] as? String == "new" }, old = rows.filter { $0["state"] as? String != "new" }.prefix(10), mem = j["members"] as? [J] ?? []
                head("طلبات جديدة (\(new.count))")
                if new.isEmpty { note("لا توجد طلبات جديدة") }
                ForEach(Array(new.enumerated()), id: \.offset) { _, r in request(r) }
                head("المشتركون (\(mem.count))")
                if mem.isEmpty { note("لا يوجد مشتركون") } else { VStack(spacing: 0) { ForEach(Array(mem.enumerated()), id: \.offset) { i, m in if i > 0 { Divider() }
                    NavigationLink(value: Route.adminUser((m["id"] as? NSNumber)?.intValue ?? 0)) { Row(icon: "", title: m["name"] as? String ?? "", sub: (parseDate(m["until"] as? String).map { "حتى " + dayText($0) } ?? "بدون تاريخ انتهاء") + " · \((m["used"] as? NSNumber)?.intValue ?? 0) منتج") }.buttonStyle(.plain) } }.group() }
                head("سرعة التتبع الحالية"); SpeedList(rows: j["speed"] as? [J] ?? []); note("كلما زاد عدد المنتجات المتابَعة، أصبحت المراجعة أبطأ للجميع.")
                head("إعدادات الاشتراك")
                VStack(spacing: 0) { Switch(title: "استقبال طلبات الاشتراك", sub: "عند الإيقاف لا يظهر السعر للمستخدمين", on: $on) }.group()
                NumField(label: "سعر الشهر بالجنيه", hint: "مثال: 50", text: $price, max: 5)
                Text("بيانات التحويل").font(.cairo(15, .extra))
                TextField("", text: $pay, prompt: Text("مثال: فودافون كاش أو إنستاباي مع الرقم والاسم").foregroundStyle(Color.mute), axis: .vertical).font(.cairo(15)).lineLimit(2...5).padding(14).group().accessibilityLabel("بيانات التحويل")
                BigButton(text: "حفظ الإعدادات", busy: busy) { Task { busy = true; if await run("sub_cfg", ["on": on, "price": price, "pay": String(pay.prefix(300))]) { app.say("تم الحفظ") }; busy = false } }
                if !old.isEmpty { head("طلبات سابقة"); VStack(spacing: 0) { ForEach(Array(old.enumerated()), id: \.offset) { i, r in if i > 0 { Divider() }; HStack { VStack(alignment: .leading, spacing: 0) { Text(r["name"] as? String ?? "").font(.cairo(14.5, .extra)); Text("\(r["ref"] as? String ?? "") · \(ago(parseDate(r["at"] as? String)))").font(.cairo(12, .medium)).foregroundStyle(Color.mute) }; Spacer(); let ok = r["state"] as? String == "ok"; Tag(t: ok ? "تمت الموافقة" : "مرفوض", bg: ok ? 0xe7f6ee : 0xfdecea, fg: ok ? 0x0b7a43 : 0xb42318) }.padding(.horizontal, 14).padding(.vertical, 8) } }.group() }
            } else if error == nil { ProgressView().frame(maxWidth: .infinity).padding(60) }
        }.padding(16) }.scrollDismissesKeyboard(.interactively).navigationTitle("الاشتراكات").task { await load(true) }.refreshable { await load(true) }
        .alert(ask?.0 == true ? "الموافقة على الاشتراك" : "رفض الطلب", isPresented: Binding { ask != nil } set: { if !$0 { ask = nil } }, presenting: ask) { a in
            Button(a.0 ? "موافقة" : "رفض", role: a.0 ? nil : .destructive) { Task { if await run(a.0 ? "sub_ok" : "sub_no", ["id": a.1["id"] ?? 0, "days": 30]) { app.say("تم التنفيذ"); await load(false) } } }; Button("إلغاء", role: .cancel) {}
        } message: { a in Text(a.0 ? "سيتم تفعيل اشتراك «\(a.1["name"] as? String ?? "")» لمدة شهر. تأكد من وصول التحويل أولاً." : "سيصل إشعار إلى «\(a.1["name"] as? String ?? "")» بعدم الموافقة.") }
    }
    private func head(_ t: String) -> some View { Text(t).font(.cairo(16, .black)).padding(.top, 4) }
    private func note(_ t: String) -> some View { Text(t).font(.cairo(13, .medium)).foregroundStyle(Color.mute) }
    private func request(_ r: J) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack { Text(r["name"] as? String ?? "").font(.cairo(16, .black)); Spacer(); Text("\(money((r["price"] as? NSNumber)?.doubleValue ?? 0)) جنيه").font(.cairo(15, .black)).foregroundStyle(Color(hex: 0xe8501a)) }
            Text("\u{2066}\(r["phone"] as? String ?? "")\u{2069} · \(ago(parseDate(r["at"] as? String)))").font(.cairo(12.5, .medium)).foregroundStyle(Color.mute)
            Text("بيانات التحويل: \(r["ref"] as? String ?? "")").font(.cairo(14.5)).textSelection(.enabled)
            HStack(spacing: 10) { btn("موافقة", 0x0b7a43, true, r); btn("رفض", 0xb42318, false, r) }
        }.padding(14).group()
    }
    private func btn(_ t: String, _ c: UInt, _ ok: Bool, _ r: J) -> some View { Button { ask = (ok, r) } label: { Text(t).font(.cairo(15, .black)).foregroundStyle(ok ? .white : Color(hex: c)).frame(maxWidth: .infinity).frame(height: 46).background(ok ? Color(hex: c) : .white, in: .rect(cornerRadius: 13)).overlay(RoundedRectangle(cornerRadius: 13).stroke(Color(hex: c).opacity(ok ? 0 : 0.35), lineWidth: 1.5)) }.buttonStyle(Press()) }
    private func load(_ form: Bool) async {
        let r = await acc.admin("subs"); guard r["ok"] as? Bool == true else { error = r["e"] as? String == "net" ? Acc.offline : Acc.text(r); return }
        j = r; error = nil; guard form else { return }
        let c = r["cfg"] as? J ?? [:]; on = c["on"] as? Bool ?? false; price = (c["price"] as? NSNumber).map { "\($0.intValue)" } ?? ""; pay = c["pay"] as? String ?? ""
    }
    private func run(_ a: String, _ b: J) async -> Bool { let r = await acc.admin(a, b); error = r["ok"] as? Bool == true ? nil : r["e"] as? String == "net" ? Acc.offline : Acc.text(r); return error == nil }
}
/// تفعيل اشتراك مستخدم بأي مدة وأي عدد
struct SubEditSheet: View {
    @Environment(Account.self) private var acc
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss
    let id: Int, name: String, now: SubInfo; let done: () async -> Void
    @State private var days = "30"
    @State private var open = false
    @State private var limit = ""
    @State private var error: String?
    @State private var busy = false
    @State private var ask = false
    var body: some View {
        ScrollView { VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 0) { Text("اشتراك \(name)").font(.cairo(21, .black)); Text(now.state).font(.cairo(14, .medium)).foregroundStyle(Color.mute) }
            Text("المدة من اليوم").font(.cairo(15, .extra))
            Flow(gap: 7) { ForEach([("1", "يوم"), ("7", "أسبوع"), ("30", "شهر"), ("90", "3 شهور"), ("365", "سنة")], id: \.0) { k, t in Chip(text: t, on: !open && days == k, act: { days = k; open = false }) { EmptyView() } }; Chip(text: "بدون نهاية", on: open, act: { open = true }) { EmptyView() } }
            if !open { NumField(label: "عدد الأيام", hint: "30", text: $days) }
            NumField(label: "أقصى عدد منتجات", hint: "مفتوح", text: $limit); Text("اترك العدد فارغاً ليكون مفتوحاً.").font(.cairo(12.5, .medium)).foregroundStyle(Color.mute)
            ErrorLine(text: error)
            BigButton(text: now.active ? "حفظ الاشتراك" : "تفعيل الاشتراك", busy: busy) { if !open, (Int(days) ?? 0) < 1 { error = Acc.text(["e": "sub_days"]) } else { Task { await run("sub_set", ["id": id, "days": open ? "" : days, "limit": limit]) } } }
            if now.active { Button { ask = true } label: { Text("إلغاء الاشتراك").font(.cairo(15, .extra)).foregroundStyle(Color(hex: 0xb42318)).frame(maxWidth: .infinity, minHeight: 44).contentShape(.rect) }.buttonStyle(.plain) }
        }.foregroundStyle(Color.ink).padding(20).padding(.top, 10) }.scrollDismissesKeyboard(.interactively).background(Color.bg).onAppear { limit = now.limit.map(String.init) ?? ""; open = now.active && now.until == nil }
        .alert("إلغاء الاشتراك", isPresented: $ask) { Button("تأكيد", role: .destructive) { Task { await run("fast_off", ["id": id]) } }; Button("رجوع", role: .cancel) {} } message: { Text("ستعود منتجات «\(name)» إلى التتبع العادي.") }
    }
    private func run(_ a: String, _ b: J) async { busy = true; defer { busy = false }; let r = await acc.admin(a, b); guard r["ok"] as? Bool == true else { error = r["e"] as? String == "net" ? Acc.offline : Acc.text(r); return }; app.say("تم التنفيذ"); await done(); dismiss() }
}

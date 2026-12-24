import SwiftUI

struct ListItem: Codable, Identifiable, Hashable { var p: Product; var qty = 1; var done = false; var id: String { p.id } }

/// إجمالي القايمة في متجر واحد
struct StoreSum: Identifiable, Hashable {
    let id: String
    var total = 0.0
    var have: [String: Product] = [:]     // رقم منتج القايمة ← نفس المنتج في المتجر ده
    var missing: [ListItem] = []
}
/// الحسبة لوحدها عشان تتختبر: المتاجر مترتبة بالأقل نواقص وبعدين الأرخص، + إجمالي لو كل منتج من أرخص متجر
func shopSums(_ list: [ListItem], offers: [String: [Product]], stores: [String]) -> (sums: [StoreSum], split: Double, splitStores: Set<String>, none: [ListItem]) {
    let open = list.filter { !$0.done }, live = Set(stores)
    var sums = Dictionary(uniqueKeysWithValues: stores.map { ($0, StoreSum(id: $0)) }), split = 0.0, used = Set<String>(), none: [ListItem] = []
    for i in open {
        var best: [String: Product] = [:]
        for x in offers[i.id] ?? [i.p] where live.contains(x.store) && stocked(x) { if best[x.store].map({ x.price < $0.price }) ?? true { best[x.store] = x } }
        guard let m = best.values.min(by: { ($0.price, $0.store) < ($1.price, $1.store) }) else { none.append(i); continue }
        split += m.price * Double(i.qty); used.insert(m.store)
        for s in stores { if let x = best[s] { sums[s]!.total += x.price * Double(i.qty); sums[s]!.have[i.id] = x } else { sums[s]!.missing.append(i) } }
    }
    let r = sums.values.filter { !$0.have.isEmpty }.sorted { ($0.missing.count, $0.total, $0.id) < ($1.missing.count, $1.total, $1.id) }
    return (r, split, used, none)
}

extension AppState {
    func saveList() { Disk.save(list, "list"); changed() }
    func addToList(_ p: Product) {
        // نفس المنتج من متجر تاني = نفس السطر، بنزود الكمية بس
        if let i = list.firstIndex(where: { $0.id == p.id || (offers[$0.id] ?? []).contains { $0.id == p.id } }) { list[i].qty += 1; list[i].done = false; say("الكمية بقت \(list[i].qty) في قايمة المشتريات 🛒") }
        else { var q = p; q.best = []; list.append(ListItem(p: q)); if let g = groups[p.id], !g.isEmpty { offers[p.id] = g }; say("اتضاف لقايمة المشتريات 🛒"); Task { await loadOffers(only: [p.id]) } }
        saveList()
    }
    func setQty(_ id: String, _ q: Int) { guard let i = list.firstIndex(where: { $0.id == id }) else { return }; if q < 1 { list.remove(at: i); offers[id] = nil } else { list[i].qty = q }; saveList() }
    func toggleDone(_ id: String) { guard let i = list.firstIndex(where: { $0.id == id }) else { return }; list[i].done.toggle(); saveList() }
    /// الأسعار دلوقتي في كل المتاجر. لو طلب فشل بنسيب آخر سعر معانا
    func loadOffers(only: [String]? = nil) async {
        let ids = only ?? list.map(\.id); guard !ids.isEmpty else { return }
        var mine: [String: Product] = [:]
        for i in stride(from: 0, to: ids.count, by: 40) { if let r = try? await API.products(Array(ids[i..<min(i + 40, ids.count)])) { for p in r { mine[p.id] = p } } }
        for i in stride(from: 0, to: ids.count, by: 6) {
            await withTaskGroup(of: (String, [Product]?).self) { g in
                for id in ids[i..<min(i + 6, ids.count)] { g.addTask { (id, try? await API.compare(id)) } }
                for await (id, r) in g {
                    if var r { if let m = mine[id] { r.removeAll { $0.id == id }; r.append(m) }; if !r.isEmpty { offers[id] = r } } else if let m = mine[id], offers[id] == nil { offers[id] = [m] }
                }
            }
        }
        var one: [ListItem] = []      // نفس المنتج من متجرين = سطر واحد
        for i in list { if let k = one.firstIndex(where: { o in (offers[o.id] ?? []).contains { $0.id == i.id } }) { one[k].qty += i.qty } else { one.append(i) } }
        if one.count != list.count { list = one; saveList() }
        let keep = Set(list.map(\.id)); offers = offers.filter { keep.contains($0.key) }
        Disk.save(offers, "offers")
    }
    // لصور المراجعة بس
    func seed() async {
        func f(_ q: String, _ n: Int) async -> [Product] { ((try? await API.feed("search?q=\(API.enc(q))&sort=rel&limit=\(n)&offset=0")) ?? []).map { var p = $0; p.best = []; return p } }
        if cmp.isEmpty { await refreshHome() }
        let x = await f("قهوة", 4)
        let mol = ((try? await API.products(["noon_minutes:Z4511A400F5CE1B36996EZ-1", "breadfast:42373819", "spinneys:461487", "breadfast:1018754", "breadfast:1018625"])) ?? [])
        favs = mol + x.enumerated().map { var p = $1; if $0 == 1 { p.price += 15 }; return p }; if x.count > 2 { muted = [x[2].id] }
        fam = [:]; bases = [:]; await loadFam()
        if x.count > 3 {
            func n(_ k: Note.Kind, _ p: Product, _ o: Double, _ h: Double, _ s: String = "carrefour") -> Note { Note(kind: k, src: p.id, open: p.id, title: p.title, image: p.image, store: k == .cheaper ? s : p.store, from: p.store, price: p.price, old: o, at: .now - h * 3600, read: h > 5) }
            notes = [n(.drop, x[1], x[1].price + 15, 0.4), n(.cheaper, x[0], x[0].price + 6.5, 2, x[0].store == "carrefour" ? "hyperone" : "carrefour"), n(.back, x[3], x[3].price, 27)]
            Disk.save(notes, "notes")
        }
        list = []
        for q in ["لبن جهينة كامل الدسم 1 لتر", "زيت كريستال", "ارز الضحى", "شاي ليبتون", "تونة صن شاين"] { if let p = (await f(q, 20)).first(where: { (cmp[$0.id]?.0 ?? 0) >= 3 }) { list.append(ListItem(p: p, qty: q.hasPrefix("لبن") ? 2 : 1)) } }
        await loadOffers()
    }
}

struct ShopList: View {
    @Environment(AppState.self) private var app
    @State private var adding = false
    @State private var open: String?
    @State private var busy = false
    var body: some View {
        let r = shopSums(app.list, offers: app.offers, stores: app.liveStores.map(\.id))
        let left = app.list.filter { !$0.done }.count
        VStack(alignment: .leading, spacing: 14) {
            Button { adding = true } label: {
                HStack(spacing: 8) { Image(systemName: "magnifyingglass").font(.system(size: 15, weight: .bold)); Text("ضيف طلبات للقايمة").font(.cairo(15, .black)) }
                    .foregroundStyle(.white).frame(maxWidth: .infinity).frame(height: 50).background(Color(hex: 0xe8501a), in: .rect(cornerRadius: 14))
            }.buttonStyle(Press())
            if app.list.isEmpty { EmptyBox(icon: "🛒", text: "اكتب طلبات البيت،\nونقولك القايمة كلها بكام في كل متجر\nوإيه الناقص عنده.") }
            else {
                if !r.sums.isEmpty { totals(r, left) }
                if !r.none.isEmpty { Text("مش متوفر دلوقتي في أي متجر: \(r.none.map(\.p.title).joined(separator: "، "))").font(.cairo(12.5)).foregroundStyle(Color(hex: 0x92400e)).padding(12).frame(maxWidth: .infinity, alignment: .leading).background(Color(hex: 0xfff7e6), in: .rect(cornerRadius: 12)) }
                HStack { Text("القايمة").font(.cairo(17, .black)); Spacer(); if app.list.contains(where: \.done) { Button("شيل اللي اتشترى") { withAnimation { app.list.removeAll(where: \.done); app.saveList() } }.font(.cairo(13, .extra)).foregroundStyle(Color(hex: 0xb42318)).frame(minHeight: 44) } }
                VStack(spacing: 0) { ForEach(app.list) { i in if i.id != app.list.first?.id { Divider().overlay(Color(hex: 0xf2f3f5)) }; row(i) } }
                    .background(.white, in: .rect(cornerRadius: 18)).overlay(RoundedRectangle(cornerRadius: 18).stroke(Color(hex: 0xeef1f5)))
            }
        }.foregroundStyle(Color.ink)
        .task { busy = true; await app.loadOffers(); busy = false }
        .sheet(isPresented: $adding) { AddSheet().environment(app).environment(\.layoutDirection, .rightToLeft).presentationDragIndicator(.visible) }
    }

    @ViewBuilder private func totals(_ r: (sums: [StoreSum], split: Double, splitStores: Set<String>, none: [ListItem]), _ left: Int) -> some View {
        HStack(spacing: 8) { Text("القايمة بكام في كل متجر؟").font(.cairo(17, .black)); if busy { ProgressView().controlSize(.small) } }
        VStack(spacing: 0) {
            ForEach(r.sums) { s in
                let full = s.missing.isEmpty && r.none.isEmpty, top = s.id == r.sums.first?.id
                if !top { Divider().overlay(Color(hex: 0xf2f3f5)) }
                Button { withAnimation(.snappy(duration: 0.22)) { open = open == s.id ? nil : s.id } } label: {
                    HStack(spacing: 10) {
                        StoreLogo(store: app.store(s.id), size: 34)
                        VStack(alignment: .leading, spacing: 0) {
                            HStack(spacing: 6) { Text(app.store(s.id).name).font(.cairo(15, .black)); if top && full { Text("الأرخص").font(.cairo(11, .extra)).foregroundStyle(.white).padding(.horizontal, 8).background(Color(hex: 0x0b7a43), in: .capsule) } }
                            Text(s.missing.isEmpty ? "✓ كل الطلبات عنده" : "عنده \(s.have.count) من \(s.have.count + s.missing.count)").font(.cairo(12, .extra)).foregroundStyle(s.missing.isEmpty ? Color(hex: 0x0b7a43) : Color(hex: 0xb45309))
                        }
                        Spacer(minLength: 4)
                        Text("\(money(s.total)) ج").font(.cairo(18, .black))
                        Image(systemName: "chevron.down").font(.system(size: 12, weight: .bold)).foregroundStyle(Color.mute).rotationEffect(.degrees(open == s.id ? 180 : 0))
                    }.padding(.horizontal, 14).frame(minHeight: 62).contentShape(.rect)
                }.buttonStyle(.plain).accessibilityElement(children: .combine).accessibilityAddTraits(.isButton)
                if open == s.id { detail(s) }
            }
        }.background(.white, in: .rect(cornerRadius: 18)).overlay(RoundedRectangle(cornerRadius: 18).stroke(Color(hex: 0xeef1f5)))
        if r.splitStores.count > 1 {
            let full = r.sums.first { $0.missing.isEmpty }
            VStack(alignment: .leading, spacing: 2) {
                Text("لو جبت كل حاجة من أرخص متجر ليها: \(money(r.split)) ج").font(.cairo(14, .black)).foregroundStyle(Color(hex: 0x0b7a43))
                Text("هتطلب من \(r.splitStores.count == 2 ? "متجرين" : "\(r.splitStores.count) متاجر"): \(r.splitStores.map { app.store($0).name }.sorted().joined(separator: "، "))" + (full.map { $0.total - r.split > 0.5 ? " · أوفر بـ \(money($0.total - r.split)) ج من \(app.store($0.id).name)" : "" } ?? "")).font(.cairo(12.5, .medium)).foregroundStyle(Color(hex: 0x374151))
            }.padding(12).frame(maxWidth: .infinity, alignment: .leading).background(Color(hex: 0xe7f6ee), in: .rect(cornerRadius: 14))
        }
        Text("الإجمالي من غير مصاريف التوصيل. «ناقص» معناه إننا مش لاقيين نفس المنتج عند المتجر، وممكن يكون عنده بديل.").font(.cairo(12, .medium)).foregroundStyle(Color.mute)
    }
    private func detail(_ s: StoreSum) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(app.list.filter { s.have[$0.id] != nil && !$0.done }) { i in
                let x = s.have[i.id]!
                NavigationLink(value: Route.product(x)) {
                    HStack(spacing: 8) { Text(i.qty > 1 ? "\(i.qty) × \(i.p.title)" : i.p.title).font(.cairo(12.5)).lineLimit(1); Spacer(minLength: 6); Text("\(money(x.price * Double(i.qty))) ج").font(.cairo(13, .black)); Image(systemName: "chevron.forward").font(.system(size: 10, weight: .bold)).foregroundStyle(Color.mute) }.frame(minHeight: 44).contentShape(.rect)
                }.buttonStyle(.plain)
            }
            ForEach(s.missing) { i in HStack { Text(i.p.title).font(.cairo(12.5)).lineLimit(1); Spacer(minLength: 6); Text("ناقص").font(.cairo(12, .extra)).foregroundStyle(Color(hex: 0xb45309)) }.frame(minHeight: 36).foregroundStyle(Color.mute) }
        }.padding(.horizontal, 14).padding(.vertical, 6).background(Color(hex: 0xfafbfc))
    }
    private func row(_ i: ListItem) -> some View {
        HStack(spacing: 10) {
            Button { withAnimation { app.toggleDone(i.id) } } label: { Image(systemName: i.done ? "checkmark.circle.fill" : "circle").font(.system(size: 24)).foregroundStyle(i.done ? Color(hex: 0x0b7a43) : Color(hex: 0xb6bcc8)).frame(width: 40, height: 44).contentShape(.rect) }.buttonStyle(Press()).accessibilityLabel(i.done ? "رجّعه للقايمة" : "اتشترى")
            NavigationLink(value: Route.product(i.p)) {
                HStack(spacing: 10) {
                    Pic(url: app.picture(i.p, app.offers[i.id]), size: 24).frame(width: 50, height: 50)
                    VStack(alignment: .leading, spacing: 1) { Text(i.p.title).font(.cairo(13)).strikethrough(i.done).lineLimit(2).multilineTextAlignment(.leading); Text(where_(i)).font(.cairo(11.5, .medium)).foregroundStyle(Color.mute).lineLimit(1) }
                    Spacer(minLength: 0)
                }.contentShape(.rect)
            }.buttonStyle(.plain).opacity(i.done ? 0.5 : 1)
            HStack(spacing: 0) {
                Button { withAnimation { app.setQty(i.id, i.qty - 1) } } label: { Image(systemName: i.qty > 1 ? "minus" : "trash").font(.system(size: 13, weight: .bold)).foregroundStyle(i.qty > 1 ? Color.ink : Color(hex: 0xb42318)).frame(width: 36, height: 44).contentShape(.rect) }.accessibilityLabel(i.qty > 1 ? "قلل الكمية" : "شيل من القايمة")
                Text("\(i.qty)").font(.cairo(14, .black)).frame(minWidth: 18)
                Button { app.setQty(i.id, i.qty + 1) } label: { Image(systemName: "plus").font(.system(size: 13, weight: .bold)).frame(width: 36, height: 44).contentShape(.rect) }.accessibilityLabel("زود الكمية")
            }.buttonStyle(.plain).background(Color.bg, in: .capsule)
        }.padding(.horizontal, 10).padding(.vertical, 8)
    }
    private func where_(_ i: ListItem) -> String {
        let live = Set(app.liveStores.map(\.id)), s = Set((app.offers[i.id] ?? [i.p]).filter { live.contains($0.store) && stocked($0) }.map(\.store))
        return s.isEmpty ? "غير متوفر دلوقتي" : s.count == 1 ? "في \(app.store(s.first!).name) بس" : s.count == 2 ? "في متجرين" : "في \(s.count) متاجر"
    }
}

/// بحث وإضافة سريعة — اللي ليه مقارنة بين المتاجر بيظهر الأول
struct AddSheet: View {
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var q = ""
    @State private var rows: [Product] = []
    @State private var state = 0        // ٠ مستني، ١ بيدور، ٢ خلص، ٣ مشكلة نت
    @FocusState private var focus: Bool
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").font(.system(size: 16, weight: .bold)).foregroundStyle(Color.brand)
                    TextField("", text: $q, prompt: Text("لبن، رز، زيت…").foregroundStyle(Color.mute)).font(.cairo(16)).submitLabel(.search).focused($focus).autocorrectionDisabled()
                    if !q.isEmpty { Button { q = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Color(hex: 0x9ca3af)).frame(width: 32, height: 44) }.accessibilityLabel("امسح البحث") }
                }.padding(.horizontal, 14).frame(height: 48).background(.white, in: .rect(cornerRadius: 14)).overlay(RoundedRectangle(cornerRadius: 14).stroke(Color(hex: 0xe6ddd1), lineWidth: 1.5))
                Button("تم") { dismiss() }.font(.cairo(16, .black)).foregroundStyle(Color(hex: 0xd9480f)).frame(minWidth: 44, minHeight: 44)
            }.padding(16).padding(.top, 8)
            ScrollView {
                LazyVStack(spacing: 8) {
                    if state == 3 { EmptyBox(icon: "📡", text: "حصلت مشكلة في الاتصال", button: "جرّب تاني") { Task { await find() } } }
                    else if state == 2 && rows.isEmpty { EmptyBox(icon: "🤷‍♂️", text: "مفيش منتج بالاسم دا — جرّب كلمة أقصر") }
                    else if state == 1 && rows.isEmpty { ProgressView().padding(40) }
                    ForEach(rows) { p in
                        let g = (app.groups[p.id] ?? []).filter(app.available), b = g.min { $0.price < $1.price } ?? p, k = Set(g.map(\.store)).count
                        let n = app.list.first { i in i.id == p.id || (app.groups[p.id] ?? []).contains { $0.id == i.id } }?.qty ?? 0
                        Button { app.addToList(p) } label: {
                            HStack(spacing: 10) {
                                Pic(url: app.picture(p), size: 26).frame(width: 56, height: 56)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(p.title).font(.cairo(13)).lineLimit(2).multilineTextAlignment(.leading)
                                    HStack(spacing: 6) { Text("\(money(b.price)) ج").font(.cairo(14, .black)); Text(app.store(b.store).name).font(.cairo(11.5, .extra)).foregroundStyle(Color.mute).fixedSize(); if k > 1 { Text(k == 2 ? "الأرخص من متجرين" : "الأرخص من \(k) متاجر").font(.cairo(11.5, .extra)).foregroundStyle(Color(hex: 0x0b7a43)).lineLimit(1).minimumScaleFactor(0.8) } }
                                }
                                Spacer(minLength: 0)
                                Group { if n > 0 { Text("\(n)").font(.cairo(15, .black)).foregroundStyle(.white) } else { Image(systemName: "plus").font(.system(size: 15, weight: .bold)).foregroundStyle(Color(hex: 0xc2410c)) } }.frame(width: 36, height: 36).background(n > 0 ? Color(hex: 0x0b7a43) : Color(hex: 0xfff0e8), in: .circle)
                            }.foregroundStyle(Color.ink).padding(10).background(.white, in: .rect(cornerRadius: 16)).contentShape(.rect)
                        }.buttonStyle(Press()).sensoryFeedback(.selection, trigger: n).accessibilityElement(children: .combine).accessibilityAddTraits(.isButton)
                    }
                }.padding(.horizontal, 16).padding(.bottom, 20)
            }.scrollDismissesKeyboard(.immediately)
        }.background(Color.bg).onAppear { focus = true }
        .task(id: q) { try? await Task.sleep(for: .milliseconds(350)); if !Task.isCancelled { await find() } }
    }
    private func find() async {
        let s = q.trimmingCharacters(in: .whitespaces); guard s.count > 1 else { rows = []; state = 0; return }
        state = 1
        do {
            let live = Set(app.liveStores.map(\.id))
            let r = try await API.feed("search?q=\(API.enc(s))&sort=rel&limit=40&offset=0").filter { live.contains($0.store) && $0.price >= 1 }
            if Task.isCancelled { return }
            var seen = Set<String>(); let u = r.filter { seen.insert($0.id).inserted }
            let two = u.filter { app.cmp[$0.id] != nil }
            for i in stride(from: 0, to: min(two.count, 24), by: 8) { await withTaskGroup(of: Void.self) { g in for p in two[i..<min(i + 8, two.count, 24)] { g.addTask { await app.loadGroup(p.id) } } } }
            if Task.isCancelled { return }
            var had = Set<String>()       // نفس المنتج من كذا متجر بيظهر مرة واحدة
            rows = (two + u.filter { app.cmp[$0.id] == nil }).filter { p in if had.contains(p.id) { return false }; had.insert(p.id); (app.groups[p.id] ?? []).forEach { had.insert($0.id) }; return true }; state = 2
        } catch { if !Task.isCancelled { state = 3; rows = [] } }
    }
}

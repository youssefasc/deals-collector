import SwiftUI
import Charts

struct ProductView: View {
    @Environment(AppState.self) private var app
    @Environment(\.openURL) private var open
    let id: String
    @State var p: Product?
    @State private var full = false
    @State private var missing = false
    @State private var hist: [PricePoint] = []
    @State private var group: [Product] = []
    @State private var similar: [Product] = []
    @State private var live: (String, Bool)?

    var body: some View {
        ScrollView {
            if let p { content(p) } else if missing { EmptyBox(icon: "🤷‍♂️", text: "المنتج مش موجود أو اتشال", button: "شوف العروض") { app.openDeals { _ in } } } else { Skeleton(height: 520).padding(16) }
        }
        .background(Color.bg).defaultScrollAnchor(Shot.bottom ? .bottom : .top)
        .safeAreaInset(edge: .bottom) { if let p { buyBar(p) } }
        .navigationBarTitleDisplayMode(.inline).toolbar(.hidden, for: .tabBar)
        .toolbar {
            if let p {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    ShareLink(item: shareURL(id), message: Text(p.title)) { Image(systemName: "square.and.arrow.up") }.accessibilityLabel("مشاركة")
                }
            }
        }
        .task { await load() }
    }

    private func load() async {
        async let a = API.product(id), h = API.history(id), g = API.compare(id)
        do { if let r = try await a { p = r; full = true } else { missing = p == nil } } catch { if p == nil { missing = true } }
        hist = (try? await h) ?? []
        let gg = ((try? await g) ?? []).filter { $0.price > 0 }
        if gg.count > 1, gg.contains(where: { $0.store != p?.store }) { group = gg.sorted { (app.available($0) ? 0 : 1, $0.price) < (app.available($1) ? 0 : 1, $1.price) } }
        guard let q = p else { return }
        if q.store == "breadfast" { await check(q) }
        if let c = q.category, !c.isEmpty {
            let ids = app.liveStores.map(\.id).joined(separator: ",")
            if let r = try? await API.feed("deals_feed?select=\(API.cols)&category=eq.\(c)&discount_pct=gte.15&order=score.desc.nullslast&limit=12&store=in.(\(ids))") { similar = cheapTop(r, ok: okDisc).filter { $0.id != id } }
        }
    }
    private func check(_ q: Product) async {
        let n = app.store(q.store).name
        live = ("⏳ بنتأكد من السعر دلوقتي على \(n)…", true)
        guard let r = await API.live(id), r.ok else { live = app.checked[q.store].map { ("✅ السعر متأكد منه على \(n) \(ago($0))", true) }; return }
        guard r.found == true, r.in_stock == true, let pr = r.price else { live = ("⚠️ المنتج ده مش متوفر دلوقتي على \(n)", false); return }
        if abs(pr - q.price) < 0.01 && (r.list != nil) == ((q.listPrice ?? 0) > q.price) { live = ("✅ اتأكدنا من السعر دلوقتي على \(n)", true) }
        else { p?.price = pr; p?.listPrice = r.list; live = ("⚠️ السعر اتغير على \(n): بقى \(fmt(pr)) ج" + (r.list == nil ? " (العرض خلص)" : ""), false) }
    }

    private var picture: String? { // صور هايبر وان أوضح — نفس قاعدة الموقع
        if p?.store != "hyperone", let h = group.first(where: { $0.store == "hyperone" })?.image { return h }
        return p.flatMap { app.picture($0, group) }
    }
    @ViewBuilder private func content(_ p: Product) -> some View {
        let lp = p.listPrice ?? 0
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                Pic(url: picture, px: 1000, size: 80).padding(16).frame(height: 300).frame(maxWidth: .infinity).background(.white, in: .rect(cornerRadius: 18)).overlay(RoundedRectangle(cornerRadius: 18).stroke(Color(hex: 0xf0f1f4)))
                    .overlay(alignment: .topLeading) { if p.pct > 0 { Text("-\(p.pct)%").font(.cairo(15, .black)).environment(\.layoutDirection, .leftToRight).padding(.horizontal, 12).padding(.vertical, 2).foregroundStyle(.white).background(Color.dark, in: .capsule).padding(12) } }
                StoreTag(id: p.store, size: 13)
                Text(p.title).font(.cairo(18, .extra)).textSelection(.enabled).accessibilityAddTraits(.isHeader)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(fmt(p.price)).font(.cairo(32, .black)) + Text(" ج.م").font(.cairo(14)).foregroundStyle(Color.mute)
                    if lp > p.price { Text(fmt(lp)).strikethrough().font(.cairo(16)).foregroundStyle(Color(hex: 0x8a93a3)); Text("وفّر \(fmt(lp - p.price)) ج").font(.cairo(13, .extra)).padding(.horizontal, 10).padding(.vertical, 1).foregroundStyle(Color(hex: 0x3d2f00)).background(Color(hex: 0xffe066), in: .capsule) }
                }
                if let u = unitPrice(p.title, p.price) { Text(u).font(.cairo(14)).foregroundStyle(Color.mute) }
                if let (t, ok) = live { Text(t).font(.cairo(14)).foregroundStyle(ok ? Color(hex: 0x15803d) : Color(hex: 0xb91c1c)).padding(12).frame(maxWidth: .infinity, alignment: .leading).background(ok ? Color(hex: 0xecfdf5) : Color(hex: 0xfef2f2), in: .rect(cornerRadius: 12)) }
                HStack(spacing: 8) {
                    let on = app.isFav(id), n = app.list.first { $0.id == id }?.qty ?? 0
                    act(on ? "في منتجاتي" : "ضيف لمنتجاتي", on ? "checkmark" : "plus", on) { app.toggleFav(p) }
                    if app.feature("list") { act(n > 0 ? "في القايمة (\(n))" : "قايمة المشتريات", n > 0 ? "cart.fill" : "cart.badge.plus", n > 0) { app.addToList(p) } }
                }
                if !group.isEmpty, app.feature("compare") { compare }
                verdict(p)
                HStack(spacing: 8) { kv("أقل سعر", fmt(p.lowPrice)); kv("أعلى سعر", fmt(p.highPrice)); kv("قوة اللقطة", fmt(p.score ?? 0)) }
                Text("📈 تاريخ السعر").font(.cairo(15, .black)).padding(.top, 4)
                chart
                if full { Text([p.lastChange.map { "آخر تغيير في السعر " + ago(parseDate($0)) }, p.firstSeen.map { "بنتابعه " + ago(parseDate($0)) }].compactMap { $0 }.joined(separator: " · ")).font(.cairo(12, .medium)).foregroundStyle(Color.mute) }
            }.padding(14).background(.white, in: .rect(cornerRadius: 20)).padding(.horizontal, 16).padding(.top, 8)
            if !similar.isEmpty { Text("عروض شبهه").font(.cairo(19, .black)).padding(.horizontal, 16).padding(.top, 22).padding(.bottom, 10); Rail(rows: similar) }
        }.foregroundStyle(Color.ink).padding(.bottom, 20)
    }
    private func act(_ t: String, _ icon: String, _ on: Bool, _ f: @escaping () -> Void) -> some View {
        Button(action: f) {
            HStack(spacing: 6) { Image(systemName: icon).font(.system(size: 14, weight: .bold)); Text(t).font(.cairo(14, .extra)).lineLimit(1).minimumScaleFactor(0.75) }
                .foregroundStyle(on ? Color(hex: 0x0b7a43) : Color(hex: 0xc2410c)).padding(.horizontal, 8).frame(maxWidth: .infinity).frame(height: 46)
                .background(on ? Color(hex: 0xe7f6ee) : Color(hex: 0xfff0e8), in: .rect(cornerRadius: 13))
        }.buttonStyle(Press()).sensoryFeedback(.selection, trigger: on)
    }
    private var compare: some View {
        let av = group.filter(app.available), mn = av.first?.price ?? 0
        return VStack(spacing: 0) {
            Text("نفس المنتج في \(group.count == 2 ? "متجرين" : "\(group.count) متاجر")").font(.cairo(13, .extra)).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 12).padding(.vertical, 8).background(Color(hex: 0xfafbfc))
            ForEach(group) { x in
                Divider().overlay(Color(hex: 0xf2f3f5))
                let row = HStack(spacing: 8) {
                    StoreTag(id: x.store)
                    Spacer(minLength: 4)
                    if app.available(x) {
                        if av.count > 1 { if x.price <= mn + 0.009 { Text("الأرخص").font(.cairo(11, .extra)).foregroundStyle(.white).padding(.horizontal, 8).background(Color(hex: 0x0b7a43), in: .capsule) } else { Text("+\(fmt(x.price - mn)) ج").font(.cairo(11)).foregroundStyle(Color(hex: 0xb42318)) } }
                        Text("\(fmt(x.price)) ج").font(.cairo(15, .black)).foregroundStyle(Color.ink)
                    } else { Text("غير متوفر").font(.cairo(13, .extra)).foregroundStyle(Color.mute) }
                    Text(x.id == id ? "إنت هنا" : ago(max(app.checked[x.store] ?? .distantPast, parseDate(x.lastSeen) ?? .distantPast))).font(.cairo(11, .medium)).foregroundStyle(Color.mute).frame(minWidth: 52, alignment: .trailing)
                }.padding(.horizontal, 12).frame(minHeight: 46).background(x.id == id ? Color(hex: 0xfff7f2) : .white).contentShape(.rect)
                if x.id == id { row } else { NavigationLink(value: Route.product(x)) { row }.buttonStyle(.plain) }
            }
            if group.contains(where: { $0.store == "talabat" }) { Text("أسعار طلبات ممكن تختلف شوية حسب منطقتك").font(.cairo(11, .medium)).foregroundStyle(Color.mute).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 12).padding(.vertical, 6).background(Color(hex: 0xfafbfc)) }
        }.clipShape(.rect(cornerRadius: 14)).overlay(RoundedRectangle(cornerRadius: 14).stroke(Color(hex: 0xeceef2)))
    }
    private func verdict(_ p: Product) -> some View {
        let low = p.lowPrice ?? 0, hi = p.highPrice ?? 0
        let (t, bg, fg): (String, UInt, UInt) = !full ? ("… بنحلل السعر", 0xf1f3f7, 0x374151)
            : p.fake ? ("⚠️ الخصم دا مشكوك فيه — السعر كان أقل من كدا قبل كدا.", 0xfff4d6, 0x8a4b00)
            : hist.count < 2 ? ("🆕 لسه بادئين نتابع سعر المنتج دا — هنقولك أول ما يتغير.", 0xf1f3f7, 0x374151)
            : low > 0 && p.price <= low && hi > p.price ? ("✅ دا أقل سعر سجلناه للمنتج — لقطة حقيقية.", 0xe7f6ee, 0x0b7a43)
            : low > 0 && p.price <= low * 1.05 ? ("✅ السعر قريب جداً من أقل سعر سجلناه.", 0xe7f6ee, 0x0b7a43)
            : ("ℹ️ سعر عادي — ممكن يستاهل تستنى نزول.", 0xf1f3f7, 0x374151)
        return Text(t).font(.cairo(14, .extra)).foregroundStyle(Color(hex: fg)).padding(.horizontal, 14).padding(.vertical, 10).frame(maxWidth: .infinity, alignment: .leading).background(Color(hex: bg), in: .rect(cornerRadius: 14))
    }
    private func kv(_ k: String, _ v: String) -> some View { VStack(spacing: 0) { Text(k).font(.cairo(11.5, .medium)).foregroundStyle(Color.mute); Text(v.isEmpty ? "—" : v).font(.cairo(15, .black)) }.frame(maxWidth: .infinity).padding(.vertical, 8).background(Color.bg, in: .rect(cornerRadius: 12)).accessibilityElement(children: .combine) }
    @ViewBuilder private var chart: some View {
        if hist.count < 2 { Text("لسه بنجمع تاريخ السعر للمنتج دا").font(.cairo(13)).foregroundStyle(Color.mute).frame(maxWidth: .infinity, minHeight: 70).background(Color.bg, in: .rect(cornerRadius: 14)) }
        else {
            let ys = hist.map(\.price), lo = (ys.min() ?? 0) * 0.97, hi = (ys.max() ?? 1) * 1.03, pts = hist.map { ($0.at, $0.price) } + [(Date.now, ys.last ?? 0)]
            Chart(Array(pts.enumerated()), id: \.offset) { _, x in
                AreaMark(x: .value("التاريخ", x.0), yStart: .value("السعر", lo), yEnd: .value("السعر", x.1)).interpolationMethod(.stepEnd).foregroundStyle(LinearGradient(colors: [Color.brand.opacity(0.2), Color.brand.opacity(0)], startPoint: .top, endPoint: .bottom))
                LineMark(x: .value("التاريخ", x.0), y: .value("السعر", x.1)).interpolationMethod(.stepEnd).foregroundStyle(Color.brand).lineStyle(.init(lineWidth: 2.5))
            }
            .chartYScale(domain: lo...max(hi, lo + 1))
            .chartYAxis { AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { v in AxisGridLine(); AxisValueLabel { Text(fmt(v.as(Double.self))).font(.cairo(11)) } } }
            .chartXAxis { AxisMarks(values: .automatic(desiredCount: 4)) { v in AxisValueLabel { if let d = v.as(Date.self) { Text(d, format: .dateTime.day().month(.defaultDigits).locale(Locale(identifier: "en_GB"))).font(.cairo(11)) } } } }
            .frame(height: 190).padding(12).background(Color.bg, in: .rect(cornerRadius: 14)).environment(\.layoutDirection, .leftToRight)
        }
    }
    private func buyBar(_ p: Product) -> some View {
        Button { if let u = p.url.flatMap({ URL(string: $0) ?? URL(string: $0.addingPercentEncoding(withAllowedCharacters: .urlFragmentAllowed) ?? "") }) { open(u) } } label: {
            HStack(spacing: 8) { if full { Image(systemName: "cart.fill") } else { ProgressView().tint(.white) }; Text("اشتري من \(app.store(p.store).name)").font(.cairo(16, .black)); Text("\(fmt(p.price)) ج").font(.cairo(14)) }
                .foregroundStyle(.white).frame(maxWidth: .infinity).frame(height: 52).background(Color(hex: 0xe8501a), in: .rect(cornerRadius: 16))
        }.buttonStyle(Press()).disabled(p.url == nil).padding(.horizontal, 16).padding(.vertical, 8).background(.white)
    }
}

import SwiftUI

enum MyTab: String, CaseIterable { case items, drops, notes }

/// تاب «منتجاتي»: المتابعة والإشعارات في حتة، وقايمة المشتريات في حتة
struct MyView: View {
    @Environment(AppState.self) private var app
    var body: some View {
        @Bindable var app = app
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                PageHead(a: "", b: "منتجاتي", sub: app.showList ? "طلبات البيت وإجماليها في كل متجر" : "بنتابع أسعارها ونبلغك بأي نزول")
                if app.feature("list") { HStack(spacing: 4) { seg("بتابعها", "bell.fill", false); seg("قايمة المشتريات", "cart.fill", true) }
                    .padding(4).background(.white, in: .rect(cornerRadius: 15)).overlay(RoundedRectangle(cornerRadius: 15).stroke(Color(hex: 0xe3e6ec))) }
                if app.showList { ShopList() } else { tracked }
            }.padding(16)
        }.background(alignment: .top) { HeaderBG().frame(height: 200).ignoresSafeArea() }.background(Color.bg).toolbar(.hidden, for: .navigationBar).defaultScrollAnchor(Shot.bottom ? .bottom : .top)
        .task { await app.loadFam() }
        .refreshable { if app.showList { await app.loadOffers(full: true) } else { await app.loadFam(full: true); await FavWatch.check(); app.loadNotes() } }
    }
    private func seg(_ t: String, _ icon: String, _ v: Bool) -> some View {
        let on = app.showList == v
        return Button { withAnimation(.snappy(duration: 0.2)) { app.showList = v } } label: {
            HStack(spacing: 6) { Image(systemName: icon).font(.system(size: 13)); Text(t).font(.cairo(14, .black)).lineLimit(1).minimumScaleFactor(0.8) }
                .foregroundStyle(on ? .white : Color.ink).frame(maxWidth: .infinity).frame(height: 44).background(on ? Color(hex: 0xe8501a) : .clear, in: .rect(cornerRadius: 11)).contentShape(.rect)
        }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
    }

    // MARK: المتابعة
    private var dropped: [Product] { app.favs.filter { f in app.best(f).map { (app.bases[f.id] ?? f.price) - $0.price > 0.005 } ?? false } }
    @ViewBuilder private var tracked: some View {
        ChipRow(selected: app.mine.rawValue) {
            chip(.items, "منتجاتي", app.favs.count); chip(.drops, "نزل سعرها", dropped.count); chip(.notes, "الإشعارات", app.unread)
        }
        switch app.mine {
        case .items:
            if app.favs.isEmpty { EmptyBox(icon: "🔔", text: "لسه مضفتش منتجات.\nدوس «ضيف لمنتجاتي» تحت أي منتج،\nوهنبلغك أول ما سعره ينزل.", button: "شوف العروض") { app.openDeals { _ in } } }
            else { AlertsRow(); ForEach(app.favs) { row($0) } }
        case .drops:
            if dropped.isEmpty { EmptyBox(icon: "📉", text: app.favs.isEmpty ? "ضيف منتجات الأول،\nواللي سعره ينزل هتلاقيه هنا." : "مفيش منتج سعره نزل من ساعة ما ضفته.\nأول ما ينزل هتلاقيه هنا.") }
            else { ForEach(dropped) { row($0) } }
        case .notes: NotesList()
        }
    }
    private func chip(_ t: MyTab, _ name: String, _ n: Int) -> some View {
        Chip(text: n > 0 ? "\(name) \(n)" : name, on: app.mine == t, act: { app.mine = t }) { EmptyView() }.id(t.rawValue)
    }

    private func row(_ f: Product) -> some View {
        let on = !app.muted.contains(f.id), g = app.fam[f.id] ?? [], b = app.best(f), cur = b ?? g.first { $0.id == f.id } ?? f
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 4) {
                NavigationLink(value: Route.product(cur)) {
                    HStack(spacing: 12) {
                        Pic(url: app.picture(f, g)).frame(width: 84, height: 84)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(f.title).font(.cairo(13)).lineLimit(2).multilineTextAlignment(.leading)
                            HStack(spacing: 8) { Text("\(money(cur.price)) ج").font(.cairo(18, .black)); if !g.isEmpty { change(b, app.bases[f.id] ?? f.price) } }
                            HStack(spacing: 6) { StoreTag(id: cur.store); if b != nil, g.filter(stocked).count > 1 { Text("الأرخص").font(.cairo(11, .extra)).foregroundStyle(Color(hex: 0x0b7a43)) } }
                        }
                        Spacer(minLength: 0)
                    }.contentShape(.rect)
                }.buttonStyle(Press())
                VStack(spacing: 0) {
                    Button { app.toggleAlert(f.id) } label: {
                        VStack(spacing: 2) {
                            Image(systemName: on ? "bell.fill" : "bell.slash").font(.system(size: 19, weight: .semibold)).contentTransition(.symbolEffect(.replace)).frame(width: 44, height: 44).background(on ? Color(hex: 0xfff0e8) : Color.bg, in: .circle)
                            Text(on ? "شغال" : "مقفول").font(.cairo(11, .extra))
                        }.foregroundStyle(on ? Color(hex: 0xd9480f) : Color.mute).frame(width: 52)
                    }.buttonStyle(Press()).sensoryFeedback(.selection, trigger: on).accessibilityLabel(on ? "وقّف إشعارات المنتج" : "شغّل إشعارات المنتج").accessibilityValue(on ? "شغال" : "مقفول")
                    Button { withAnimation(.snappy) { app.toggleFav(f) } } label: { Text("شيل").font(.cairo(12, .extra)).foregroundStyle(Color(hex: 0xb42318)).frame(width: 52, height: 34).contentShape(.rect) }.buttonStyle(Press()).accessibilityLabel("شيل من منتجاتي")
                }
            }
            if g.count > 1 {
                Flow(gap: 6) {
                    ForEach(g.sorted { (stocked($0) ? 0 : 1, $0.price, $0.store) < (stocked($1) ? 0 : 1, $1.price, $1.store) }) { x in
                        let ok = stocked(x), low = ok && x.price <= (b?.price ?? 0) + 0.005
                        NavigationLink(value: Route.product(x)) {
                            HStack(spacing: 5) { StoreLogo(store: app.store(x.store), size: 20); Text(ok ? "\(money(x.price)) ج" : "خلصان").font(.cairo(12.5, low ? .black : .bold)).fixedSize() }
                                .foregroundStyle(low ? Color(hex: 0x0b7a43) : ok ? Color.ink : Color.mute).padding(.horizontal, 10).frame(height: 38).background(low ? Color(hex: 0xe7f6ee) : Color.bg, in: .rect(cornerRadius: 11)).contentShape(.rect)
                        }.buttonStyle(Press()).accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton).accessibilityLabel("\(app.store(x.store).name) \(ok ? "\(money(x.price)) جنيه" : "غير متوفر")")
                    }
                }
            }
        }.foregroundStyle(Color.ink).padding(12).background(.white, in: .rect(cornerRadius: 18)).overlay(RoundedRectangle(cornerRadius: 18).stroke(Color(hex: 0xeef1f5)))
        .contextMenu {
            if app.feature("list") { Button("ضيف لقايمة المشتريات", systemImage: "cart.badge.plus") { app.addToList(cur) } }
            Button("شيل من منتجاتي", systemImage: "trash", role: .destructive) { app.toggleFav(f) }
        }
    }
    @ViewBuilder private func change(_ n: Product?, _ was: Double) -> some View {
        if let n {
            let d = n.price - was
            if abs(d) < 0.005 { Text("نفس السعر").font(.cairo(12)).foregroundStyle(Color.mute) }
            else { Text(d < 0 ? "↓ نزل \(money(-d)) ج" : "↑ زاد \(money(d)) ج").font(.cairo(12, .extra)).foregroundStyle(d < 0 ? Color(hex: 0x0b7a43) : Color(hex: 0xb42318)) }
        } else { Text("غير متوفر").font(.cairo(12, .extra)).foregroundStyle(Color.mute) }
    }
}

/// سجل كل اللي وصل
struct NotesList: View {
    @Environment(AppState.self) private var app
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            AlertsRow()
            if app.notes.isEmpty { EmptyBox(icon: "🔔", text: "لسه مفيش إشعارات.\nهيوصلك إشعار لما منتج سعره ينزل،\nأو يرجع متوفر، أو يبقى أرخص في متجر تاني.") }
            ForEach(app.notes) { n in
                NavigationLink(value: Route.productID(n.open)) {
                    HStack(spacing: 12) {
                        Pic(url: n.image).frame(width: 60, height: 60)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(n.head).font(.cairo(14, .black)).foregroundStyle(n.kind == .back ? Color(hex: 0x1f4fa8) : Color(hex: 0x0b7a43))
                            Text(n.title).font(.cairo(12.5)).lineLimit(1)
                            Text("\(n.sub) · \(ago(n.at))").font(.cairo(12, .medium)).foregroundStyle(Color.mute)
                        }.multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                        if !n.read { Circle().fill(Color(hex: 0xe8501a)).frame(width: 9, height: 9).accessibilityLabel("جديد") }
                    }.foregroundStyle(Color.ink).padding(12).background(.white, in: .rect(cornerRadius: 18)).overlay(RoundedRectangle(cornerRadius: 18).stroke(Color(hex: 0xeef1f5)))
                }.buttonStyle(Press()).accessibilityElement(children: .combine)
            }
            if !app.notes.isEmpty { Button("امسح السجل") { withAnimation { app.clearNotes() } }.font(.cairo(14, .extra)).foregroundStyle(Color.mute).frame(maxWidth: .infinity, minHeight: 44) }
        }.onDisappear { app.readNotes() }
    }
}

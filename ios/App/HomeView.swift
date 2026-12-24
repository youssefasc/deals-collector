import SwiftUI

struct TopBar: View {
    @Environment(AppState.self) private var app
    @State private var q = ""
    @FocusState private var focus: Bool
    var bottom: CGFloat = 14
    var body: some View {
        VStack(spacing: 12) {
            if let a = app.announcement { Text(a).font(.cairo(13)).foregroundStyle(.white).frame(maxWidth: .infinity).padding(.vertical, 7).background(Color.brand, in: .rect(cornerRadius: 12)) }
            HStack(spacing: 10) {
                Image("Logo").resizable().frame(width: 44, height: 44).clipShape(.rect(cornerRadius: 12)).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text("عروض متتفوتش").font(.cairo(20, .black)).foregroundStyle(Color(hex: 0x14130f)).accessibilityAddTraits(.isHeader)
                    TimelineView(.periodic(from: .now, by: 1)) { t in
                        HStack(spacing: 6) {
                            Circle().fill(Color(hex: 0x4ade80)).frame(width: 7, height: 7).background(Circle().fill(Color(hex: 0x4ade80).opacity(0.3)).frame(width: 13, height: 13))
                            Text("مباشر · \(clock(t.date))").font(.cairo(13, .extra)).monospacedDigit()
                        }.padding(.horizontal, 10).padding(.vertical, 2).background(.white.opacity(0.75), in: .capsule).overlay(Capsule().stroke(Color(hex: 0xebe4da)))
                    }.accessibilityHidden(true)
                }
                Spacer()
                Button { app.paths[app.tab, default: []].append(.account) } label: { Image(systemName: "person.crop.circle").font(.system(size: 25, weight: .medium)).foregroundStyle(Color.ink).frame(width: 44, height: 44).background(.white.opacity(0.75), in: .circle).overlay(Circle().stroke(Color(hex: 0xebe4da))) }.buttonStyle(Press()).accessibilityLabel("حسابي")
            }
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").font(.system(size: 17, weight: .bold)).foregroundStyle(Color.brand)
                TextField("", text: $q, prompt: Text("ابحث عن أي منتج… في جميع المتاجر").foregroundStyle(Color.mute)).font(.cairo(16)).foregroundStyle(Color.ink).submitLabel(.search).focused($focus).autocorrectionDisabled()
                    .onSubmit { let v = q.trimmingCharacters(in: .whitespaces); if !v.isEmpty { app.openDeals { $0.q = v } } }
                if !q.isEmpty { Button { q = ""; if !app.filter.q.isEmpty { app.openDeals { _ in } } } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Color(hex: 0x9ca3af)).frame(width: 32, height: 44) }.accessibilityLabel("امسح البحث") }
            }.padding(.horizontal, 14).frame(height: 48).background(.white, in: .rect(cornerRadius: 14)).overlay(RoundedRectangle(cornerRadius: 14).stroke(focus ? Color.brand : Color(hex: 0xe6ddd1), lineWidth: 1.5))
        }
        .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, bottom)
        .background { HeaderBG().padding(.top, -140) }
        .onAppear { q = app.filter.q }.onChange(of: app.filter.q) { q = $1 }
    }
    private func clock(_ d: Date) -> String {
        let c = Calendar.current.dateComponents([.hour, .minute, .second], from: d), h = c.hour ?? 0
        return String(format: "%d:%02d:%02d", locale: Locale(identifier: "en_US_POSIX"), h % 12 == 0 ? 12 : h % 12, c.minute ?? 0, c.second ?? 0) + (h < 12 ? " ص" : " م")
    }
}
// أوف وايت بيسيح في خوخي خفيف — زي هيدر الموقع
struct HeaderBG: View {
    var body: some View {
        GeometryReader { g in
            ZStack {
                Color(hex: 0xf6f4ef)
                RadialGradient(stops: [.init(color: Color(hex: 0xfbdfd3), location: 0), .init(color: Color(hex: 0xfae8df), location: 0.38), .init(color: Color(hex: 0xf6f4ef), location: 0.78)], center: UnitPoint(x: 0, y: 0.2), startRadius: 0, endRadius: g.size.width * 1.2)
                LinearGradient(stops: [.init(color: Color.bg.opacity(0), location: 0.62), .init(color: .bg, location: 1)], startPoint: .top, endPoint: .bottom)
            }
        }.environment(\.layoutDirection, .leftToRight)
    }
}

struct HomeView: View {
    @Environment(AppState.self) private var app
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                TopBar(bottom: 56)
                stats.padding(.horizontal, 16).offset(y: -42).padding(.bottom, -42)
                if app.failed && app.home == nil { EmptyBox(icon: "📡", text: "مفيش اتصال بالإنترنت", button: "جرّب تاني") { Task { await app.refreshHome() } } }
                Text("المتاجر").font(.cairo(19, .black)).padding(.horizontal, 16).padding(.top, 22).padding(.bottom, 10)
                StoreGrid().padding(.horizontal, 16)
                if !app.pinned.isEmpty { Text("⭐ منتجات مميزة").font(.cairo(19, .black)).padding(.horizontal, 16).padding(.top, 20).padding(.bottom, 6); Rail(rows: app.pinned) }
                sec("عروض سوبر ماركت متتفوتش", nil, "الكل") { app.paths[.home, default: []].append(.superMarket) }
                Rail(rows: marketSort(app.market, "pct"))
                sec("🔥 أفضل عروض النهارده", "أقوى اللقطات النهارده من كل متجر", "شوف الكل") { app.openDeals { $0.type = "disc" } }
                Rail(rows: app.best)
                sec("🏷️ أعلى الخصومات", "أكبر نسبة خصم دلوقتي من كل المتاجر", "شوف الكل") { app.openDeals { $0.type = "disc"; $0.sort = "pct" } }
                Rail(rows: app.disc)
                sec("💸 أرخص المنتجات", "منتجات سعرها دلوقتي أقل سعر سجلناه ليها", "شوف الكل") { app.openDeals { $0.type = "lowest" } }
                Rail(rows: app.lowest)
                telegram.padding(16).padding(.top, 10)
                how.padding(.horizontal, 16)
                Text("الأسعار متاخدة من موقع أو تطبيق كل متجر، وممكن تختلف حسب الفرع أو تتغير خلال اليوم. عروض متتفوتش مش تابع لأي متجر. اتأكد دايماً من السعر قبل ما تدفع.")
                    .font(.cairo(12.5, .medium)).foregroundStyle(Color.mute).padding(16).padding(.vertical, 8)
            }.foregroundStyle(Color.ink)
        }
        .background(Color.bg).refreshable { await app.refreshHome() }.toolbar(.hidden, for: .navigationBar).defaultScrollAnchor(Shot.bottom ? .bottom : .top)
    }
    private func sec(_ t: String, _ sub: String?, _ more: String, _ act: @escaping () -> Void) -> some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 1) { Text(t).font(.cairo(19, .black)).accessibilityAddTraits(.isHeader); if let sub { Text(sub).font(.cairo(13, .medium)).foregroundStyle(Color.mute) } }
            Spacer()
            Button(action: act) { HStack(spacing: 4) { Text(more); Image(systemName: "chevron.forward").font(.system(size: 11, weight: .bold)) }.font(.cairo(14, .extra)).foregroundStyle(Color(hex: 0xd9480f)).frame(minHeight: 44) }
        }.padding(.horizontal, 16).padding(.top, 20).padding(.bottom, 6)
    }
    private var stats: some View {
        let h = app.home, all = h?.all_total ?? 0
        return HStack(spacing: 0) { stat(fmt(h?.total), "عرض شغال", .brand); stat(all >= 10000 ? "\(Int((all / 1000).rounded()))K" : fmt(all), "منتج", .ink); stat(fmt(h?.drops_24h), "سعر نزل", .ink) }
            .padding(.vertical, 14).background(.white, in: .rect(cornerRadius: 22)).overlay(RoundedRectangle(cornerRadius: 22).stroke(Color(hex: 0xece5da)))
    }
    private func stat(_ n: String, _ l: String, _ c: Color) -> some View { VStack(spacing: 0) { Text(n.isEmpty ? "—" : n).font(.cairo(22, .black)).foregroundStyle(c); Text(l).font(.cairo(12)).foregroundStyle(Color.mute) }.frame(maxWidth: .infinity).accessibilityElement(children: .combine) }
    private var telegram: some View {
        Link(destination: app.channel) {
            HStack(spacing: 12) {
                Text("📢").font(.system(size: 28))
                VStack(alignment: .leading, spacing: 2) { Text("انضم لقناة التليجرام — أهم حاجة!").font(.cairo(15, .black)); Text("أقوى اللقطات بتوصلك أول بأول قبل ما تخلص").font(.cairo(12.5)) }.multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Text("انضم").font(.cairo(13, .black)).foregroundStyle(Color(hex: 0x1b6fa8)).padding(.horizontal, 12).padding(.vertical, 6).background(.white, in: .rect(cornerRadius: 12))
            }.foregroundStyle(.white).padding(14).background(LinearGradient(colors: [Color(hex: 0x1c86ba), Color(hex: 0x1868a0)], startPoint: .leading, endPoint: .trailing), in: .rect(cornerRadius: 20))
        }
    }
    private var how: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("إزاي بنشتغل؟").font(.cairo(19, .black))
            ForEach([("⏰", "بنتابع على طول", "بنقرا أسعار آلاف المنتجات من المتاجر المصرية كذا مرة في اليوم."), ("🔎", "بنكشف الخصم الوهمي", "بنقارن سعر المنتج بتاريخه، ولو الخصم متضخم بنعلّم عليه."), ("💸", "إنت بتوفّر", "تعرف إيه اللي نزل سعره دلوقتي وتشتري في الوقت الصح.")], id: \.1) { i, t, s in
                HStack(alignment: .top, spacing: 12) { Text(i).font(.system(size: 28)); VStack(alignment: .leading, spacing: 2) { Text(t).font(.cairo(16, .black)); Text(s).font(.cairo(13.5, .medium)).foregroundStyle(Color.mute) }; Spacer(minLength: 0) }
                    .padding(16).background(.white, in: .rect(cornerRadius: 18)).overlay(RoundedRectangle(cornerRadius: 18).stroke(Color.line))
            }
        }
    }
}

struct StoreGrid: View {
    @Environment(AppState.self) private var app
    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
            ForEach(app.stores) { s in
                Button { if s.on { app.openDeals { $0.store = s.id } } else { app.say("متجر \(s.name) هيتضاف قريباً 🔜") } } label: {
                    VStack(spacing: 2) {
                        StoreLogo(store: s, size: 38).frame(width: 54, height: 54).background(.white, in: .circle).padding(.bottom, 4)
                        Text(s.name).font(.cairo(14, .black)).lineLimit(1).minimumScaleFactor(0.8)
                        Text(s.on ? (app.home?.counts?[s.id]).map { fmt($0) + " عرض" } ?? "مباشر" : "قريباً").font(.cairo(12)).opacity(0.85)
                    }.frame(maxWidth: .infinity).padding(.vertical, 13).foregroundStyle(app.fg(s.id)).background(app.bg(s.id), in: .rect(cornerRadius: 20)).opacity(s.on ? 1 : 0.5)
                }.buttonStyle(Press()).accessibilityElement(children: .combine)
            }
        }
    }
}
func marketSort(_ r: [Product], _ sort: String, store: String = "") -> [Product] {
    let r = store.isEmpty ? cheapTop(r) : r.filter { $0.store == store }
    func low(_ x: Product) -> Int { (x.lowPrice.map { x.price <= $0 } ?? false) ? 1 : 0 }
    switch sort {
    case "new": return r.sorted { ($0.lastChange ?? "") > ($1.lastChange ?? "") }
    case "score": return r.sorted { ($0.score ?? 0) > ($1.score ?? 0) }
    case "drop": return r.sorted { ($0.dropPct ?? 0) > ($1.dropPct ?? 0) }
    case "low": return r.sorted { (low($0), $0.discountPct ?? 0) > (low($1), $1.discountPct ?? 0) }
    case "cheap": return r.sorted { $0.price < $1.price }
    case "exp": return r.sorted { $0.price > $1.price }
    default: return r.sorted { ($0.discountPct ?? 0) > ($1.discountPct ?? 0) }
    }
}
struct MarketView: View {
    @Environment(AppState.self) private var app
    @State private var sort = "pct"
    @State private var store = ""
    @State private var limit = 40
    var body: some View {
        let rows = marketSort(app.market, sort, store: store)
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("الألبان والجبن والبيض، الزيوت والسمن، الرز، السكر، الدقيق، الشاي، المكرونة — من كل المتاجر").font(.cairo(13, .medium)).foregroundStyle(Color.mute)
                SortMenu(sort: $sort, options: allSorts)
                StoreChips(store: $store, only: Set(app.market.map(\.store)))
                if app.market.isEmpty { SkeletonGrid() } else { CardGrid(rows: Array(rows.prefix(limit))) { if limit < rows.count { limit += 40 } } }
            }.padding(16)
        }
        .background(Color.bg).navigationTitle("عروض سوبر ماركت").navigationBarTitleDisplayMode(.inline)
        .refreshable { await app.loadMarket() }.task { if app.market.isEmpty { await app.loadMarket() } }
        .onChange(of: sort) { limit = 40 }.onChange(of: store) { limit = 40 }
    }
}

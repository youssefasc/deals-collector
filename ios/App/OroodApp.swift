import SwiftUI

@main struct OroodApp: App {
    @UIApplicationDelegateAdaptor(Delegate.self) private var delegate
    @State private var app = AppState()
    @Environment(\.scenePhase) private var phase
    init() {
        func f(_ n: String, _ s: CGFloat) -> UIFont { UIFont(name: "OroodCairo-" + n, size: s) ?? .systemFont(ofSize: s, weight: .bold) }
        UINavigationBar.appearance().titleTextAttributes = [.font: f("Black", 17)]
        UITabBarItem.appearance().setTitleTextAttributes([.font: f("Bold", 10.5)], for: .normal)
    }
    var body: some Scene {
        WindowGroup {
            Root().environment(app).tint(Color(hex: 0xe8501a)).preferredColorScheme(.light)
                .environment(\.layoutDirection, .rightToLeft).environment(\.locale, Locale(identifier: "ar_EG@numbers=latn")).dynamicTypeSize(...DynamicTypeSize.accessibility1)
                .task {
                    Delegate.open = { id in app.tab = .favs; app.paths[.favs] = [.productID(id)] }
                    debugRoute(); await app.refreshHome()
                }
                .onChange(of: phase) { _, n in if n == .active { Task { await app.refreshHome() }; Task { await FavWatch.check() } } else if n == .background { FavWatch.schedule() } }
        }
        .backgroundTask(.appRefresh(FavWatch.task)) { FavWatch.schedule(); await FavWatch.check() }
    }
    // لصور المراجعة بس: orood --route deals
    private func debugRoute() {
        let a = ProcessInfo.processInfo.arguments
        guard let i = a.firstIndex(of: "-route"), i + 1 < a.count else { return }
        if a.contains("-testdrop") { Task { try? await Task.sleep(for: .seconds(4)); guard var p = (try? await API.feed("search?q=\(API.enc("قهوة"))&sort=rel&limit=1&offset=0"))?.first else { return }; _ = await FavWatch.ask(); p.best = []; p.price += 20; app.favs = [p]; Disk.save(app.favs, "favs"); Disk.save([String: FavWatch.Mark](), "marks"); print("TESTDROP", await FavWatch.check(), await FavWatch.check()) } }
        let r = a[i + 1]; Shot.bottom = a.contains("-bottom")
        if r == "favs" && a.contains("-seed") { Task { let x = (try? await API.feed("search?q=\(API.enc("قهوة"))&sort=rel&limit=4&offset=0")) ?? []; app.favs = x.enumerated().map { var p = $1; p.best = []; if $0 == 1 { p.price += 15 }; return p }; if app.favs.count > 2 { app.muted = [app.favs[2].id] } } }
        if r.hasPrefix("product:") { app.paths[.home] = [.productID(String(r.dropFirst(8)))] } else if r.hasPrefix("search:") { let q = String(r.dropFirst(7)); app.openDeals { $0.q = q } }
        else if r == "market" { app.paths[.home] = [.superMarket] } else if let t = TabID(rawValue: r) { if t == .deals { app.openDeals { _ in } } else { app.tab = t } }
    }
}

enum Shot { nonisolated(unsafe) static var bottom = false }

struct Root: View {
    @Environment(AppState.self) private var app
    var body: some View {
        @Bindable var app = app
        if let m = app.maintenance { EmptyBox(icon: "🛠", text: m).frame(maxHeight: .infinity).background(Color.bg) } else {
            TabView(selection: $app.tab) {
                Tab("الرئيسية", systemImage: "house", value: TabID.home) { stack(.home) { HomeView() } }
                Tab("العروض", systemImage: "bolt", value: TabID.deals) { stack(.deals) { FeedView() } }
                Tab("الأقسام", systemImage: "square.grid.2x2", value: TabID.cats) { stack(.cats) { CatsView() } }
                Tab("المتاجر", systemImage: "storefront", value: TabID.stores) { stack(.stores) { StoresView() } }
                Tab("المفضلة", systemImage: "heart", value: TabID.favs) { stack(.favs) { FavsView() } }
            }
            .overlay(alignment: .bottom) { if let t = app.toast { Text(t).font(.cairo(14)).foregroundStyle(.white).padding(.horizontal, 18).padding(.vertical, 10).background(Color.dark, in: .rect(cornerRadius: 12)).padding(.bottom, 90).transition(.move(edge: .bottom).combined(with: .opacity)) } }
            .animation(.snappy, value: app.toast)
        }
    }
    private func stack<V: View>(_ t: TabID, @ViewBuilder _ root: () -> V) -> some View {
        NavigationStack(path: app.path(t)) {
            root().navigationDestination(for: Route.self) { r in
                switch r {
                case .superMarket: MarketView()
                case .product(let p): ProductView(id: p.id, p: p)
                case .productID(let i): ProductView(id: i, p: nil)
                }
            }
        }
    }
}

struct PageHead: View {
    let a: String, b: String, sub: String
    var body: some View { VStack(alignment: .leading, spacing: 0) { (Text(a) + Text(b).foregroundStyle(Color(hex: 0xe8501a))).font(.cairo(24, .black)); Text(sub).font(.cairo(13, .medium)).foregroundStyle(Color.mute) }.foregroundStyle(Color.ink).accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader) }
}
struct CatsView: View {
    @Environment(AppState.self) private var app
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                PageHead(a: "", b: "الأقسام", sub: "اختار القسم اللي يهمك")
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 10, alignment: .top)], spacing: 10) {
                    ForEach(app.cats.dropFirst()) { c in
                        Button { app.openDeals { $0.cat = c.id } } label: { VStack(spacing: 6) { Text(c.icon).font(.system(size: 34)); Text(c.name).font(.cairo(13.5, .extra)).foregroundStyle(Color.ink).multilineTextAlignment(.center).lineLimit(2, reservesSpace: true).minimumScaleFactor(0.8) }.frame(maxWidth: .infinity).padding(.vertical, 14).padding(.horizontal, 6).background(.white, in: .rect(cornerRadius: 18)).overlay(RoundedRectangle(cornerRadius: 18).stroke(Color(hex: 0xeef1f5))) }.buttonStyle(Press()).accessibilityElement(children: .combine)
                    }
                }
            }.padding(16)
        }.background(alignment: .top) { HeaderBG().frame(height: 200).ignoresSafeArea() }.background(Color.bg).toolbar(.hidden, for: .navigationBar)
    }
}
struct StoresView: View {
    @Environment(AppState.self) private var app
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                PageHead(a: "", b: "المتاجر", sub: "كل متجر وآخر مرة اتأكدنا من أسعاره")
                ForEach(app.stores) { s in
                    Button { if s.on { app.openDeals { $0.store = s.id } } } label: {
                        HStack(spacing: 12) {
                            StoreLogo(store: s, size: 38).frame(width: 54, height: 54).background(.white, in: .circle)
                            VStack(alignment: .leading, spacing: 0) {
                                Text(s.name).font(.cairo(17, .black))
                                Text(s.on ? "\(fmt(app.home?.counts?[s.id])) عرض من \(fmt(app.home?.all_counts?[s.id])) منتج" : "قريباً").font(.cairo(13))
                                if let c = app.checked[s.id] { Text("✓ اتأكدنا من الأسعار \(ago(c))").font(.cairo(12, .medium)) }
                            }
                            Spacer(); Image(systemName: "chevron.forward").font(.system(size: 14, weight: .bold)).opacity(0.6)
                        }.padding(14).foregroundStyle(app.fg(s.id)).background(app.bg(s.id), in: .rect(cornerRadius: 20))
                    }.buttonStyle(Press()).accessibilityElement(children: .combine)
                }
            }.padding(16)
        }.background(alignment: .top) { HeaderBG().frame(height: 200).ignoresSafeArea() }.background(Color.bg).toolbar(.hidden, for: .navigationBar).refreshable { await app.refreshHome() }
    }
}
struct FavsView: View {
    @Environment(AppState.self) private var app
    @State private var now: [String: Product] = [:]
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                PageHead(a: "", b: "المفضلة", sub: "بنقولك السعر بقى كام من ساعة ما حفظته")
                if !app.favs.isEmpty { AlertsRow() }
                if app.favs.isEmpty { EmptyBox(icon: "❤️", text: "لسه محفظتش حاجة.\nافتح أي منتج ودوس على القلب عشان تلاقيه هنا.\nوتقدر تشغّل إشعار نزول السعر لأي منتج لوحده.", button: "شوف العروض") { app.openDeals { _ in } } }
                ForEach(app.favs) { f in
                    let n = now[f.id]
                    let on = !app.muted.contains(f.id)
                    HStack(spacing: 4) {
                        NavigationLink(value: Route.product(n ?? f)) {
                            HStack(spacing: 12) {
                                Pic(url: f.image).frame(width: 84, height: 84)
                                VStack(alignment: .leading, spacing: 4) {
                                    StoreTag(id: f.store); Text(f.title).font(.cairo(13)).lineLimit(2).multilineTextAlignment(.leading)
                                    HStack(spacing: 8) { Text("\(fmt((n ?? f).price)) ج").font(.cairo(17, .black)); if let n { change(n, f) } }
                                }
                                Spacer(minLength: 0)
                            }.contentShape(.rect)
                        }.buttonStyle(Press())
                        Button { app.toggleAlert(f.id) } label: {
                            VStack(spacing: 3) {
                                Image(systemName: on ? "bell.fill" : "bell.slash").font(.system(size: 19, weight: .semibold)).contentTransition(.symbolEffect(.replace)).frame(width: 44, height: 44).background(on ? Color(hex: 0xfff0e8) : Color.bg, in: .circle)
                                Text(on ? "شغال" : "مقفول").font(.cairo(11, .extra))
                            }.foregroundStyle(on ? Color(hex: 0xd9480f) : Color.mute).frame(width: 52)
                        }.buttonStyle(Press()).sensoryFeedback(.selection, trigger: on).accessibilityLabel(on ? "وقّف إشعار السعر" : "شغّل إشعار السعر").accessibilityValue(on ? "شغال" : "مقفول")
                    }.foregroundStyle(Color.ink).padding(12).background(.white, in: .rect(cornerRadius: 18)).overlay(RoundedRectangle(cornerRadius: 18).stroke(Color(hex: 0xeef1f5)))
                    .contextMenu { Button("شيل من المفضلة", systemImage: "heart.slash", role: .destructive) { app.toggleFav(f) } }
                }
            }.padding(16)
        }.background(alignment: .top) { HeaderBG().frame(height: 200).ignoresSafeArea() }.background(Color.bg).toolbar(.hidden, for: .navigationBar)
        .task(id: app.favs.map(\.id)) { await load() }.refreshable { await load() }
    }
    private func load() async { if let r = try? await API.products(app.favs.map(\.id)) { now = Dictionary(r.map { ($0.id, $0) }, uniquingKeysWith: { $1 }) } }
    @ViewBuilder private func change(_ n: Product, _ f: Product) -> some View {
        let d = n.price - f.price
        if !n.inStock { Text("غير متوفر").font(.cairo(12, .extra)).foregroundStyle(Color.mute) }
        else if abs(d) < 0.5 { Text("نفس السعر").font(.cairo(12)).foregroundStyle(Color.mute) }
        else { Text(d < 0 ? "↓ نزل \(fmt(-d)) ج" : "↑ زاد \(fmt(d)) ج").font(.cairo(12, .extra)).foregroundStyle(d < 0 ? Color(hex: 0x0b7a43) : Color(hex: 0xb42318)) }
    }
}

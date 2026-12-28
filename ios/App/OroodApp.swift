import SwiftUI
import UserNotifications

@main struct OroodApp: App {
    @UIApplicationDelegateAdaptor(Delegate.self) private var delegate
    @State private var app = AppState()
    @State private var acc = Account()
    @Environment(\.scenePhase) private var phase
    init() {
        func f(_ n: String, _ s: CGFloat) -> UIFont { UIFont(name: "OroodCairo-" + n, size: s) ?? .systemFont(ofSize: s, weight: .bold) }
        UINavigationBar.appearance().titleTextAttributes = [.font: f("Black", 17)]
        UITabBarItem.appearance().setTitleTextAttributes([.font: f("Bold", 10.5)], for: .normal)
    }
    var body: some Scene {
        WindowGroup {
            Root().environment(app).environment(acc).tint(Color(hex: 0xe8501a)).preferredColorScheme(.light)
                .environment(\.layoutDirection, .rightToLeft).environment(\.locale, Locale(identifier: "ar_EG@numbers=latn")).dynamicTypeSize(...DynamicTypeSize.accessibility1)
                .task {
                    acc.app = app; app.changed = { [weak acc] in acc?.changed() }
                    Delegate.open = { id in if id.isEmpty { Task { await acc.boot() }; return }; app.loadNotes(); app.tab = .favs; app.paths[.favs] = [.productID(id)] }
                    FavWatch.sink = { f in for (k, v) in f where app.favs.contains(where: { $0.id == k }) { app.fam[k] = v }; Disk.save(app.fam, "fam") }
                    debugRoute(); await acc.boot(); await app.refreshHome(force: false)
                }
                .onChange(of: phase) { _, n in if n == .active { Net.shared.tick += 1; Task { if acc.ready { await acc.boot() } }; Task { await app.refreshHome(force: false) }; Task { await FavWatch.check(); app.loadNotes() } } else if n == .background { FavWatch.schedule(); let t = UIApplication.shared.beginBackgroundTask(); Task { await acc.push(); UIApplication.shared.endBackgroundTask(t) } } }
        }
        .backgroundTask(.appRefresh(FavWatch.task)) { FavWatch.schedule(); await FavWatch.inbox(); await FavWatch.check() }
    }
    // لصور المراجعة بس: orood --route deals
    private func debugRoute() {
        let a = ProcessInfo.processInfo.arguments
        guard let i = a.firstIndex(of: "-route"), i + 1 < a.count else { return }
        if a.contains("-testdrop") { Task { try? await Task.sleep(for: .seconds(4)); guard var p = (try? await API.feed("search?q=\(API.enc("قهوة"))&sort=rel&limit=1&offset=0"))?.first else { return }; _ = await FavWatch.ask(); p.best = []; p.price += 20; app.favs = [p]; Disk.save(app.favs, "favs"); Disk.save([String: FavWatch.Mark](), "marks"); app.clearNotes(); print("TESTDROP", await FavWatch.check(), await FavWatch.check()); app.loadNotes() } }
        if a.contains("-testmsg") { let t = UIApplication.shared.beginBackgroundTask(); Task { _ = await FavWatch.ask(); while UIApplication.shared.applicationState != .background { try? await Task.sleep(for: .milliseconds(500)) }; try? await Task.sleep(for: .seconds(2)); await FavWatch.inbox(); await FavWatch.inbox(); try? await Task.sleep(for: .seconds(2)); UIApplication.shared.endBackgroundTask(t) } }
        let r = a[i + 1]; Shot.bottom = a.contains("-bottom")
if let i = a.firstIndex(of: "-sec"), i + 1 < a.count { if a[i + 1] == "list" { app.showList = true } else { app.mine = MyTab(rawValue: a[i + 1]) ?? .items } }
        if a.contains("-seed") { Task { await app.seed() } }
        if r.hasPrefix("product:") { app.paths[.home] = [.productID(String(r.dropFirst(8)))] } else if r.hasPrefix("search:") { let q = String(r.dropFirst(7)); app.openDeals { $0.q = q } }
        else if r == "account" { app.paths[.home] = [.account] } else if r == "sub" { app.paths[.home] = [.account, .sub] } else if r == "admin" { app.paths[.home] = [.account, .admin] } else if r.hasPrefix("admin:") { app.paths[.home] = [.account, .admin, r == "admin:user" ? .adminUser(7) : .adminPage(AdminPage(rawValue: String(r.dropFirst(6))) ?? .users)] }
        else if r == "market" { app.paths[.home] = [.superMarket] } else if let t = TabID(rawValue: r) { if t == .deals { app.openDeals { _ in } } else { app.tab = t } }
    }
}

enum Shot { nonisolated(unsafe) static var bottom = false }

struct Root: View {
    @Environment(AppState.self) private var app
    @Environment(Account.self) private var acc
    @Environment(\.scenePhase) private var phase
    var body: some View {
        screen
            .task(id: acc.user?.id) { if acc.user != nil, !Self.mock, await FavWatch.status() == .notDetermined { _ = await FavWatch.ask() } }
            .task(id: phase) { while phase == .active, !Task.isCancelled { try? await Task.sleep(for: .seconds(300)); if !Task.isCancelled, acc.user != nil { await acc.boot() } } }
            .onChange(of: Net.shared.tick) { if app.failed { Task { await app.refreshHome() } } }
    }
    private static var mock: Bool {
        #if DEBUG
        return AccMock.on
        #else
        return false
        #endif
    }
    @ViewBuilder private var screen: some View {
        @Bindable var app = app
        let boss = acc.user?.admin ?? false
        if app.mustUpdate, !boss { Block(icon: "arrow.down.app", title: "يتوفر تحديث جديد", text: "يُرجى تحديث التطبيق للمتابعة.", button: ("تحديث التطبيق", URL(string: "sideinstaller://install?url=https://raw.githubusercontent.com/youssefasc/deals-collector/ios-out-xcode-27/Orood.ipa")!)) }
        else if let m = app.maintenance, !boss, acc.user != nil { Block(icon: "wrench.and.screwdriver", title: "صيانة مؤقتة", text: m) }
        else if acc.user == nil { AuthView() } else {
            TabView(selection: $app.tab) {
                Tab("الرئيسية", systemImage: "house", value: TabID.home) { stack(.home) { HomeView() } }
                Tab("العروض", systemImage: "bolt", value: TabID.deals) { stack(.deals) { FeedView() } }
                Tab("الأقسام", systemImage: "square.grid.2x2", value: TabID.cats) { stack(.cats) { CatsView() } }
                Tab("المتاجر", systemImage: "storefront", value: TabID.stores) { stack(.stores) { StoresView() } }
                Tab("منتجاتي", systemImage: "bell", value: TabID.favs) { stack(.favs) { MyView() } }.badge(app.unread)
            }
            .overlay(alignment: .bottom) { if let t = app.toast { Text(t).font(.cairo(14)).foregroundStyle(.white).padding(.horizontal, 18).padding(.vertical, 10).background(Color.dark, in: .rect(cornerRadius: 12)).padding(.bottom, 90).transition(.move(edge: .bottom).combined(with: .opacity)) } }
            .animation(.snappy, value: app.toast)
            .sheet(isPresented: Binding { !acc.messages.isEmpty } set: { if !$0 { Task { await acc.seen() } } }) { MessagesSheet(rows: acc.messages).environment(acc).environment(\.layoutDirection, .rightToLeft).presentationDetents([.medium, .large]).presentationDragIndicator(.visible) }
        }
    }
    private func stack<V: View>(_ t: TabID, @ViewBuilder _ root: () -> V) -> some View {
        NavigationStack(path: app.path(t)) {
            root().navigationDestination(for: Route.self) { r in
                switch r {
                case .superMarket: MarketView()
                case .product(let p): ProductView(id: p.id, p: p)
                case .productID(let i): ProductView(id: i, p: nil)
                case .account: AccountView()
                case .sub: SubView()
                case .admin: AdminHome()
                case .adminPage(let p): AdminPageView(page: p)
                case .adminUser(let i): AdminUser(id: i)
                case .adminSend(let i, let n): AdminSend(to: (i, n))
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

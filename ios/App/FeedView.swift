import SwiftUI

@MainActor @Observable final class FeedModel {
    var rows: [Product] = []
    var loading = false
    var done = false
    var error = false
    var autoAll = false
    @ObservationIgnored private var shown = Set<String>()
    @ObservationIgnored private var offset = 0
    @ObservationIgnored private var token = 0
    func reset(_ f: Filter, _ app: AppState) async {
        token += 1; offset = 0; shown = []; done = false; error = false; autoAll = false; rows = []; loading = false
        await next(f, app)
    }
    func reload(_ f: Filter, _ app: AppState) async { // سحب لتحت: القديم يفضل ظاهر لحد ما الجديد ييجي
        token += 1; let t = token
        var g = f; g.all = autoAll
        guard let r = try? await API.feed(g.path(offset: 0, minDiscount: app.minDiscount, live: app.liveStores.map(\.id))), t == token else { return }
        shown = []; rows = sorted(cheapTop(r, ok: f.ok, shown: &shown), f); offset = r.count; done = r.count < Filter.page; error = false; loading = false
    }
    private func sorted(_ r: [Product], _ f: Filter) -> [Product] { f.sort == "cheap" ? r.sorted { $0.price < $1.price } : f.sort == "exp" ? r.sorted { $0.price > $1.price } : r }
    func next(_ f: Filter, _ app: AppState) async {
        guard !loading, !done else { return }
        loading = true; error = false; let t = token
        var g = f; g.all = autoAll; var got = 0
        while !done && got < 6 {
            do {
                let r = try await API.feed(g.path(offset: offset, minDiscount: app.minDiscount, live: app.liveStores.map(\.id)))
                guard t == token else { return }
                if offset == 0 && r.count < 6 && !f.store.isEmpty && !g.all && f.q.isEmpty && f.type.isEmpty { autoAll = true; g.all = true; continue }
                let v = sorted(cheapTop(r, ok: f.ok, shown: &shown), f)
                rows += v; got += v.count; offset += r.count; done = r.count < Filter.page
            } catch { if t == token { self.error = true; loading = false }; return }
        }
        loading = false
    }
}

struct FeedView: View {
    @Environment(AppState.self) private var app
    @State private var m = FeedModel()
    @State private var sheet = false
    var body: some View {
        @Bindable var app = app
        let f = app.filter
        ScrollViewReader { sp in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    TopBar().id("top")
                    VStack(alignment: .leading, spacing: 12) {
                        title(f)
                        HStack(spacing: 8) {
                            SortMenu(sort: $app.filter.sort, options: f.q.isEmpty ? allSorts : [("rel", "الأقرب لبحثك")] + allSorts)
                            Button { sheet = true } label: {
                                HStack(spacing: 6) { Image(systemName: "slider.horizontal.3"); Text("فلترة"); if f.active > 0 { Text("\(f.active)").font(.cairo(11, .black)).foregroundStyle(.white).frame(minWidth: 20, minHeight: 20).background(Color(hex: 0xd9480f), in: .circle) } }
                                    .font(.cairo(14, .extra)).foregroundStyle(Color(hex: 0xd9480f)).padding(.horizontal, 14).frame(height: 44).background(.white, in: .rect(cornerRadius: 12)).overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.brand))
                            }
                        }
                        StoreChips(store: Binding { app.filter.store } set: { app.filter.store = $0; app.filter.stores = [] })
                        CatChips(cat: $app.filter.cat)
                        if m.autoAll && !m.rows.isEmpty { Text("المتجر ده مفيهوش عروض كتير دلوقتي، فبنعرضلك كل منتجاته بأسعارها الحالية 👇").font(.cairo(13)).foregroundStyle(Color(hex: 0x92400e)).padding(12).frame(maxWidth: .infinity, alignment: .leading).background(Color(hex: 0xfff7e6), in: .rect(cornerRadius: 12)) }
                        if m.rows.isEmpty {
                            if m.error { EmptyBox(icon: "📡", text: "حصلت مشكلة في الاتصال", button: "جرّب تاني") { Task { await m.reset(app.filter, app) } } }
                            else if m.loading || !m.done { SkeletonGrid() }
                            else { EmptyBox(icon: "🤷‍♂️", text: f.q.isEmpty ? "مفيش عروض بالفلتر دا دلوقتي" : "مفيش منتج بالاسم دا — جرّب كلمة أقصر", button: "امسح الفلاتر") { app.openDeals { _ in } } }
                        } else {
                            CardGrid(rows: m.rows) { Task { await m.next(app.filter, app) } }
                            Group {
                                if m.error { Button("حصلت مشكلة — جرّب تاني") { Task { await m.next(app.filter, app) } }.font(.cairo(14, .extra)).foregroundStyle(Color(hex: 0xd9480f)) }
                                else if m.done { Text("✅ ده كل اللي موجود").font(.cairo(13)).foregroundStyle(Color.mute) } else { ProgressView() }
                            }.frame(maxWidth: .infinity, minHeight: 60)
                        }
                    }.padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 20)
                }
            }
            .refreshable { await m.reload(app.filter, app) }
            .onChange(of: app.filter) { withAnimation { sp.scrollTo("top", anchor: .top) } }
        }
        .background(Color.bg).toolbar(.hidden, for: .navigationBar)
        .task(id: app.filter) { if m.rows.isEmpty || last != app.filter { last = app.filter; await m.reset(app.filter, app) } }
        .sheet(isPresented: $sheet) { FilterSheet(draft: app.filter) { app.filter = $0 }.presentationDetents([.medium, .large]).presentationDragIndicator(.visible) }
    }
    @State private var last: Filter?
    private func title(_ f: Filter) -> some View {
        let sn = f.store.isEmpty ? "" : app.store(f.store).name, cn = allCats.first { $0.id == f.cat && !f.cat.isEmpty }?.name ?? ""
        let (a, b, c): (String, String, String) = !f.q.isEmpty ? ("نتايج «", f.q, "»") : f.type == "drop" ? ("📉 ", "نزل سعره", " دلوقتي") : f.type == "lowest" ? ("⭐ ", "أقل سعر تاريخي", "") : !sn.isEmpty ? ("عروض ", sn, "") : !cn.isEmpty ? ("عروض ", cn, "") : ("أحدث ", "العروض", "")
        let n = f.store.isEmpty ? app.home?.total : app.home?.counts?[f.store], all = f.store.isEmpty ? app.home?.all_total : app.home?.all_counts?[f.store]
        return VStack(alignment: .leading, spacing: 0) {
            (Text(a) + Text(b).foregroundStyle(Color(hex: 0xe8501a)) + Text(c)).font(.cairo(21, .black)).foregroundStyle(Color.ink).accessibilityAddTraits(.isHeader)
            Text((all.map { fmt($0) + " منتج بنتابعه · " } ?? "") + (n.map { fmt($0) + " منهم عليه عرض" } ?? "بيتحدث لحظياً ⚡")).font(.cairo(13, .medium)).foregroundStyle(Color.mute)
        }
    }
}
struct SortMenu: View {
    @Binding var sort: String
    let options: [(String, String)]
    var body: some View {
        Menu { Picker("ترتيب حسب", selection: $sort) { ForEach(options, id: \.0) { Text($0.1).tag($0.0) } } } label: {
            HStack { Image(systemName: "arrow.up.arrow.down").foregroundStyle(Color.mute); Text(options.first { $0.0 == sort }?.1 ?? "ترتيب").lineLimit(1); Spacer(); Image(systemName: "chevron.down").font(.system(size: 11, weight: .bold)).foregroundStyle(Color.mute) }
                .font(.cairo(14)).foregroundStyle(Color.ink).padding(.horizontal, 12).frame(height: 44).frame(maxWidth: .infinity).background(.white, in: .rect(cornerRadius: 12)).overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.line))
        }.accessibilityLabel("ترتيب حسب")
    }
}
struct Chip<Icon: View>: View {
    let text: String, on: Bool; let act: () -> Void; @ViewBuilder var icon: Icon
    var body: some View {
        Button(action: act) { HStack(spacing: 6) { icon; Text(text).font(.cairo(13, .extra)).lineLimit(1).fixedSize() }.padding(.horizontal, 13).frame(height: 40).foregroundStyle(on ? .white : Color.ink).background(on ? Color.ink : .white, in: .capsule).overlay(Capsule().stroke(on ? Color.ink : Color(hex: 0xe3e6ec))) }
            .buttonStyle(Press()).accessibilityAddTraits(on ? .isSelected : [])
    }
}
struct ChipRow<C: View>: View {
    let selected: String; @ViewBuilder var content: C
    var body: some View { ScrollViewReader { r in ScrollView(.horizontal) { HStack(spacing: 7) { content } }.scrollIndicators(.hidden).scrollClipDisabled().onAppear { r.scrollTo(selected, anchor: .center) }.onChange(of: selected) { withAnimation { r.scrollTo(selected, anchor: .center) } } } }
}
struct StoreChips: View {
    @Environment(AppState.self) private var app
    @Binding var store: String
    var only: Set<String>? = nil
    var body: some View {
        ChipRow(selected: store) {
            Chip(text: "كل المتاجر", on: store.isEmpty, act: { store = "" }) { Text("🛒") }.id("")
            ForEach(app.liveStores.filter { only?.contains($0.id) ?? true }) { s in Chip(text: s.name, on: store == s.id, act: { store = s.id }) { StoreLogo(store: s, size: 20) }.id(s.id) }
        }
    }
}
struct CatChips: View {
    @Environment(AppState.self) private var app
    @Binding var cat: String
    var body: some View { ChipRow(selected: cat) { ForEach(app.cats) { c in Chip(text: c.id.isEmpty ? "كل الأقسام" : c.name, on: cat == c.id, act: { cat = c.id }) { Text(c.icon) }.id(c.id) } } }
}
struct FilterSheet: View {
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State var draft: Filter
    let apply: (Filter) -> Void
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                if draft.store.isEmpty { head("المتاجر (اختار متجر أو أكتر)"); Flow { ForEach(app.liveStores) { s in Chip(text: s.name, on: draft.stores.contains(s.id), act: { if let i = draft.stores.firstIndex(of: s.id) { draft.stores.remove(at: i) } else { draft.stores.append(s.id) } }) { StoreLogo(store: s, size: 20) } } } }
                head("القسم"); Flow { ForEach(app.cats) { c in Chip(text: c.name, on: draft.cat == c.id, act: { draft.cat = c.id }) { Text(c.icon) } } }
                head("نسبة الخصم"); Flow { ForEach(allPcts, id: \.0) { v, t in Chip(text: t, on: draft.pct == v, act: { draft.pct = v }) { EmptyView() } } }
                head("اتحدث في"); Flow { ForEach(allSince, id: \.0) { v, t in Chip(text: t, on: draft.since == v, act: { draft.since = v }) { EmptyView() } } }
            }.padding(18).padding(.top, 8)
        }.background(Color.bg)
        .safeAreaInset(edge: .bottom) {
            HStack(spacing: 10) {
                if draft.active > 0 { Button("امسح") { draft.cat = ""; draft.pct = 0; draft.since = 0; draft.stores = [] }.font(.cairo(15, .extra)).foregroundStyle(Color.ink).padding(.horizontal, 20).frame(height: 50).background(Color.bg, in: .rect(cornerRadius: 14)) }
                Button { apply(draft); dismiss() } label: { Text("عرض النتايج").font(.cairo(16, .black)).foregroundStyle(.white).frame(maxWidth: .infinity).frame(height: 50).background(Color(hex: 0xe8501a), in: .rect(cornerRadius: 14)) }
            }.padding(.horizontal, 18).padding(.vertical, 10).background(.white)
        }
    }
    private func head(_ t: String) -> some View { Text(t).font(.cairo(15, .black)).foregroundStyle(Color.ink).padding(.top, 8) }
}
struct Flow: Layout {
    var gap: CGFloat = 8
    private func lay(_ w: CGFloat, _ s: Subviews) -> ([CGPoint], CGSize) {
        var x: CGFloat = 0, y: CGFloat = 0, h: CGFloat = 0, pts: [CGPoint] = []
        for v in s { let z = v.sizeThatFits(.unspecified); if x > 0 && x + z.width > w { x = 0; y += h + gap; h = 0 }; pts.append(.init(x: x, y: y)); x += z.width + gap; h = max(h, z.height) }
        return (pts, .init(width: w, height: y + h))
    }
    func sizeThatFits(proposal p: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { lay(p.width ?? 340, subviews).1 }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) { for (i, q) in lay(b.width, subviews).0.enumerated() { subviews[i].place(at: .init(x: b.minX + q.x, y: b.minY + q.y), proposal: .unspecified) } }
}

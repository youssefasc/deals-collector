import SwiftUI

struct Card: View {
    @Environment(AppState.self) private var app
    let p: Product
    var fill = false        // في الصفوف: كل الكروت بنفس الطول
    var body: some View {
        let was = p.was, pct = p.pct
        VStack(alignment: .leading, spacing: 0) {
            Pic(url: app.picture(p)).padding(8).aspectRatio(1, contentMode: .fit)
                .overlay(alignment: .topLeading) { if pct > 0 { Text("-\(pct)%").font(.cairo(12, .black)).environment(\.layoutDirection, .leftToRight).padding(.horizontal, 9).padding(.vertical, 1).foregroundStyle(.white).background(Color.dark, in: .capsule).padding(6) } }
                .overlay(alignment: .bottomTrailing) { if let z = sizeOf(p.title) { Text(z.label).font(.cairo(10.5, .extra)).padding(.horizontal, 8).padding(.vertical, 1).foregroundStyle(.white).background(Color.dark.opacity(0.82), in: .rect(cornerRadius: 8)).padding(4) } }
                .overlay(alignment: .bottomLeading) { if p.fake { Text("⚠️ خصم مشكوك").font(.cairo(10.5, .extra)).padding(.horizontal, 6).foregroundStyle(Color(hex: 0x7c2d12)).background(Color(hex: 0xfde68a), in: .rect(cornerRadius: 8)).padding(4) } }
                .padding([.horizontal, .top], 6)
            VStack(alignment: .leading, spacing: 4) {
                StoreTag(id: p.store)
                Text(p.title).font(.cairo(13)).foregroundStyle(Color.ink).lineLimit(2, reservesSpace: true).multilineTextAlignment(.leading)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    (Text(fmt(p.price)).font(.cairo(17, .black)).foregroundStyle(Color.ink) + Text(" ج.م").font(.cairo(11)).foregroundStyle(Color.mute)).fixedSize()
                    if was > 0 { Text(fmt(was)).strikethrough().font(.cairo(12)).foregroundStyle(Color(hex: 0x8a93a3)).lineLimit(1).minimumScaleFactor(0.7) }
                }
                if let u = unitPrice(p.title, p.price) { Text(u).font(.cairo(12)).foregroundStyle(Color.mute) }
                if was - p.price >= 1, !p.fake { Text("وفّر \(fmt(was - p.price)) جنيه").font(.cairo(11.5, .extra)).padding(.horizontal, 9).padding(.vertical, 1).foregroundStyle(Color(hex: 0x3d2f00)).background(Color(hex: 0xffe066), in: .capsule) }
                CompareLine(p: p)
                if let c = app.checked[p.store] { Text("✓ السعر متأكد منه \(ago(c))").font(.cairo(11)).foregroundStyle(Color(hex: 0x15803d)).lineLimit(1).minimumScaleFactor(0.8) }
                if fill { Spacer(minLength: 0) }
            }.padding(.horizontal, 10).padding(.top, 6).padding(.bottom, 12 + AddButton.space)
        }
        .frame(maxWidth: .infinity, maxHeight: fill ? .infinity : nil, alignment: .topLeading)
        .background(.white)
        .overlay(alignment: .bottom) { app.fg(p.store).frame(height: 3) }
        .clipShape(.rect(cornerRadius: 20))
        .overlay { RoundedRectangle(cornerRadius: 20).stroke(Color(hex: 0xeef1f5)) }
        .contentShape(.rect(cornerRadius: 20))
        .contextMenu {
            Button(app.isFav(p.id) ? "شيل من منتجاتي" : "ضيف لمنتجاتي", systemImage: app.isFav(p.id) ? "minus.circle" : "plus.circle") { app.toggleFav(p) }
            if app.feature("list") { Button("ضيف لقايمة المشتريات", systemImage: "cart.badge.plus") { app.addToList(p) } }
            ShareLink(item: shareURL(p.id)) { Label("مشاركة", systemImage: "square.and.arrow.up") }
        }
        .onScrollVisibilityChange(threshold: 0.05) { v in if v { Task { await app.loadGroup(p.id) } } }
        .accessibilityElement(children: .combine)
    }
}
/// زرار «ضيف لمنتجاتي» تحت كل كارت — برة لينك الكارت عشان الدوسة عليه متفتحش المنتج
struct AddButton: View {
    static let space: CGFloat = 46
    @Environment(AppState.self) private var app
    let p: Product
    var body: some View {
        let on = app.isFav(p.id)
        Button { app.toggleFav(p) } label: {
            HStack(spacing: 5) { Image(systemName: on ? "checkmark" : "plus").font(.system(size: 12, weight: .heavy)).contentTransition(.symbolEffect(.replace)); Text(on ? "في منتجاتي" : "ضيف لمنتجاتي").font(.cairo(12.5, .extra)).lineLimit(1).minimumScaleFactor(0.8) }
                .foregroundStyle(on ? Color(hex: 0x0b7a43) : Color(hex: 0xc2410c)).frame(maxWidth: .infinity).frame(height: 36)
                .background(on ? Color(hex: 0xe7f6ee) : Color(hex: 0xfff0e8), in: .rect(cornerRadius: 11))
                .frame(height: 44).contentShape(.rect)
        }.buttonStyle(Press()).sensoryFeedback(.selection, trigger: on).padding(.horizontal, 10).padding(.bottom, 7)
            .accessibilityLabel(on ? "شيل من منتجاتي" : "ضيف لمنتجاتي")
    }
}
struct CardLink: View {
    let p: Product; var fill = false
    var body: some View { NavigationLink(value: Route.product(p)) { Card(p: p, fill: fill) }.buttonStyle(Press()).overlay(alignment: .bottom) { AddButton(p: p) } }
}
func shareURL(_ id: String) -> URL { URL(string: "https://orood-eg.vercel.app/#/p/" + API.enc(id)) ?? URL(string: API.base)! }

// باقي المتاجر بأسعارها
struct CompareLine: View {
    @Environment(AppState.self) private var app
    let p: Product
    var body: some View {
        let o = app.others(p)
        if !o.isEmpty {
            VStack(alignment: .leading, spacing: 5) {
                Line().stroke(Color(hex: 0xe3e5ea), style: .init(lineWidth: 1, dash: [3])).frame(height: 1).padding(.top, 3)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 58), spacing: 6, alignment: .leading)], alignment: .leading, spacing: 5) {
                    ForEach(o) { x in
                        HStack(spacing: 4) { StoreLogo(store: app.store(x.store), size: 18); Text("\(fmt(x.price)) ج").font(.cairo(12, x.price < p.price - 0.009 ? .black : .bold)).foregroundStyle(x.price < p.price - 0.009 ? Color(hex: 0x0f7a3d) : Color(hex: 0x4b5563)).lineLimit(1).fixedSize() }
                            .accessibilityElement().accessibilityLabel("\(app.store(x.store).name) \(fmt(x.price)) جنيه")
                    }
                }
            }
        } else if app.feature("compare"), let c = app.cmp[p.id] {
            Text(p.price <= c.1 + 0.009 || c.2 == p.store ? "🏷️ أرخص سعر بين \(c.0 == 2 ? "متجرين" : "\(c.0) متاجر")" : "💡 أرخص في \(app.store(c.2).name) بـ \(fmt(c.1)) ج")
                .font(.cairo(12)).foregroundStyle(Color(hex: 0x0f7a3d)).lineLimit(2)
        }
    }
}
struct Line: Shape { func path(in r: CGRect) -> Path { Path { $0.move(to: .init(x: 0, y: r.midY)); $0.addLine(to: .init(x: r.maxX, y: r.midY)) } } }

struct CardGrid: View {
    @Environment(\.horizontalSizeClass) private var hs
    let rows: [Product]; var onLast: () -> Void = {}
    var body: some View {
        LazyVGrid(columns: hs == .regular ? [GridItem(.adaptive(minimum: 190), spacing: 10, alignment: .top)] : [GridItem(.flexible(), spacing: 10, alignment: .top), GridItem(.flexible(), spacing: 10, alignment: .top)], spacing: 10) {
            ForEach(rows) { p in
                CardLink(p: p)
                    .onAppear { if p.id == rows.dropLast(6).last?.id || p.id == rows.last?.id { onLast() } }
            }
        }
    }
}
struct SkeletonGrid: View { var body: some View { LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 10) { ForEach(0..<8, id: \.self) { _ in Skeleton() } } } }
struct Rail: View {
    let rows: [Product]
    var body: some View {
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: 10) {
                if rows.isEmpty { ForEach(0..<4, id: \.self) { _ in Skeleton().frame(width: 166) } }
                ForEach(rows.prefix(16)) { p in CardLink(p: p, fill: true).frame(width: 166) }
            }.fixedSize(horizontal: false, vertical: true).scrollTargetLayout().padding(.horizontal, 16)
        }.scrollTargetBehavior(.viewAligned).scrollIndicators(.hidden).scrollClipDisabled()
    }
}

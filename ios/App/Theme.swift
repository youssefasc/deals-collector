import SwiftUI
import UIKit

extension Color {
    init(hex: UInt) { self.init(red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255) }
    static let bg = Color(hex: 0xf4f5f8), ink = Color(hex: 0x14161c), mute = Color(hex: 0x6b7280), line = Color(hex: 0xe8eaf0)
    static let brand = Color(hex: 0xff6a2b), good = Color(hex: 0x0f9d58), bad = Color(hex: 0xe8263c), dark = Color(hex: 0x111827)
}
enum W: String { case medium = "Medium", bold = "Bold", extra = "ExtraBold", black = "Black" }
extension Font { static func cairo(_ s: CGFloat, _ w: W = .bold) -> Font { .custom("OroodCairo-" + w.rawValue, size: s) } }

// صورة بكاش في الذاكرة والجهاز، وبتجرب الرابط الأصلي لو المصغّر فشل
final class ImageStore {
    static let shared = ImageStore()
    private let mem: NSCache<NSString, UIImage> = { let c = NSCache<NSString, UIImage>(); c.totalCostLimit = 90 << 20; return c }()
    private let session: URLSession = { let c = URLSessionConfiguration.default; c.urlCache = URLCache(memoryCapacity: 10 << 20, diskCapacity: 250 << 20); c.requestCachePolicy = .returnCacheDataElseLoad; c.timeoutIntervalForRequest = 25; return URLSession(configuration: c) }()
    func cached(_ u: String) -> UIImage? { mem.object(forKey: u as NSString) }
    func load(_ u: String) async -> UIImage? {
        if let i = cached(u) { return i }
        guard let url = URL(string: u), let (d, _) = try? await session.data(from: url), let raw = UIImage(data: d) else { return nil }
        let i = await raw.byPreparingForDisplay() ?? raw      // PNG بألوان محدودة: التجهيز بيفشل، فبنعرضها زي ما هي
        mem.setObject(i, forKey: u as NSString, cost: Int(i.size.width * i.size.height * i.scale * i.scale * 4)); return i
    }
}
func thumb(_ u: String?, big: Bool = false) -> String? {
    guard let u, !u.isEmpty else { return nil }
    if big { return u }
    guard u.hasPrefix("http") else { return u }
    return "https://wsrv.nl/?trim=12&w=320&h=320&fit=contain&we&output=webp&q=80&url=" + API.enc(u.replacingOccurrences(of: "^https?://", with: "", options: .regularExpression))
}
struct Pic: View {
    let url: String?; var fallback: String? = nil; var placeholder = "📦"; var size: CGFloat = 40
    @State private var img: UIImage?
    @State private var dead = false
    var body: some View {
        ZStack {
            if let i = img ?? url.flatMap(ImageStore.shared.cached) { Image(uiImage: i).resizable().scaledToFit().transition(.opacity) }
            else if dead || url == nil { Text(placeholder).font(.system(size: size)).opacity(0.35) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: url) {
            guard let url else { return }
            if ImageStore.shared.cached(url) != nil { return }
            img = nil; dead = false
            var i = await ImageStore.shared.load(url)
            if i == nil, let fallback, !Task.isCancelled { i = await ImageStore.shared.load(fallback) }
            if Task.isCancelled { return }
            withAnimation(.easeOut(duration: 0.2)) { img = i; dead = i == nil }
        }
        .accessibilityHidden(true)
    }
}
struct StoreLogo: View {
    @Environment(AppState.self) private var app
    let store: Store; let size: CGFloat
    var body: some View {
        let u = app.logoURL(store)
        if store.logo == nil, let i = UIImage(named: "store_" + store.id) { Image(uiImage: i).resizable().scaledToFit().frame(width: size, height: size).clipShape(.rect(cornerRadius: size * 0.28)).accessibilityHidden(true) } else { Pic(url: u, placeholder: String(store.name.prefix(1)), size: size * 0.6).scaleEffect(u.contains("maskable") ? 1.9 : 1).frame(width: size, height: size).clipShape(.rect(cornerRadius: size * 0.28)) }
    }
}
struct StoreTag: View {
    @Environment(AppState.self) private var app
    let id: String; var size: CGFloat = 11
    var body: some View {
        let s = app.store(id)
        HStack(spacing: 5) { StoreLogo(store: s, size: size + 6).background(.white).clipShape(.circle); Text(s.name).font(.cairo(size, .extra)).lineLimit(1) }
            .padding(.vertical, 2).padding(.leading, 3).padding(.trailing, 9)
            .foregroundStyle(app.fg(id)).background(app.bg(id), in: .capsule)
    }
}
struct Skeleton: View {
    @State private var on = false
    var height: CGFloat = 300
    var body: some View {
        RoundedRectangle(cornerRadius: 20).fill(.white).frame(height: height)
            .overlay { LinearGradient(colors: [.clear, Color(hex: 0xeef0f4), .clear], startPoint: .leading, endPoint: .trailing).offset(x: on ? 240 : -240) }
            .clipShape(.rect(cornerRadius: 20))
            .onAppear { withAnimation(.linear(duration: 1.2).repeatForever(autoreverses: false)) { on = true } }
            .accessibilityHidden(true)
    }
}
struct Press: ButtonStyle { func makeBody(configuration c: Configuration) -> some View { c.label.scaleEffect(c.isPressed ? 0.97 : 1).animation(.easeOut(duration: 0.12), value: c.isPressed) } }
struct EmptyBox: View {
    let icon: String, text: String; var button: String? = nil; var action: () -> Void = {}
    var body: some View {
        VStack(spacing: 14) {
            Text(icon).font(.system(size: 44)); Text(text).font(.cairo(15)).foregroundStyle(Color.mute).multilineTextAlignment(.center)
            if let button { Button(button, action: action).font(.cairo(14, .extra)).foregroundStyle(Color.brand).padding(.horizontal, 18).frame(minHeight: 44).background(.white, in: .capsule).overlay(Capsule().stroke(Color.line)) }
        }.frame(maxWidth: .infinity).padding(.vertical, 50).padding(.horizontal, 24)
    }
}

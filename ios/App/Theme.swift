import SwiftUI
import UIKit
import Network

extension Color {
    init(hex: UInt) { self.init(red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255) }
    static let bg = Color(hex: 0xf4f5f8), ink = Color(hex: 0x14161c), mute = Color(hex: 0x6b7280), line = Color(hex: 0xe8eaf0)
    static let brand = Color(hex: 0xff6a2b), good = Color(hex: 0x0f9d58), bad = Color(hex: 0xe8263c), dark = Color(hex: 0x111827)
}
enum W: String { case medium = "Medium", bold = "Bold", extra = "ExtraBold", black = "Black" }
extension Font { static func cairo(_ s: CGFloat, _ w: W = .bold) -> Font { .custom("OroodCairo-" + w.rawValue, size: s) } }

// الصور من المتجر نفسه مباشرة (نسخة صغيرة لو المتجر بيدّيها)، والتصغير وقص الأبيض على الموبايل.
// خدمة wsrv.nl بقت احتياطي بس: كانت بترفض بريدفاست وبتعلّق على كارفور.
final class ImageStore: @unchecked Sendable {
    static let shared = ImageStore()
    private let mem: NSCache<NSString, UIImage> = { let c = NSCache<NSString, UIImage>(); c.totalCostLimit = 120 << 20; return c }()
    private let session: URLSession = {
        let c = URLSessionConfiguration.default; c.urlCache = nil; c.timeoutIntervalForRequest = 30; c.timeoutIntervalForResource = 180; c.httpMaximumConnectionsPerHost = 8
        c.httpAdditionalHeaders = ["Accept": "image/webp,image/png,image/jpeg,image/*;q=0.8"]; return URLSession(configuration: c)
    }()
    private let dir: URL = { let u = URL.cachesDirectory.appending(path: "img"); try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true); return u }()

    static func small(_ u: String, _ px: Int) -> String {
        guard let h = URL(string: u)?.host() else { return u }
        let q = u.contains("?") ? "&" : "?"
        if h == "talabat.dhmedia.io" || h == "images.deliveryhero.io" || h.hasSuffix("spinneys-egypt.com") || h.hasSuffix("hyperone.com.eg") { return u + q + "width=\(px)" }
        if h == "cdn.mafrservices.com" { return u + q + "im=Resize=\(px)" }
        if h == "f.nooncdn.com" { return u.replacingOccurrences(of: "width=400", with: "width=\(px)") }
        return u
    }
    private func key(_ u: String, _ px: Int) -> String { "\(px)|" + u }
    private func file(_ k: String) -> URL { var h: UInt64 = 5381; for b in k.utf8 { h = h &* 33 &+ UInt64(b) }; return dir.appending(path: String(h, radix: 36) + "-\(k.utf8.count)") }
    func cached(_ u: String, _ px: Int) -> UIImage? { mem.object(forKey: key(u, px) as NSString) }

    func load(_ u: String, _ px: Int, trim: Bool = true) async -> UIImage? {
        if let i = cached(u, px) { return i }
        let k = key(u, px), f = file(k)
        if let d = try? Data(contentsOf: f), let i = Self.decode(d, px, trim: false) { keep(i, k); return i }
        let direct = Self.small(u, px), proxy = "https://wsrv.nl/?w=\(px)&h=\(px)&fit=contain&we&output=webp&q=80&url=" + API.enc(u.replacingOccurrences(of: "^https?://", with: "", options: .regularExpression))
        // المتجر الأول، ولو اتأخر ٥ ثواني بنجرب الباقي معاه واللي يسبق يكسب
        let got = await withTaskGroup(of: UIImage?.self) { g -> UIImage? in
            g.addTask { await self.fetch(direct, px, trim) }
            var left = 1, extra = false
            g.addTask { try? await Task.sleep(for: .seconds(5)); return nil }; left += 1
            while left > 0, let r = await g.next() {
                left -= 1
                if let r { g.cancelAll(); return r }
                if !extra, !Task.isCancelled { extra = true; if direct != u { g.addTask { await self.fetch(u, px, trim) }; left += 1 }; g.addTask { await self.fetch(proxy, px, trim) }; left += 1 }
            }
            return nil
        }
        guard let got else { return nil }
        keep(got, k); if let d = got.jpegData(compressionQuality: 0.88) { try? d.write(to: f, options: .atomic) }
        return got
    }
    private func keep(_ i: UIImage, _ k: String) { mem.setObject(i, forKey: k as NSString, cost: (i.cgImage?.bytesPerRow ?? 0) * (i.cgImage?.height ?? 0)) }
    private func fetch(_ s: String, _ px: Int, _ trim: Bool) async -> UIImage? {
        guard let url = URL(string: s) ?? URL(string: s.addingPercentEncoding(withAllowedCharacters: .urlFragmentAllowed) ?? ""), let (d, _) = try? await session.data(from: url) else { return nil }
        return Self.decode(d, px, trim: trim)
    }
    /// بيرسم الصورة على خلفية بيضا بالمقاس المطلوب، وبيقص الفراغ الأبيض اللي حواليها (زي الموقع)
    static func decode(_ d: Data, _ px: Int, trim: Bool) -> UIImage? {
        guard let src = CGImageSourceCreateWithData(d as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
              let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: px] as CFDictionary) ?? UIImage(data: d)?.cgImage else { return nil }
        let k = min(1, CGFloat(px) / CGFloat(max(cg.width, cg.height))), w = max(1, Int(CGFloat(cg.width) * k)), h = max(1, Int(CGFloat(cg.height) * k))
        guard let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return UIImage(cgImage: cg) }
        c.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: w, height: h)); c.interpolationQuality = .high
        c.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let out = c.makeImage() else { return UIImage(cgImage: cg) }
        guard trim, let p = c.data?.assumingMemoryBound(to: UInt8.self) else { return UIImage(cgImage: out) }
        func ink(_ x: Int, _ y: Int) -> Bool { let i = (y * w + x) * 4; return p[i] < 243 || p[i + 1] < 243 || p[i + 2] < 243 }
        func row(_ y: Int) -> Bool { var n = 0; for x in stride(from: 0, to: w, by: 2) where ink(x, y) { n += 1; if n > 1 { return true } }; return false }
        func col(_ x: Int) -> Bool { var n = 0; for y in stride(from: 0, to: h, by: 2) where ink(x, y) { n += 1; if n > 1 { return true } }; return false }
        guard let t = (0..<h).first(where: row), let b = (0..<h).last(where: row), let l = (0..<w).first(where: col), let r = (0..<w).last(where: col), b - t > h / 12, r - l > w / 12 else { return UIImage(cgImage: out) }
        let m = 4, box = CGRect(x: max(0, l - m), y: max(0, t - m), width: min(w, r + m) - max(0, l - m), height: min(h, b + m) - max(0, t - m))
        return UIImage(cgImage: out.cropping(to: box) ?? out)
    }
}
/// بيعد كل مرة النت يرجع فيها أو التطبيق يتفتح
@MainActor @Observable final class Net {
    static let shared = Net()
    var tick = 0
    @ObservationIgnored private let m = NWPathMonitor()
    private init() { m.pathUpdateHandler = { p in if p.status == .satisfied { Task { @MainActor in Net.shared.tick += 1 } } }; m.start(queue: .main) }
}
struct Pic: View {
    let url: String?; var px = 400; var trim = true; var placeholder = "📦"; var size: CGFloat = 40
    @State private var img: UIImage?
    @State private var dead = false
    @State private var shown: String?
    @State private var again = 0
    var body: some View {
        ZStack {
            if let i = img { Image(uiImage: i).resizable().scaledToFit().transition(.opacity) }
            else if dead || (url ?? "").isEmpty { Text(placeholder).font(.system(size: size)).opacity(0.35) }
            else { RoundedRectangle(cornerRadius: 12).fill(Color(hex: 0xf4f5f8)).padding(size * 0.4) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onChange(of: Net.shared.tick) { if dead, img == nil { again += 1 } }
        .task(id: "\(again) \(url ?? "")") {
            guard let url, url.hasPrefix("http") else { dead = true; return }
            if shown == url, img != nil { return }
            shown = url; dead = false
            if let c = ImageStore.shared.cached(url, px) { img = c; return }
            for wait in [0.0, 2, 6] {       // النت ممكن يقطع لحظة: بنعيد المحاولة لوحدنا
                if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
                if Task.isCancelled { return }
                if let i = await ImageStore.shared.load(url, px, trim: trim) { if !Task.isCancelled { withAnimation(.easeOut(duration: 0.2)) { img = i; dead = false } }; return }
                if !Task.isCancelled { dead = true }
            }
        }
        .accessibilityHidden(true)
    }
}
struct StoreLogo: View {
    @Environment(AppState.self) private var app
    let store: Store; let size: CGFloat
    var body: some View {
        let u = app.logoURL(store)
        if store.logo == nil, let i = UIImage(named: "store_" + store.id) { Image(uiImage: i).resizable().scaledToFit().frame(width: size, height: size).clipShape(.rect(cornerRadius: size * 0.28)).accessibilityHidden(true) } else { Pic(url: u, px: 128, trim: false, placeholder: String(store.name.prefix(1)), size: size * 0.6).scaleEffect(u.contains("maskable") ? 1.9 : 1).frame(width: size, height: size).clipShape(.rect(cornerRadius: size * 0.28)) }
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

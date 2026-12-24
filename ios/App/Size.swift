import Foundation

// الحجم وسعر الكيلو من اسم المنتج — نفس قواعد الموقع بالظبط (متختبرة عليه في Tests)
struct PackSize { let q: Double, u: String, n: Double, label: String }

private let units: [String: String] = ["كجم": "كجم", "كيلوجرام": "كجم", "كيلو جرام": "كجم", "كيلو": "كجم", "ك": "كجم", "kilo": "كجم", "kg": "كجم", "kgs": "كجم", "k": "كجم", "جم": "جم", "جرام": "جم", "جرامات": "جم", "غرام": "جم", "غ": "جم", "ج": "جم", "g": "جم", "gm": "جم", "gms": "جم", "gr": "جم", "gram": "جم", "grams": "جم", "مل": "مل", "ملي": "مل", "مللي": "مل", "ملل": "مل", "ml": "مل", "لتر": "لتر", "ل": "لتر", "l": "لتر", "lt": "لتر", "ltr": "لتر", "liter": "لتر", "litre": "لتر", "liters": "لتر"]
private func rx(_ s: String, _ o: NSRegularExpression.Options = []) -> NSRegularExpression { try! NSRegularExpression(pattern: s, options: o) }
private let one = "(?:جم|جرام|مللي|ملي|مل|لتر|كجم|كيلو|gm|g|ml|l|kg)"
private let sizeRe = rx("(^|[^0-9.,/\\\\+a-z\\u0621-\\u064a])([0-9]+(?:[.,][0-9]+)?)\\s*-?\\s*(" + units.keys.sorted { $0.count == $1.count ? $0 < $1 : $0.count > $1.count }.joined(separator: "|") + ")(?![0-9a-z\\u0621-\\u064a])")
private let plusRe = rx("[0-9]\\s*\\+\\s*[0-9]"), res48 = rx("(?<![a-z0-9_])[48]k(?![a-z0-9_]).*|(?<![a-z0-9_])tv(?![a-z0-9_])|uhd|شاشة"), digK = rx("[0-9]\\s*k(?![a-z0-9_])")
private let cmRe = rx("سم|cm|inch|بوصة|مخدة|فوطة|فوطه|منشفة|كيس|اكياس|أكياس"), x1 = rx("[0-9]\\s*[x×*]\\s*1(?![0-9])")
private let packA = rx("(?:^|[^0-9.])([0-9]{1,2})\\s*[x×*]\\s*[0-9]+(?:[.,][0-9]+)?\\s*" + one), packB = rx("[0-9]\\s*" + one + "\\s*[x×*]\\s*([0-9]{1,2})(?![0-9.])")
private func has(_ r: NSRegularExpression, _ s: String) -> Bool { r.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) != nil }
private func group(_ r: NSRegularExpression, _ s: String, _ i: Int) -> String? { guard let m = r.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)), let g = Range(m.range(at: i), in: s) else { return nil }; return String(s[g]) }
private func trim0(_ d: Double, _ places: Int) -> String { var s = String(format: "%.\(places)f", locale: Locale(identifier: "en_US_POSIX"), d); if s.contains(".") { while s.hasSuffix("0") { s.removeLast() }; if s.hasSuffix(".") { s.removeLast() } }; return s }

func sizeOf(_ title: String) -> PackSize? {
    var t = title.lowercased()
    for (i, c) in "٠١٢٣٤٥٦٧٨٩".enumerated() { t = t.replacingOccurrences(of: String(c), with: String(i)) }
    t = t.replacingOccurrences(of: "٫", with: "."); for c in ["\u{200e}", "\u{200f}", "\u{0640}"] { t = t.replacingOccurrences(of: c, with: "") }
    func base(_ q: Double, _ u: String) -> (Double, String) { u == "كجم" ? (q * 1000, "جم") : u == "لتر" ? (q * 1000, "مل") : (q, u) }
    let all = sizeRe.matches(in: t, range: NSRange(t.startIndex..., in: t)).compactMap { m -> (Double, String)? in
        guard let a = Range(m.range(at: 2), in: t), let b = Range(m.range(at: 3), in: t), let q = Double(t[a].replacingOccurrences(of: ",", with: ".")), let u = units[String(t[b])], q > 0, q < 10000 else { return nil }
        return (q, u)
    }
    guard let f = all.first else { return nil }
    if Set(all.map { let b = base($0.0, $0.1); return "\(b.0)\(b.1)" }).count > 1 || has(plusRe, t) { return nil }
    let (q, u) = base(f.0, f.1)
    if q < 1 || q > 30000 || (has(res48, t) && has(digK, t)) { return nil }
    let cm = has(cmRe, t)
    if !cm && has(x1, t) { return nil }
    let m = cm ? nil : (group(packA, t, 1) ?? group(packB, t, 1))
    let n = m.flatMap(Double.init).flatMap { $0 > 1 ? $0 : nil } ?? 1
    let lb = q >= 1000 ? trim0(q / 1000, 2) + " " + (u == "جم" ? "كجم" : "لتر") : trim0(q, 1) + " " + u
    return PackSize(q: q, u: u, n: n, label: n > 1 ? "\(Int(n)) × \(lb)" : lb)
}

private let upNo = rx("[0-9]\\s*(?:w|watt|وات|v|فولت)(?![a-z\\u0621-\\u064a])|washing machine|washer|dryer|inverter|chopper|كبة|مكواة|iron(?![a-z0-9_])|ميكروويف|سخان|غلاي|خلاط|عجان|قلاي|شنط|حقيب|سلة|باسكت|ترمس|تيرمس|مج |كوب|علبة ثلاجة|علبه ثلاجه|طقم|حل[ةه] |طنجر|فرن|ثلاج|غسال|مكنس|كيس|أكياس|اكياس|مخد|فوط|منشف|لحاف|بطاني|سجاد|برفان|بارفان|عطر|سيروم|مكياج|روج|كونسيلر|ماسكارا|microwave|heater|kettle|blender|mixer|kitchen machine|fryer|oven|fridge|refrigerator|freezer|mini bar|minibar|backpack|(?<![a-z0-9_])bags?(?![a-z0-9_])|(?<![a-z0-9_])bin(?![a-z0-9_])|basket|container|thermos|flask|(?<![a-z0-9_])(?:mug|cup|jug|pot|edp|edt)(?![a-z0-9_])|cooker|vacuum|pillow|towel|duvet|perfume|parfum|serum|mascara|concealer|lipstick", [.caseInsensitive])
func unitPrice(_ title: String, _ price: Double) -> String? {
    guard price > 0, let z = sizeOf(title), !has(upNo, title) else { return nil }
    let q = z.q * z.n, u = price / q * 1000
    if q < 50 || z.q >= 20000 || u > 3000 || price > 2500 { return nil }
    return "\(z.u == "جم" ? "الكيلو" : "اللتر") بـ \(u >= 20 ? fmt(u) : trim0(u, 1)) ج"
}

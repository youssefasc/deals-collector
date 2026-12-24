import Foundation

struct Filter: Equatable, Hashable {
    var type = "", store = "", cat = "", sort = "new", q = ""
    var stores: [String] = []
    var pct = 0, since = 0
    var all = false
    static let page = 30
    var active: Int { (cat.isEmpty ? 0 : 1) + (pct > 0 ? 1 : 0) + (since > 0 ? 1 : 0) + (stores.isEmpty ? 0 : 1) }

    // buildQuery بتاعة الموقع
    func path(offset: Int, minDiscount: Int, live: [String], limit: Int = Filter.page) -> String {
        if !q.isEmpty {
            var p = "search?q=\(API.enc(q))&sort=\(sort)&limit=\(limit)&offset=\(offset)"
            let ss = store.isEmpty ? stores : [store]
            if !ss.isEmpty { p += "&stores=" + API.enc(ss.joined(separator: ",")) }
            if !cat.isEmpty { p += "&cat=" + cat }; if !type.isEmpty { p += "&type=" + type }
            if pct > 0 { p += "&pct=\(pct)" }; if since > 0 { p += "&since=\(since)" }
            return p
        }
        if all && !store.isEmpty {
            var p = "products?select=\(API.cols)&store=eq.\(store)&hidden=is.false&in_stock=is.true"
            if !cat.isEmpty { p += "&category=eq." + cat }
            let o = ["cheap": "price.asc", "exp": "price.desc", "pct": "discount_pct.desc.nullslast,last_change.desc"][sort] ?? "last_change.desc"
            return p + "&order=\(o)&limit=\(limit)&offset=\(offset)"
        }
        var p = "deals_feed?select=" + API.cols
        if !store.isEmpty { p += "&store=eq." + store } else if !stores.isEmpty { p += "&store=in.(" + stores.joined(separator: ",") + ")" }
        switch type {
        case "drop": p += "&drop_pct=gt.0"
        case "disc": p += "&discount_pct=gt.0"
        case "lowest": p += "&drop_pct=gt.0&low_at=not.is.null"
        default: if minDiscount > 0 && pct == 0 { p += "&or=(discount_pct.gte.\(minDiscount),drop_pct.gt.0)" }
        }
        if since > 0 {
            let t = Date(timeIntervalSince1970: ((Date().timeIntervalSince1970 - Double(since) * 3600) / 60).rounded(.down) * 60)
            let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime]; p += "&last_change=gte." + f.string(from: t)
        }
        if !cat.isEmpty { p += "&category=eq." + cat }
        if pct > 0 { p += "&discount_pct=gte.\(pct)" }
        let o = ["new": "last_change.desc", "score": "score.desc.nullslast,last_change.desc", "pct": "discount_pct.desc.nullslast", "low": "low_at.desc.nullslast", "cheap": "price.asc", "exp": "price.desc", "drop": "drop_pct.desc.nullslast,last_change.desc"][sort] ?? "last_change.desc"
        if (sort == "drop" || sort == "low") && type.isEmpty { p += "&drop_pct=gt.0" }
        p += "&order=\(o)&limit=\(limit)&offset=\(offset)"
        if store.isEmpty && stores.isEmpty { p += live.isEmpty ? "&store=not.in.(amazon,amazon_resale,amazon_now)" : "&store=in.(" + live.joined(separator: ",") + ")" }
        return p
    }
    func ok(_ b: Product) -> Bool {
        (type != "drop" || okDrop(b)) && (type != "lowest" || (okDrop(b) && b.price <= (b.lowPrice ?? 0))) && (type != "disc" || okDisc(b)) && (pct == 0 || (b.discountPct ?? 0) >= Double(pct))
    }
}

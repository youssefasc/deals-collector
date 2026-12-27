"""منتج اختفى من المتجر ٣ لفات كاملة ورا بعض (وعدّى عليه ساعة) = «غير متوفر» — من غير حذف.
لو اللفة ناقصة عن الطبيعي، أو المختفي أكتر من المعقول، منغيرش حاجة."""
import gzip, json, os, time, urllib.request


def read(req, timeout=60):
    """بيقرا الرد مضغوط (أقل ~٨٥٪ في استهلاك سوبابيز). لو السيرفر بعته من غير ضغط بيتقري عادي."""
    req.add_header("Accept-Encoding", "gzip")
    with urllib.request.urlopen(req, timeout=timeout) as r:
        b = r.read()
        return gzip.decompress(b) if (r.headers.get("Content-Encoding") or "").lower() == "gzip" else b


def stocked(store):
    """المتوفر دلوقتي في قاعدة البيانات: {pid: صف}."""
    out, off, key = {}, 0, os.environ["SUPABASE_KEY"]
    end = store[:-1] + chr(ord(store[-1]) + 1)   # كل id بيبدأ باسم المتجر: ندوّر في الجزء بتاعه بس (من غيره الطلب كان بيعدّي الحد)
    while True:
        req = urllib.request.Request(f"{os.environ['SUPABASE_URL']}/rest/v1/products?select=pid,price,list_price,url&store=eq.{store}&in_stock=is.true&id=gte.{store}:&id=lt.{end}&order=id&limit=1000&offset={off}",
                                     headers={"apikey": key, "Authorization": "Bearer " + key})
        rows = json.loads(read(req))
        out.update({str(r["pid"]): r for r in rows})
        if len(rows) < 1000:
            return out
        off += 1000


def item(store, r):
    p, l = float(r["price"]), r.get("list_price")
    l = float(l) if l and float(l) > p else None
    return {"store": store, "pid": str(r["pid"]), "price": p, "list_price": l,
            "discount_pct": round((1 - p / l) * 100) if l else None, "in_stock": False}


def lap(store, seen, complete, started, log=print, every=3 * 3600, max_share=0.2):
    """بتتنده في آخر كل لفة. بترجع المنتجات اللي المفروض تتكتب «غير متوفر»."""
    f = f"out/laps_{store}.json"
    try:
        st = json.load(open(f))
    except Exception:
        st = {"seen": {}, "laps": [], "sizes": [], "asked": 0}
    now, seen = time.time(), {str(x) for x in seen}
    for x in seen:
        st["seen"][x] = int(now)
    sizes = sorted(st["sizes"][-5:])
    ok = complete and len(seen) > 0 and (not sizes or len(seen) >= 0.9 * sizes[len(sizes) // 2])
    gone = []
    if ok:
        st["laps"] = (st["laps"] + [int(started)])[-3:]
        st["sizes"] = (st["sizes"] + [len(seen)])[-5:]
        st.setdefault("first", int(started))      # من إمتى بنسجل (قبل ساعة من التسجيل منحكمش على حد)
        cut = min(st["laps"][0], now - 3600)
        if len(st["laps"]) == 3 and now - st["asked"] > every and st["first"] <= cut:
            try:
                db = stocked(store)
                gone = [r for k, r in db.items() if st["seen"].get(k, 0) < cut]
                st["asked"] = int(now)
                if len(gone) > max_share * max(1, len(db)):
                    log(store, "المختفي كتير", len(gone), "من", len(db), "— مش هغيّر حاجة"); gone = []
                else:
                    log(store, "غير متوفر:", len(gone), "من", len(db))
            except Exception as e:
                log(store, "gone err", repr(e)[:120]); gone = []
    else:
        log(store, "لفة ناقصة — مش هتتحسب", len(seen), sizes)
    st["seen"] = {k: v for k, v in st["seen"].items() if v > now - 10 * 86400}
    os.makedirs("out", exist_ok=True)
    json.dump(st, open(f, "w"))
    return [item(store, r) for r in gone]

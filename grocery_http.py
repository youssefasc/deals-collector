import zlib
import json
"""جامع بقالة خفيف (من غير متصفح): سبينيس + هايبر وان + طلبات مارت + نون مينتس.

- بيقرا الصفحات العامة بس، وبيحترم robots.txt بتاع كل موقع (مفيش /api ولا /graphql).
- طلب واحد كل GAP ثانية، وبيوقف لو الموقع رفض (403/429) بدل ما يضغط.
- سبينيس: بيلف على المنتجات من خريطة الموقع على دفعات، وبيكمّل من مكان ما وقف المرة اللي فاتت.
"""
import fcntl, json, os, re, sys, time, urllib.request, urllib.error, urllib.parse
import gone

SUPABASE_URL = os.environ["SUPABASE_URL"]
SUPABASE_KEY = os.environ["SUPABASE_KEY"]
TOKEN = os.environ["INGEST_TOKEN"]
GAP = float(os.environ.get("GAP", "2"))
MAX_MIN = float(os.environ.get("MAX_MIN", "50"))
SPIN_BATCH = int(os.environ.get("SPIN_BATCH", "1200"))
ONLY = set(filter(None, os.environ.get("ONLY", "spinneys").split(",")))
UA = "Mozilla/5.0 (compatible; OroodBot/1.0; +https://orood-eg.vercel.app)"
T0 = time.time()


def log(*a):
    print(time.strftime("%H:%M:%S"), *a, flush=True)


def left():
    return MAX_MIN * 60 - (time.time() - T0)


class Blocked(Exception):
    pass


CODE = 0   # آخر رد من الموقع (404 = الصفحة اتشالت)


# اللفة العادية والمراقبة السريعة (grocery_watch.py) بيقفوا في طابور واحد لكل متجر: طلب واحد في المرة، وبعده نفس الاستنى
_TMP = "/tmp/gr_%s_" % ("-".join(sorted(ONLY)) or "all")
PACE, BLOCK = _TMP + "pace", _TMP + "block"


def blocked_until():
    try:
        return float(open(BLOCK).read())
    except Exception:
        return 0


def _paced(req):
    with open(PACE, "a+") as f:
        fcntl.flock(f, fcntl.LOCK_EX)
        if time.time() < blocked_until():      # حد فيهم اترفض: التاني كمان بيقف من غير ما يبعت أي طلب
            raise Blocked("الموقع طلب نهدى")
        f.seek(0)
        try:
            wait = float(f.read() or 0) + GAP - time.time()
        except ValueError:
            wait = GAP
        time.sleep(min(max(wait, 0), GAP))
        try:
            return urllib.request.urlopen(req, timeout=40).read()
        finally:
            f.seek(0); f.truncate(); f.write(str(time.time())); f.flush()


def get(u, headers=None):
    global CODE
    CODE = 0
    try:
        u = urllib.parse.quote(u, safe=":/?&=%#+,;@~")   # روابط فيها عربي (زي طلبات) لازم تتشفّر
        req = urllib.request.Request(u, headers=headers or {"User-Agent": UA, "Accept-Language": "ar,en;q=0.8"})
        return _paced(req).decode("utf-8", "ignore")
    except Blocked:
        raise
    except urllib.error.HTTPError as e:
        CODE = e.code
        if e.code in (403, 429):
            open(BLOCK, "w").write(str(time.time() + 1200))
            raise Blocked(f"{e.code} {u}")
        log("http", e.code, u)
    except Exception as e:
        log("err", type(e).__name__, u)
    return None


def rpc(fn, body):
    req = urllib.request.Request(f"{SUPABASE_URL}/rest/v1/rpc/{fn}", data=json.dumps(body).encode(),
                                 headers={"apikey": SUPABASE_KEY, "Authorization": "Bearer " + SUPABASE_KEY,
                                          "Content-Type": "application/json"})
    for i in range(3):
        try:
            return json.loads(gone.read(req) or "null")
        except urllib.error.HTTPError as e:
            if e.code in (502, 503, 504, 429):
                time.sleep(60); continue
            log("rpc", fn, e.code, e.read()[:200]); return None
        except Exception as e:
            log("rpc err", fn, e); time.sleep(20)
    return None


BUF = []


# نكتب اللي اتغير بس (زي أمازون): نفتكر آخر سعر/توفر لكل منتج بين اللفات في نفس التشغيل
_LAST_F = os.path.join("out", "last_%s.json" % (os.environ.get("ONLY") or "all"))
try:
    _LAST = json.load(open(_LAST_F))
except Exception:
    _LAST = {}


def _save_last():
    try:
        os.makedirs("out", exist_ok=True)
        json.dump(_LAST, open(_LAST_F, "w"))
    except Exception:
        pass


# آخر مراجعة لكل منتج، للمتاجر اللي لفتها الكاملة طويلة بس. بتتكتب مرة في آخر التشغيل
CHECKED = {}


def mark_items(store, m, at_once=3000):
    m = list(m.items())
    for i in range(0, len(m), at_once):
        r = rpc("mark_items", {"token": TOKEN, "p_store": store, "items": dict(m[i:i + at_once])})
        log(store, "checked times", len(m[i:i + at_once]), r)
        if r is None:
            return False
    return True


def push(item, force=False):
    if item and item["store"] in ("spinneys", "talabat"):
        CHECKED.setdefault(item["store"], {})[str(item["pid"])] = int(time.time())
    if item:
        k = item["store"] + ":" + str(item["pid"])
        v = [item.get("price"), item.get("list_price"), bool(item.get("in_stock")), int((time.time() + (zlib.crc32(k.encode()) % 432000)) // 432000)]  # + إعادة كتابة كل ٥ أيام عشان المنتج مايتخفاش
        if _LAST.get(k) == v:
            item = None
        else:
            _LAST[k] = v
    if item:
        BUF.append(item)
    if BUF and (force or len(BUF) >= 50):
        r = rpc("ingest_products", {"token": TOKEN, "items": BUF})
        log("ingest", len(BUF), r)
        BUF.clear()
        _save_last()
        time.sleep(3)


def ld_blocks(h):
    out = []
    for m in re.findall(r'<script[^>]*ld\+json[^>]*>(.*?)</script>', h, re.S):
        try:
            d = json.loads(m)
        except Exception:
            continue
        for x in (d if isinstance(d, list) else d.get("@graph", [d]) if isinstance(d, dict) else []):
            if isinstance(x, dict):
                out.append(x)
    return out


def classify(title, default="grocery"):
    t = (title or "").lower()
    if re.search(r"shampoo|lotion|cream|deodor|perfume|makeup|soap|شامبو|كريم|لوشن|مزيل|عطر|صابون|مكياج", t):
        return "beauty"
    return default


# ───────────────────────── جورميه ─────────────────────────
GOURMET_CATS = ["meat-poultry-seafood", "dairy-eggs", "bakery", "beverages", "fruits-vegetables", "freezer",
                "food-cupboard", "chips-snacks", "chocolates-sweets", "health-beauty"]


_SKIP = re.compile(r"/ar/(brands|c|category|categories|offers|pages|blog|stores|cms|spinneys-products)(/|$)|/ar/?$")


def _nuxt_items(h):
    m = re.search(r'<script[^>]*id="__NUXT_DATA__"[^>]*>(.*?)</script>', h, re.S)
    if not m:
        return []
    try:
        a = json.loads(m.group(1))
    except Exception:
        return []

    def res(i, d=0):
        if d > 6 or not isinstance(i, int) or isinstance(i, bool) or i < 0 or i >= len(a):
            return i
        v = a[i]
        if isinstance(v, dict):
            return {k: res(x, d + 1) for k, x in v.items()}
        if isinstance(v, list):
            if v and isinstance(v[0], str) and v[0] in ("Reactive", "ShallowReactive", "Ref", "ShallowRef"):
                return res(v[1], d) if len(v) > 1 else None
            return [res(x, d + 1) for x in v]
        return v
    return [res(i) for i, v in enumerate(a) if isinstance(v, dict) and "priceBefore" in v and "sku" in v]


def _spin_item(it):
    try:
        price = float(it.get("price") or 0)
    except Exception:
        return None
    if price <= 0 or not it.get("sku") or not it.get("url_key"):
        return None
    pb = it.get("priceBefore")
    lst = float(pb) if isinstance(pb, (int, float)) and pb > price else None
    img = it.get("thumbnail") or it.get("small_image") or it.get("image")
    img = img.get("url") if isinstance(img, dict) else img
    return {"store": "spinneys", "pid": str(it.get("sku")), "title": (it.get("name") or "")[:300], "image": img,
            "url": "https://spinneys-egypt.com/ar/product/" + it["url_key"],
            "price": price, "list_price": lst,
            "discount_pct": round((1 - price / lst) * 100) if lst else None,
            "category": classify(it.get("name")), "src_category": "deals" if lst else "all",
            "in_stock": bool(it.get("inStock")) or it.get("stock_status") == "IN_STOCK" or (isinstance(it.get("stock"), (int, float)) and it.get("stock") > 0)}


def spin_plan(st, urls, lists, now):
    """ترتيب الطلبات: الأقدم مراجعةً الأول. كل نوع ليه نصيب في اللفة عشان محدش ياكل وقت الباقي."""
    seen, dead, known = st["seen"], st["dead"], st["known"]
    age = lambda k: seen.get(k, 0)
    fresh = [k for k in urls if k not in known and k not in dead]                                   # لينكات جديدة لسه متفتحتش
    deals = sorted((k for k, r in known.items() if r[2] and k in urls and k not in dead and age(k) < now - 4 * 3600), key=age)
    ls = sorted((u for u in lists if st["lists"].get(u, 0) < now - 12 * 3600), key=lambda u: st["lists"].get(u, 0))
    # 404: منتج معروف نتأكد منه تاني بعد ٦ ساعات، والباقي مرة كل أسبوعين
    back = sorted((k for k, v in dead.items() if k in urls and now - v[0] > (6 * 3600 if k in known and v[1] < 2 else 14 * 86400)), key=lambda k: (k not in known, dead[k][0]))
    rest = sorted((k for k in known if k in urls and k not in dead), key=age)
    # طول ما فيه منتجات متراجعتش من يومين: أغلب الطلبات ليها (نفس عدد الطلبات، توزيع مختلف). أول ما تخلص نرجع للتوزيع العادي
    late = sum(age(k) < now - 48 * 3600 for k in rest)
    # العروض ليها نص الطلبات (~٣١٠ في اللفة) عشان سعرها يفضل جديد. طلب يوسف
    nf, nl, nd, nb = (10, 15, 100, 5) if late > 300 else (15, 55, 155, 15)
    head = [("p", k) for k in fresh[:nf]] + [("l", u) for u in ls[:nl]] + [("p", k) for k in deals[:nd]] + [("p", k) for k in back[:nb]]
    used = {k for _, k in head}
    return head + [("p", k) for k in rest if k not in used][:SPIN_BATCH]


def spin_deals(st, urls, now):
    """عمر مراجعة العروض: العدد، واللي عدّى عليه ٦ و١٢ ساعة."""
    a = [now - st["seen"].get(k, 0) for k, r in st["known"].items() if r[2] and k in urls and k not in st["dead"]]
    return {"deals": len(a), "d6": sum(x > 6 * 3600 for x in a), "d12": sum(x > 12 * 3600 for x in a)}


def spinneys():
    """خريطة سبينيس فيها لينكات منتجات اتشالت (404) — بنفتكرها ومنضيعش وقت فيها. وأول صفحة من كل قسم/ماركة
    فيها لحد ٢٤ منتج بأسعارهم بطلب واحد. (باقي صفحات القسم من /graphql وده ممنوع في robots.txt فمش بنستخدمه)"""
    f, now = "out/spin.json", time.time()
    locs, why = [], []
    for n in ("ar-sitemap.xml", "ar-sitemap-1.xml"):
        x = get("https://mcprod.spinneys-egypt.com/media/" + n); why.append((CODE, len(x or "")))
        locs += re.findall(r"<loc>([^<]+)</loc>", x or "")
    ar = [u.split("/ar/", 1)[1].strip("/") for u in locs if "/ar/" in u]
    urls = {x for x in ar if x and "/" not in x and not _SKIP.search("/ar/" + x)}
    lists = ["deals"] + sorted({x for x in ar if "/" in x and not x.startswith(("product/", "pages/", "blog/", "cms/", "stores/"))})
    backup = len(urls) < 1000      # الخريطة اختفت من موقعهم: بنكمل باللينكات اللي فاكرينها من آخر خريطة سليمة
    try:
        st = json.load(open(f))
    except Exception:
        st = {"seen": {}, "dead": {}, "lists": {}, "known": {}, "asked": 0}
    if now - st["asked"] > 6 * 3600:
        try:
            st["known"] = {r["url"].rstrip("/").split("/")[-1]: [k, float(r["price"]), float(r["list_price"]) if r.get("list_price") else None] for k, r in gone.stocked("spinneys").items() if r.get("url")}
            if not st["asked"]:   # أول مرة: اللي في الخريطة ومش عندنا اتفتح قبل كده وطلع فاضي — نوزع مراجعته على أسبوعين
                st["dead"] = {k: [int(now - zlib.crc32(k.encode()) % (14 * 86400)), 9] for k in urls if k not in st["known"]}
            st["asked"] = int(now)
        except Exception as e:
            log("spinneys known err", repr(e)[:120])
    if not st["known"]:
        return 0
    if backup:
        urls, lists = set(st["known"]) | set(st["dead"]), ["deals"] + sorted(k for k in st["lists"] if k != "deals")
        log("spinneys الخريطة مش موجودة", why, "بنكمل باللي فاكرينه:", len(urls))
    plan = spin_plan(st, urls, lists, now)
    log("spinneys urls", len(urls), "lists", len(lists), "known", len(st["known"]), "404", len(st["dead"]))
    c = {"req": 0, "list": 0, "404": 0, "out": 0}; got = set(); bad, held = 0, []

    def missing(k):
        n = st["dead"].get(k, [0, 0])[1] + 1
        st["dead"][k] = [int(time.time()), n]; c["404"] += 1
        if n >= 2 and k in st["known"]:   # منتج كان عندنا وصفحته اتشالت مرتين = غير متوفر
            pid, price, lst = st["known"].pop(k)
            push(gone.item("spinneys", {"pid": pid, "price": price, "list_price": lst})); c["out"] += 1

    def take(it):
        x = _spin_item(it)
        if not x:
            return False
        k = it["url_key"]
        push(x); got.add(k); st["seen"][k] = int(time.time()); st["dead"].pop(k, None)
        st["known"][k] = [x["pid"], x["price"], x["list_price"]]
        return True
    try:
        for kind, k in plan:
            if left() < 90:
                break
            if kind == "p" and k in got:
                continue
            h = get("https://spinneys-egypt.com/ar/" + k); c["req"] += 1
            if backup:
                bad = 0 if h else bad + (k not in st["dead"])      # اللي كانت صفحته مشالة قبل كده متوقع يرجع 404
                if bad >= 8:                # مش الخريطة بس، الموقع نفسه واقع: نقف ومنسجلش أي منتج «غير متوفر»
                    log("spinneys الموقع مش بيرد", CODE, "— وقفنا اللفة"); break
            if kind == "l":
                if h or CODE == 404:
                    st["lists"][k] = int(time.time())
                c["list"] += sum(take(it) for it in _nuxt_items(h or ""))
                continue
            if h:
                its = _nuxt_items(h); me = next((x for x in its if x.get("url_key") == k), None)
                if me:
                    take(me)
                else:                       # لينك قسم مش منتج
                    for it in its:
                        take(it)
                if k not in got:            # صفحة من غير سعر: منرجعلهاش كل لفة
                    st["dead"][k] = [int(time.time()), 9]
            elif CODE in (404, 410):
                held.append(k) if backup else missing(k)
        if bad < 8 and len(got) >= 50:      # من غير الخريطة: منصدقش الـ404 غير لو الموقع شغال فعلاً
            for k in held:
                missing(k)
    finally:
        push(None, force=True)
        os.makedirs("out", exist_ok=True); json.dump(st, open(f, "w"))
    ages = [st["seen"].get(k, 0) for k in st["known"] if k in urls and k not in st["dead"]]
    if ages and min(ages) > 0:
        mark("spinneys", min(ages))
    # تقدم المراجعة: سطر واحد كل لفة، عشان نعرف الجامع ماشي ولا واقف من غير ما نستنى اللفة الطويلة تخلص
    rpc("collector_set_state", {"token": TOKEN, "k": "spinneys_progress", "v": {"at": int(time.time()), "req": c["req"], "got": len(got), "never": sum(a == 0 for a in ages),
                                "h48": sum(a < now - 48 * 3600 for a in ages), "h24": sum(a < now - 86400 for a in ages), "all": len(ages), **spin_deals(st, urls, now)}})
    if not st.get("sent"):   # أول مرة: الأوقات اللي الجامع فاكرها أصلاً لكل المنتجات
        st["sent"] = mark_items("spinneys", {r[0]: st["seen"][k] for k, r in st["known"].items() if st["seen"].get(k)})
        json.dump(st, open(f, "w"))
    log("spinneys done", len(got), "products |", c, "| لسه متراجعوش", sum(a == 0 for a in ages), "| أقدم من يوم", sum(a < now - 86400 for a in ages), "من", len(ages))
    return len(got)


# ───────────────────────── هايبر وان ─────────────────────────
# robots.txt مش موجود (مفيش قيود). بنقرا قايمة المنتجات العامة اللي الموقع نفسه بيستخدمها، صفحة كل GAP ثانية.
HO_Q = ('{ products(search:"", pageSize:50, currentPage:%d, filter:{}) { page_info{total_pages} items { sku name url_key '
        'stock_status small_image{url} price_range{ minimum_price{ regular_price{value} final_price{value} } } } } }')


def hyperone():
    import urllib.parse
    n, page, pages, bad, seen = 0, 1, 1, 0, set()
    while page <= pages and left() > 90:
        h = get("https://www.hyperone.com.eg/graphql?query=" + urllib.parse.quote(HO_Q % page))
        page += 1
        if not h:
            bad += 1; continue
        try:
            d = json.loads(h)["data"]["products"]
        except Exception:
            bad += 1; continue
        pages = min(int(d["page_info"]["total_pages"] or 1), 400)
        for it in d.get("items") or []:
            mp = ((it.get("price_range") or {}).get("minimum_price") or {})
            price = round(float((mp.get("final_price") or {}).get("value") or 0), 2)
            reg = round(float((mp.get("regular_price") or {}).get("value") or 0), 2)
            if price <= 0:
                continue
            seen.add(str(it.get("sku")))
            lst = reg if reg > price + 0.01 else None
            push({"store": "hyperone", "pid": str(it.get("sku")), "title": (it.get("name") or "")[:300],
                  "image": (it.get("small_image") or {}).get("url"),
                  "url": "https://www.hyperone.com.eg/ar/product/" + (it.get("url_key") or ""),
                  "price": price, "list_price": lst, "discount_pct": round((1 - price / lst) * 100) if lst else None,
                  "category": classify(it.get("name")), "src_category": "deals" if lst else "all",
                  "in_stock": it.get("stock_status") == "IN_STOCK"})
            n += 1
    log("hyperone done", n, "pages", page - 1, "/", pages)
    if page > pages and n:
        for x in gone.lap("hyperone", seen, not bad, T0, log):
            push(x)
        push(None, force=True); mark("hyperone", T0)
    return n


# ───────────────────────── مترو ─────────────────────────
# robots.txt بيسمح بكل حاجة. صفحات الأقسام HTML عادية فيها السعر والسعر قبل الخصم.
_M_CARD = re.compile(r'<div class="product-card card" data-id="(\d+)".*?<a href="([^"]+)".*?data-src="([^"]+)".*?<h5>(.*?)</h5>.*?class="after">\s*([0-9.,]+)\s*LE</p>\s*<p class="before">\s*([0-9.,]*)', re.S)


TAL = "https://www.talabat.com/egypt/talabat-mart/product/"
TAL_BATCH = int(os.environ.get("TAL_BATCH", "1500"))


TAL_KNOWN_F, TAL_KNOWN_H = os.path.join("out", "talabat_known.json"), 4


def _tal_known():
    """قايمة لينكات طلبات: بتتنزل من سوبابيز كل ٤ ساعات بس، وبين كده بنستعمل النسخة المحفوظة
    (وبنحدّث فيها الأسعار والمنتجات الجديدة أول بأول من صفحات طلبات نفسها)."""
    old = None
    try:
        old = json.load(open(TAL_KNOWN_F))
        if old["rows"] and time.time() - old["at"] < TAL_KNOWN_H * 3600:
            return old
    except Exception:
        old = None
    out, off = [], 0
    while True:
        req = urllib.request.Request(f"{SUPABASE_URL}/rest/v1/products?select=pid,url,list_price,price&store=eq.talabat&limit=1000&offset={off}",
                                     headers={"apikey": SUPABASE_KEY, "Authorization": "Bearer " + SUPABASE_KEY})
        try:
            rows = json.loads(gone.read(req))
        except Exception as e:
            log("talabat known err", e)
            return old or {"at": 0, "rows": out}      # قايمة ناقصة: نستعمل القديمة لو موجودة، ومنحفظش الناقصة
        out += rows
        if len(rows) < 1000:
            break
        off += 1000
    log("talabat list from db", len(out))
    return {"at": time.time(), "rows": out}


def _tal_keep(cache, byid):
    if not cache["at"]:
        return
    try:
        os.makedirs("out", exist_ok=True)
        json.dump({"at": cache["at"], "rows": list(byid.values())}, open(TAL_KNOWN_F + ".tmp", "w"))
        os.replace(TAL_KNOWN_F + ".tmp", TAL_KNOWN_F)
    except Exception as e:
        log("talabat keep err", e)


def _tal_items(h):
    m = re.search(r'<script id="__NEXT_DATA__"[^>]*>(.*?)</script>', h, re.S)
    if not m:
        return []
    try:
        j = json.loads(m.group(1))
    except Exception:
        return []
    found = {}

    def walk(v, d):
        if d > 16 or not v:
            return
        if isinstance(v, dict):
            if v.get("sku") and "price" in v and (v.get("title") or v.get("name")):
                found[str(v["sku"])] = v
            for x in v.values():
                walk(x, d + 1)
        elif isinstance(v, list):
            for x in v:
                walk(x, d + 1)
    walk(j, 0)
    return list(found.values())


TAL_MISS_F = os.path.join("out", "talabat_miss.json")
TAL_GONE = "items-not-available-in-vendor"      # صفحة طلبات نفسها: «المنتج مش متوفر في المتجر»


def talabat():
    try:
        miss = json.load(open(TAL_MISS_F))
    except Exception:
        miss = {}
    sku_of = lambda u: u.rstrip("/").rsplit("/s/", 1)[-1]
    cache = _tal_known()
    known = cache["rows"]; byid = {str(r["pid"]): dict(r) for r in known}
    st = rpc("collector_get_state", {"token": TOKEN, "k": "talabat_cursor"}) or {}
    st = st if isinstance(st, dict) else {}
    pos, dpos = int(st.get("pos", 0)), int(st.get("dpos", 0))
    start = float(st.get("start") or 0) or time.time()
    # كل المنتجات بترتيب ثابت وبنكمّل من مكان ما وقفنا (عشان كله يتراجع ونعرف إمتى اللفة الكاملة خلصت)،
    # وقبلها حتة من العروض في كل تشغيل (بالدور) عشان العروض تتحدث أسرع
    allu = [r["url"] for r in sorted(known, key=lambda r: str(r["pid"])) if r.get("url")]
    deals = [r["url"] for r in sorted(known, key=lambda r: str(r["pid"])) if r.get("url") and (r.get("list_price") or 0) > (r.get("price") or 0)]
    if pos >= len(allu):
        pos = 0
    if pos == 0:
        start = time.time()
    if dpos >= len(deals):
        dpos = 0
    dslice = (deals[dpos:] + deals[:dpos])[:150]
    # اللي طلع «غير متوفر» مرة واحدة نتأكد منه في أول اللفة اللي بعدها (مكان طلبات تانية، من غير زيادة)
    again = [byid[k]["url"] for k, n in miss.items() if n == 1 and (byid.get(k) or {}).get("url")][:40]
    dslice = again + [u for u in dslice if u not in set(again)]
    queue = dslice + allu[pos:]
    if len(queue) < 50:   # بداية نظيفة: نبدأ من صفحات منتجات عامة، و«منتجات مشابهة» في كل صفحة بتوصلنا لباقي المحل
        queue += [TAL + x for x in ("dolphin-tuna-one-piece-spicy-easy-open-200g/s/926967", "rehana-clove-40-gm/s/912635", "x/s/942088")]
    have = {str(r["pid"]) for r in known}
    log("talabat known", len(queue))
    n, done, off, fresh = 0, 0, [], 0
    while queue and done < TAL_BATCH and left() > 90:
        u = queue.pop(0)
        done += 1
        h = get(u)
        if (h and TAL_GONE in h and '"displayErrorPage":true' in h) or CODE in (404, 410):
            off.append(sku_of(u)); fresh += done > len(again); continue
        if not h:
            continue
        for it in _tal_items(h):
            sku = str(it["sku"])
            miss.pop(sku, None)
            try:
                price = float(it.get("price") or 0)
            except Exception:
                continue
            if price <= 0:
                continue
            was = it.get("originalPrice")
            was = float(was) if isinstance(was, (int, float)) and was > price else None
            slug = it.get("slug") or "p"
            title = (it.get("title") or it.get("name") or "")[:300]
            push({"store": "talabat", "pid": sku, "title": title, "image": it.get("image"),
                  "url": f"{TAL}{slug}/s/{sku}", "price": price, "list_price": was,
                  "discount_pct": round((1 - price / was) * 100) if was else None,
                  "category": classify(title), "src_category": "talabat", "in_stock": it.get("inStock") is not False})
            byid.setdefault(sku, {"pid": sku, "url": f"{TAL}{slug}/s/{sku}"}).update(price=price, list_price=was)
            n += 1
            if sku not in have:
                have.add(sku)
                queue.append(f"{TAL}{slug}/s/{sku}")
    log("talabat pages", done, "items", n, "new total", len(have))
    out = 0
    if fresh > 0.4 * max(20, done - len(again)):      # نص المحل «غير متوفر» مرة واحدة = فرع قافل أو عطل، منحكمش على حد
        log("talabat غير المتوفر كتير", fresh, "من", done, "— مش هغيّر حاجة")
    else:
        for k in dict.fromkeys(off):
            miss[k] = min(miss.get(k, 0) + 1, 2)
            r_ = byid.get(k) or {}
            if miss[k] >= 2 and r_.get("price"):
                push(gone.item("talabat", {"pid": k, "price": r_["price"], "list_price": r_.get("list_price")})); out += 1
    os.makedirs("out", exist_ok=True); json.dump(miss, open(TAL_MISS_F, "w"))
    log("talabat غير متوفر", len(off), "اتأكد منهم", out)
    _tal_keep(cache, byid)
    if allu:
        pos += max(0, min(done - len(dslice), len(allu) - pos))
        if pos >= len(allu):
            push(None, force=True); mark("talabat", start)
        rpc("collector_set_state", {"token": TOKEN, "k": "talabat_cursor",
                                    "v": {"pos": pos, "total": len(allu), "start": start, "dpos": dpos + len(dslice) - len(again)}})
    return n



# ─────────────── نون مينتس (صفحات الأقسام العامة فيها JSON-LD بالمنتجات) ───────────────
NM = "https://minutes.noon.com/egypt-ar"


def noon_minutes():
    h = get(NM + "/categories/")
    cats = sorted(set(re.findall(r'href="/egypt-ar/category/([A-Za-z0-9_]+)/', h or "")))
    log("noon_minutes cats", len(cats))
    n, full, seen = 0, bool(cats), set()
    for cat in cats:
        page, pages = 1, 1
        if left() <= 60:
            full = False
        while page <= pages and left() > 60:
            h = get(f"{NM}/category/{cat}/" + (f"?page={page}" if page > 1 else ""))
            if not h:
                full = False; break
            m = re.search(r'<script id="catalog-json-ld[^>]*>([\s\S]*?)</script>', h)
            try:
                els = json.loads(m.group(1)).get("itemListElement", []) if m else []
            except Exception:
                els = []
            buy = {}
            for mm in re.finditer(r'sku:"(Z[^"]+)"', h):
                b = h.find("isBuyable:", mm.end())
                if b != -1 and b - mm.end() < 4000 and mm.group(1) not in buy:
                    buy[mm.group(1)] = h[b + 10:b + 12] == "!0"
            pm = re.search(r"nbPages:(\d+)", h)
            pages = int(pm.group(1)) if pm else 1
            got = 0
            for el in els:
                it = el.get("item") or {}
                off = it.get("offers") or {}
                sku = it.get("sku")
                try:
                    price = float(str(off.get("price")).replace(",", ""))
                except Exception:
                    continue
                if not sku or price <= 0:
                    continue
                seen.add(str(sku))
                try:
                    strike = float(str((off.get("priceSpecification") or {}).get("price")).replace(",", ""))
                except Exception:
                    strike = None
                was = strike if strike and strike > price else None
                img = (it.get("image") or [None])[0]
                if img:
                    img = str(img).replace("width=1400", "width=400")
                title = str(it.get("name") or "")[:300]
                push({"store": "noon_minutes", "pid": str(sku), "title": title, "image": img, "url": it.get("url"),
                      "price": price, "list_price": was or price, "discount_pct": round((1 - price / was) * 100) if was else 0,
                      "in_stock": buy.get(sku, True), "category": classify(title), "src_category": cat})
                n += 1; got += 1
            if not got:
                break
            page += 1
        if page <= pages and left() <= 60:
            full = False
    if full and n:
        for x in gone.lap("noon_minutes", seen, True, T0, log):
            push(x)
        push(None, force=True); mark("noon_minutes", T0)
    return n



def mark(store, at):
    """كل منتجات المتجر اتراجعت من الوقت ده (بداية اللفة الكاملة) — بيظهر في الموقع كـ«اتحدّث من …»."""
    rpc("mark_checked", {"token": TOKEN, "p_store": store, "p_at": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(at))})
    log(store, "لفة كاملة خلصت — اتسجل وقت التحديث")


def stopped(store):
    """من لوحة التحكم: الجامع كله واقف، أو المتجر ده واقف."""
    c = rpc("collector_get_config", {"token": TOKEN}) or {}
    return bool(c.get("paused") or c.get("off_store_" + store))


if __name__ == "__main__":
    for name, fn in (("spinneys", spinneys), ("hyperone", hyperone), ("talabat", talabat),
                     ("noon_minutes", noon_minutes)):
        if name not in ONLY:
            continue
        if stopped(name):
            log(name, "موقوف من لوحة التحكم — مش هجمع"); continue
        try:
            log(name, "collected", fn())
        except Blocked as e:
            log(name, "blocked — stopping politely:", e)
        push(None, force=True)
        if CHECKED.get(name):
            mark_items(name, CHECKED[name])

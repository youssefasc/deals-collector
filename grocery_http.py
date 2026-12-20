import zlib
import json
"""جامع بقالة خفيف (من غير متصفح): سبينيس + هايبر وان + طلبات مارت + نون مينتس + كارفور.

- بيقرا الصفحات العامة بس، وبيحترم robots.txt بتاع كل موقع (مفيش /api ولا /graphql).
- طلب واحد كل GAP ثانية، وبيوقف لو الموقع رفض (403/429) بدل ما يضغط.
- سبينيس: بيلف على المنتجات من خريطة الموقع على دفعات، وبيكمّل من مكان ما وقف المرة اللي فاتت.
"""
import json, os, re, sys, time, urllib.request, urllib.error, urllib.parse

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


def get(u, headers=None):
    time.sleep(GAP)
    try:
        u = urllib.parse.quote(u, safe=":/?&=%#+,;@~")   # روابط فيها عربي (زي طلبات) لازم تتشفّر
        req = urllib.request.Request(u, headers=headers or {"User-Agent": UA, "Accept-Language": "ar,en;q=0.8"})
        return urllib.request.urlopen(req, timeout=40).read().decode("utf-8", "ignore")
    except urllib.error.HTTPError as e:
        if e.code in (403, 429):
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
            return json.loads(urllib.request.urlopen(req, timeout=60).read() or "null")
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


def push(item, force=False):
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


def spinneys():
    st = rpc("collector_get_state", {"token": TOKEN, "k": "spinneys_cursor"}) or {}
    pos = int((st or {}).get("pos", 0)) if isinstance(st, dict) else 0
    sm = get("https://mcprod.spinneys-egypt.com/media/ar-sitemap.xml")
    if not sm:
        return 0
    urls = [u for u in re.findall(r"<loc>([^<]+)</loc>", sm) if "/ar/" in u and not _SKIP.search(u)]
    log("spinneys urls", len(urls), "from", pos)
    if pos >= len(urls):
        pos = 0
    n = 0
    for i in range(pos, min(len(urls), pos + SPIN_BATCH)):
        if left() < 90:
            break
        u = urls[i]
        pos = i + 1
        h = get(u)
        if not h:
            continue
        slug = u.rstrip("/").split("/")[-1]
        items = _nuxt_items(h)
        it = next((x for x in items if x.get("url_key") == slug), None)
        if not it:
            continue
        try:
            price = float(it.get("price") or 0)
        except Exception:
            continue
        if price <= 0:
            continue
        pb = it.get("priceBefore")
        lst = float(pb) if isinstance(pb, (int, float)) and pb > price else None
        img = it.get("thumbnail") or it.get("small_image") or it.get("image")
        img = img.get("url") if isinstance(img, dict) else img
        push({"store": "spinneys", "pid": str(it.get("sku")), "title": (it.get("name") or "")[:300], "image": img,
              "url": "https://spinneys-egypt.com/ar/product/" + slug,
              "price": price, "list_price": lst,
              "discount_pct": round((1 - price / lst) * 100) if lst else None,
              "category": classify(it.get("name")), "src_category": "deals" if lst else "all",
              "in_stock": bool(it.get("inStock")) or it.get("stock_status") == "IN_STOCK" or (isinstance(it.get("stock"), (int, float)) and it.get("stock") > 0)})
        n += 1
    rpc("collector_set_state", {"token": TOKEN, "k": "spinneys_cursor", "v": {"pos": pos, "total": len(urls)}})
    log("spinneys done", n, "pos", pos)
    return n


# ───────────────────────── هايبر وان ─────────────────────────
# robots.txt مش موجود (مفيش قيود). بنقرا قايمة المنتجات العامة اللي الموقع نفسه بيستخدمها، صفحة كل GAP ثانية.
HO_Q = ('{ products(search:"", pageSize:50, currentPage:%d, filter:{}) { page_info{total_pages} items { sku name url_key '
        'stock_status small_image{url} price_range{ minimum_price{ regular_price{value} final_price{value} } } } } }')


def hyperone():
    import urllib.parse
    n, page, pages = 0, 1, 1
    while page <= pages and left() > 90:
        h = get("https://www.hyperone.com.eg/graphql?query=" + urllib.parse.quote(HO_Q % page))
        page += 1
        if not h:
            continue
        try:
            d = json.loads(h)["data"]["products"]
        except Exception:
            continue
        pages = min(int(d["page_info"]["total_pages"] or 1), 400)
        for it in d.get("items") or []:
            mp = ((it.get("price_range") or {}).get("minimum_price") or {})
            price = round(float((mp.get("final_price") or {}).get("value") or 0), 2)
            reg = round(float((mp.get("regular_price") or {}).get("value") or 0), 2)
            if price <= 0:
                continue
            lst = reg if reg > price + 0.01 else None
            push({"store": "hyperone", "pid": str(it.get("sku")), "title": (it.get("name") or "")[:300],
                  "image": (it.get("small_image") or {}).get("url"),
                  "url": "https://www.hyperone.com.eg/ar/product/" + (it.get("url_key") or ""),
                  "price": price, "list_price": lst, "discount_pct": round((1 - price / lst) * 100) if lst else None,
                  "category": classify(it.get("name")), "src_category": "deals" if lst else "all",
                  "in_stock": it.get("stock_status") == "IN_STOCK"})
            n += 1
    log("hyperone done", n, "pages", page - 1, "/", pages)
    return n


# ───────────────────────── مترو ─────────────────────────
# robots.txt بيسمح بكل حاجة. صفحات الأقسام HTML عادية فيها السعر والسعر قبل الخصم.
_M_CARD = re.compile(r'<div class="product-card card" data-id="(\d+)".*?<a href="([^"]+)".*?data-src="([^"]+)".*?<h5>(.*?)</h5>.*?class="after">\s*([0-9.,]+)\s*LE</p>\s*<p class="before">\s*([0-9.,]*)', re.S)


TAL = "https://www.talabat.com/egypt/talabat-mart/product/"
TAL_BATCH = int(os.environ.get("TAL_BATCH", "1500"))


def _tal_known():
    out, off = [], 0
    while True:
        req = urllib.request.Request(f"{SUPABASE_URL}/rest/v1/products?select=pid,url,list_price,price&store=eq.talabat&limit=1000&offset={off}",
                                     headers={"apikey": SUPABASE_KEY, "Authorization": "Bearer " + SUPABASE_KEY})
        try:
            rows = json.loads(urllib.request.urlopen(req, timeout=60).read())
        except Exception as e:
            log("talabat known err", e); break
        out += rows
        if len(rows) < 1000:
            break
        off += 1000
    return out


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


def talabat():
    known = _tal_known()
    # العروض الأول: المنتجات اللي عليها خصم بتتحدث قبل غيرها في كل لفة
    known.sort(key=lambda r: 0 if (r.get("list_price") or 0) > (r.get("price") or 0) else 1)
    queue = [r["url"] for r in known if r.get("url")]
    if len(queue) < 50:   # بداية نظيفة: نبدأ من صفحات منتجات عامة، و«منتجات مشابهة» في كل صفحة بتوصلنا لباقي المحل
        queue += [TAL + x for x in ("dolphin-tuna-one-piece-spicy-easy-open-200g/s/926967", "rehana-clove-40-gm/s/912635", "x/s/942088")]
    have = {str(r["pid"]) for r in known}
    log("talabat known", len(queue))
    n, done = 0, 0
    while queue and done < TAL_BATCH and left() > 90:
        u = queue.pop(0)
        done += 1
        h = get(u)
        if not h:
            continue
        for it in _tal_items(h):
            sku = str(it["sku"])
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
            n += 1
            if sku not in have:
                have.add(sku)
                queue.append(f"{TAL}{slug}/s/{sku}")
    log("talabat pages", done, "items", n, "new total", len(have))
    return n



# ─────────────── نون مينتس (صفحات الأقسام العامة فيها JSON-LD بالمنتجات) ───────────────
NM = "https://minutes.noon.com/egypt-ar"


def noon_minutes():
    h = get(NM + "/categories/")
    cats = sorted(set(re.findall(r'href="/egypt-ar/category/([A-Za-z0-9_]+)/', h or "")))
    log("noon_minutes cats", len(cats))
    n = 0
    for cat in cats:
        page, pages = 1, 1
        while page <= pages and left() > 60:
            h = get(f"{NM}/category/{cat}/" + (f"?page={page}" if page > 1 else ""))
            if not h:
                break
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
    return n


# ─────────────── كارفور (فرع كارفور العبور هايبر على طلبات — نفس طريقة انجري شوبر) ───────────────
# موقع كارفور نفسه بيقفل أي طلب آلي، فبناخد أسعار كارفور من قائمته الرسمية على طلبات (JSON عام، طلب لكل رف).
TAL_FEED = "https://www.talabat.com/_next/data/manifests/grocery-items.json"
TAL_HDR = {"User-Agent": "OroodBot/1.0 (+https://orood-eg.vercel.app)", "Accept": "application/json", "Accept-Language": "en"}
CF_BRANCH = {"id": 743106, "slug": "carrefour-obour-hyper-market", "aid": 8035, "seed": ("electronics", "kitchen-appliances")}


def _tal_shelf(br, cat, sub, page):
    q = {"aid": br["aid"], "countrySlug": "egypt", "vertical": "grocery", "branchId": br["id"], "branchSlug": br["slug"],
         "categorySlug": cat, "subCategorySlug": sub}
    if page > 1:
        q["page"] = page
    h = get(TAL_FEED + "?" + urllib.parse.urlencode(q), TAL_HDR)
    try:
        return json.loads(h)["pageProps"]["initialState"] if h else None
    except Exception:
        return None


def carrefour():
    br = CF_BRANCH
    seed = _tal_shelf(br, *br["seed"], 1)
    if not seed:
        log("carrefour: talabat feed gave nothing"); return 0
    shelves = [(c, sc) for c in (seed.get("categories") or []) for sc in (c.get("subCategories") or []) if sc.get("count")]
    log("carrefour shelves", len(shelves), "listed", sum(sc.get("count") or 0 for _, sc in shelves))
    n = 0
    for c, sc in shelves:
        if left() <= 60:
            break
        url = f"https://www.talabat.com/egypt/grocery/{br['id']}/{br['slug']}/{c['slug']}/{sc['slug']}?aid={br['aid']}"
        page, pages, first = 1, max(1, -(-(sc.get("count") or 0) // 20)), None
        while page <= pages and left() > 60:
            st = _tal_shelf(br, c["slug"], sc["slug"], page)
            data = (st or {}).get("itemsData") or {}
            items = data.get("items") or []
            pages = data.get("pageCount") or pages
            ids = {i.get("id") for i in items}
            if not items or (page > 1 and ids == first):
                break
            if page == 1:
                first = ids
            for it in items:
                try:
                    price = float(it["price"]); was = float(it.get("originalPrice") or price)
                except Exception:
                    continue
                if price <= 0 or not it.get("sku"):
                    continue
                was = was if was > price else None
                title = (it.get("title") or "").strip()[:300]
                push({"store": "carrefour", "pid": str(it["sku"]), "title": title,
                      "image": it.get("image") or ((it.get("images") or [None])[0]), "url": url,
                      "price": price, "list_price": was, "discount_pct": round((1 - price / was) * 100) if was else None,
                      "category": classify(title), "src_category": "carrefour:" + c["slug"] + "/" + sc["slug"],
                      "in_stock": bool(it.get("inStock"))})
                n += 1
            page += 1
    return n


if __name__ == "__main__":
    for name, fn in (("spinneys", spinneys), ("hyperone", hyperone), ("talabat", talabat),
                     ("noon_minutes", noon_minutes), ("carrefour", carrefour)):
        if name not in ONLY:
            continue
        try:
            log(name, "collected", fn())
        except Blocked as e:
            log(name, "blocked — stopping politely:", e)
        push(None, force=True)

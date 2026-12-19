"""جامع بقالة خفيف (من غير متصفح): جورميه + سبينيس.

- بيقرا الصفحات العامة بس، وبيحترم robots.txt بتاع كل موقع (مفيش /api ولا /graphql).
- طلب واحد كل GAP ثانية، وبيوقف لو الموقع رفض (403/429) بدل ما يضغط.
- سبينيس: بيلف على المنتجات من خريطة الموقع على دفعات، وبيكمّل من مكان ما وقف المرة اللي فاتت.
"""
import json, os, re, sys, time, urllib.request, urllib.error

SUPABASE_URL = os.environ["SUPABASE_URL"]
SUPABASE_KEY = os.environ["SUPABASE_KEY"]
TOKEN = os.environ["INGEST_TOKEN"]
GAP = float(os.environ.get("GAP", "2"))
MAX_MIN = float(os.environ.get("MAX_MIN", "50"))
SPIN_BATCH = int(os.environ.get("SPIN_BATCH", "1200"))
ONLY = set(filter(None, os.environ.get("ONLY", "gourmet,spinneys").split(",")))
UA = "Mozilla/5.0 (compatible; OroodBot/1.0; +https://orood-eg.vercel.app)"
T0 = time.time()


def log(*a):
    print(time.strftime("%H:%M:%S"), *a, flush=True)


def left():
    return MAX_MIN * 60 - (time.time() - T0)


class Blocked(Exception):
    pass


def get(u):
    time.sleep(GAP)
    try:
        req = urllib.request.Request(u, headers={"User-Agent": UA, "Accept-Language": "ar,en;q=0.8"})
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


def push(item, force=False):
    if item:
        BUF.append(item)
    if BUF and (force or len(BUF) >= 50):
        r = rpc("ingest_products", {"token": TOKEN, "items": BUF})
        log("ingest", len(BUF), r)
        BUF.clear()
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


def gourmet():
    n = 0
    for cat in GOURMET_CATS:
        seen = set()
        for p in range(1, 80):
            if left() < 120:
                return n
            h = get(f"https://gourmetegypt.com/{cat}?p={p}&product_list_limit=36")
            if not h:
                break
            prods = [x for x in ld_blocks(h) if x.get("@type") == "Product"]
            new = [x for x in prods if x.get("url") not in seen]
            if not new:
                break
            for x in new:
                seen.add(x.get("url"))
                off = (x.get("offers") or [{}])
                off = off[0] if isinstance(off, list) else off
                price = off.get("price")
                if not price or not x.get("sku"):
                    continue
                push({"store": "gourmet", "pid": str(x["sku"]), "title": (x.get("name") or "")[:300],
                      "image": (x.get("image") or "").split("?")[0], "url": x.get("url"),
                      "price": float(price), "list_price": None, "discount_pct": None,
                      "category": "beauty" if cat == "health-beauty" else classify(x.get("name")),
                      "src_category": "deals", "in_stock": "InStock" in (off.get("availability") or "")})
                n += 1
        log("gourmet", cat, "done", len(seen))
    return n


# ───────────────────────── سبينيس ─────────────────────────
_SKIP = re.compile(r"/ar/(brands|c|category|categories|offers|pages|blog|stores|cms)/|/ar/?$")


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
        prod = next((x for x in ld_blocks(h) if x.get("@type") == "Product"), None)
        if not prod:
            continue
        off = prod.get("offers") or {}
        off = off[0] if isinstance(off, list) else off
        price = off.get("price")
        if not price:
            continue
        price = float(price)
        m = re.search(r'"amount_off":([0-9.]+)', h)
        lst = round(price + float(m.group(1)), 2) if m and float(m.group(1)) > 0 else None
        img = prod.get("image")
        img = img[0] if isinstance(img, list) else (img.get("url") if isinstance(img, dict) else img)
        sku = str(prod.get("sku") or u.rstrip("/").split("/")[-1])
        push({"store": "spinneys", "pid": sku, "title": (prod.get("name") or "")[:300], "image": img,
              "url": u,
              "price": price, "list_price": lst,
              "discount_pct": round((1 - price / lst) * 100) if lst else None,
              "category": classify(prod.get("name")), "src_category": "deals",
              "in_stock": "InStock" in (off.get("availability") or "")})
        n += 1
    rpc("collector_set_state", {"token": TOKEN, "k": "spinneys_cursor", "v": {"pos": pos, "total": len(urls)}})
    log("spinneys done", n, "pos", pos)
    return n


if __name__ == "__main__":
    for name, fn in (("gourmet", gourmet), ("spinneys", spinneys)):
        if name not in ONLY:
            continue
        try:
            log(name, "collected", fn())
        except Blocked as e:
            log(name, "blocked — stopping politely:", e)
        push(None, force=True)

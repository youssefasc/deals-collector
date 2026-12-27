"""جامع بريد فاست (داخلي بس — مش بيظهر على الموقع).

بيعتمد على طريقة vendor/angry-shopper/breadfast.py زي ما هي: نفس الـendpoints ونفس التأخير (1.5 ث) ونفس طريقة القراءة.
الإضافات: الاسم والماركة بالعربي من نفس الرد (من غير ترجمة)، وبيكتب في جدول داخلي breadfast_catalog (RLS مقفول).
"""
import fcntl, zlib, sys, types, json, os, time, urllib.request, urllib.parse, urllib.error
sys.modules["dotenv"] = types.SimpleNamespace(load_dotenv=lambda: None)
sys.modules["supabase"] = types.SimpleNamespace(create_client=None)
sys.modules["store_db"] = types.SimpleNamespace(finish_run=None, save_products=None, start_run=None)
sys.path.insert(0, os.path.join(os.path.dirname(__file__), "vendor", "angry-shopper"))
import breadfast as bf

bf.HEADERS["User-Agent"] = "OroodBot/1.0 (+https://orood-eg.vercel.app)"
bf.REQUEST_DELAY = float(os.environ.get("BF_DELAY", "1.0"))   # ثانية بين كل طلب والتاني
_orig = bf.parse_item


def parse_item(item, category, subcategory):
    p = _orig(item, category, subcategory)
    if not p:
        return None
    nm, br = item.get("name") or {}, item.get("brand") or {}
    return {"sku": p["sku"], "title_en": p["title"], "title_ar": (nm.get("ar") or "").strip() or None,
            "brand_en": p["brand"], "brand_ar": (br.get("ar") or None), "category": category, "subcategory": subcategory,
            "image_url": p["image_url"], "price": p["price"], "original_price": p["original_price"],
            "in_stock": p["in_stock"], "warehouse_id": bf.WAREHOUSE_ID}


bf.parse_item = parse_item


BF_CAT = {"Fragrances & Beauty": "beauty", "Personal Care": "health", "Baby Care": "kids", "Home Care": "home", "Cleaning": "home", "Pets": "other"}


def site_items(items):
    out = []
    for x in items:
        lst = x["original_price"] if x["original_price"] > x["price"] else None
        out.append({"store": "breadfast", "pid": x["sku"], "title": (x["title_ar"] or x["title_en"])[:300], "image": x["image_url"],
                    "url": "https://catalog.breadfast.com/share/products?id=" + x["sku"], "price": x["price"], "list_price": lst,
                    "discount_pct": round((1 - x["price"] / lst) * 100) if lst else None,
                    "category": BF_CAT.get(x["category"], "grocery"), "src_category": x["subcategory"], "in_stock": x["in_stock"], "ref": x.get("shelf")})
    return out


def rpc(items, fn="ingest_breadfast", step=500):
    url, key, tok = os.environ.get("SUPABASE_URL"), os.environ.get("SUPABASE_KEY"), os.environ.get("INGEST_TOKEN")
    if not (url and key and tok):
        print("no supabase env — files only"); return
    for i in range(0, len(items), step):
        req = urllib.request.Request(f"{url}/rest/v1/rpc/" + fn, data=json.dumps({"token": tok, "items": items[i:i + step]}).encode(),
                                     headers={"apikey": key, "Authorization": "Bearer " + key, "Content-Type": "application/json"})
        for t in range(3):
            try:
                print("ingest", fn, i, urllib.request.urlopen(req, timeout=120).read().decode()[:120], flush=True); time.sleep(1.5); break
            except Exception as e:
                print("ingest err", fn, i, e, flush=True); time.sleep(20)


def mark_checked(store="breadfast"):
    url, key, tok = os.environ.get("SUPABASE_URL"), os.environ.get("SUPABASE_KEY"), os.environ.get("INGEST_TOKEN")
    if not (url and key and tok):
        return
    try:
        req = urllib.request.Request(f"{url}/rest/v1/rpc/mark_checked", data=json.dumps({"token": tok, "p_store": store}).encode(),
                                     headers={"apikey": key, "Authorization": "Bearer " + key, "Content-Type": "application/json"})
        urllib.request.urlopen(req, timeout=30).read()
    except Exception as e:
        print("mark err", e, flush=True)


FAILS = 0


# اللفة العادية ومراقبة منتجات يوسف (breadfast_watch.py) بيقفوا في طابور واحد: طلب واحد في المرة، وبين كل طلب والتاني نفس التأخير
PACE, BLOCK, SHELF_CACHE = "/tmp/bf_pace", "out/block_until", "/tmp/bf_shelf_%s.json"


def blocked_until():
    try:
        return float(open(BLOCK).read())
    except Exception:
        return 0


def _paced(u):
    with open(PACE, "a+") as f:
        fcntl.flock(f, fcntl.LOCK_EX)
        if time.time() < blocked_until():          # حد فيهم اترفض: التاني كمان بيقف من غير ما يبعت أي طلب
            raise RuntimeError("breadfast refused (shared)")
        f.seek(0)
        try:
            wait = float(f.read() or 0) + bf.REQUEST_DELAY - time.time()
        except ValueError:
            wait = bf.REQUEST_DELAY
        time.sleep(min(max(wait, 0), bf.REQUEST_DELAY))
        try:
            return urllib.request.urlopen(urllib.request.Request(u, headers=bf.HEADERS), timeout=30).read()
        finally:
            f.seek(0); f.truncate(); f.write(str(time.time())); f.flush()


def _get(url, params):
    """طلب واحد لبريد فاست بنفس هوية البوت ونفس التأخير."""
    u = url + "?" + urllib.parse.urlencode(params)
    for t in range(3):
        try:
            return json.loads(_paced(u))
        except RuntimeError:
            raise
        except urllib.error.HTTPError as e:
            if e.code in (401, 403, 429):
                os.makedirs("out", exist_ok=True)
                open(BLOCK, "w").write(str(time.time() + 1790))
                try:   # مين اللي رفض وليه (للتشخيص بس)
                    print("== refusal", e.code, {k: e.headers.get(k) for k in ("server", "cf-mitigated", "x-cache", "retry-after", "content-type")}, " ".join(e.read()[:160].decode("utf8", "ignore").split()), flush=True)
                except Exception:
                    pass
                raise RuntimeError("breadfast refused (%s)" % e.code)
            time.sleep(5 * (t + 1))
        except Exception:
            time.sleep(5 * (t + 1))
    global FAILS
    FAILS += 1
    return None


def fetch(only_shelves=None):
    """زي fetch_all بتاعة انجري شوبر بالظبط، بس بنحفظ رقم الرف مع كل منتج (عشان نتأكد من سعره لحظة الضغط)
    ونقدر نلف على رفوف العروض بس."""
    base = {"serve": "now", "warehouseId": bf.WAREHOUSE_ID}
    tree = (_get(f"{bf.BASE}/subcategories", {**base, "screen": "Supermarket"}) or {}).get("data") or {}
    shelves = [(c, sc) for c in tree.get("categories") or [] for sc in c.get("subcategories") or []]
    if only_shelves is not None:
        shelves = [x for x in shelves if str(x[1]["id"]) in only_shelves]
    products, deal_shelves = {}, set()
    for c, sc in shelves:
        items = None
        try:      # الرف ده المراقبة لسه جايباه من أقل من دقيقتين؟ ناخده منها بدل ما نطلبه تاني
            c_ = SHELF_CACHE % sc["id"]
            if time.time() - os.path.getmtime(c_) < 120:
                items = json.load(open(c_))
        except Exception:
            pass
        if items is None:
            items = _get(f"{bf.BASE}/subcategories/{sc['id']}", base)
        for item in items if isinstance(items, list) else []:
            p = parse_item(item, c["name"], sc["name"])
            if p:
                p["shelf"] = str(sc["id"])
                products.setdefault(p["sku"], p)
                if p["price"] < p["original_price"]:
                    deal_shelves.add(str(sc["id"]))
    return list(products.values()), deal_shelves


if __name__ == "__main__":
    import urllib.parse, urllib.error
    mode = sys.argv[1] if len(sys.argv) > 1 else "full"
    t0 = time.time()
    try:
        _u, _k, _t = os.environ["SUPABASE_URL"], os.environ["SUPABASE_KEY"], os.environ["INGEST_TOKEN"]
        _r = urllib.request.Request(f"{_u}/rest/v1/rpc/collector_get_config", data=json.dumps({"token": _t}).encode(),
                                    headers={"apikey": _k, "Authorization": "Bearer " + _k, "Content-Type": "application/json"})
        _c = json.loads(urllib.request.urlopen(_r, timeout=30).read() or "{}") or {}
        if _c.get("paused") or _c.get("off_store_breadfast"):
            print("== stopped from admin panel", flush=True); sys.exit(0)
    except SystemExit:
        raise
    except Exception:
        pass
    os.makedirs("out", exist_ok=True)
    only = None
    if mode == "deals":
        try:
            only = set(json.load(open("out/deal_shelves.json")))
        except Exception:
            only = None
        if not only:
            print("== no deal shelves yet", flush=True); sys.exit(0)
    try:
        items, deal_shelves = fetch(only)
    except RuntimeError as e:
        # بريد فاست رفض → نقف فوراً، والورك فلو هيستنى نص ساعة قبل ما يحاول تاني (من غير أي إصرار)
        print("== refused", e, flush=True); sys.exit(3)
    if mode == "full" and items:
        json.dump(sorted(deal_shelves), open("out/deal_shelves.json", "w"))
        json.dump(items, open("out/breadfast.json", "w"), ensure_ascii=False, indent=1)
    if items:
        # اكتب اللي اتغير بس (توفير كتابة Supabase)
        last = {}
        try:
            last = json.load(open("out/last.json"))
        except Exception:
            pass
        key = lambda x: [x["price"], x["original_price"], bool(x["in_stock"]), int((time.time() + (zlib.crc32(x["sku"].encode()) % 432000)) // 432000)]
        changed = [x for x in items if last.get(x["sku"]) != key(x)]
        print("==", mode, "changed", len(changed), "of", len(items), "shelves", len(only) if only else "all", "secs", round(time.time() - t0), flush=True)
        if mode == "full" and not os.path.exists("out/ref_v2"):
            # مرة واحدة بس: نسجّل رقم الرف لكل المنتجات (عشان التأكد من السعر لحظة الضغط)
            rpc(site_items(items), "ingest_products", 50)
            open("out/ref_v2", "w").write("1")
            changed = []
        if changed:
            rpc([{k: v for k, v in x.items() if k != "shelf"} for x in changed])
            rpc(site_items(changed), "ingest_products", 50)
        if mode == "full" and (not os.path.exists("out/alias_day") or open("out/alias_day").read() != time.strftime("%Y-%m-%d")):
            # مرة في اليوم: الاسم الإنجليزي والماركة (بيساعدوا مقارنة الأسعار مع المتاجر اللي بتكتب إنجليزي) — جدول خاص مش ظاهر
            rpc([{"id": "breadfast:" + x["sku"], "title_en": x.get("title_en"), "brand_en": x.get("brand_en"), "brand_ar": x.get("brand_ar")} for x in items],
                "ingest_aliases", 1000)
            open("out/alias_day", "w").write(time.strftime("%Y-%m-%d"))
        last.update({x["sku"]: key(x) for x in items})
        if mode == "full":
            import gone
            out = gone.lap("breadfast", [x["sku"] for x in items], not FAILS, t0, lambda *a: print("==", *a, flush=True))
            if out:
                rpc(out, "ingest_products", 50)
                for x in out:
                    last.pop(x["pid"], None)   # لو رجع يتكتب متوفر تاني
        json.dump(last, open("out/last.json", "w"))
        mark_checked()
    sys.exit(0 if items else 1)

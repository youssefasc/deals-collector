"""جامع بريد فاست (داخلي بس — مش بيظهر على الموقع).

بيعتمد على طريقة vendor/angry-shopper/breadfast.py زي ما هي: نفس الـendpoints ونفس التأخير (1.5 ث) ونفس طريقة القراءة.
الإضافات: الاسم والماركة بالعربي من نفس الرد (من غير ترجمة)، وبيكتب في جدول داخلي breadfast_catalog (RLS مقفول).
"""
import zlib, sys, types, json, csv, asyncio, os, time, urllib.request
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
                    "category": BF_CAT.get(x["category"], "grocery"), "src_category": x["subcategory"], "in_stock": x["in_stock"]})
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


if __name__ == "__main__":
    mx = int(sys.argv[1]) if len(sys.argv) > 1 and sys.argv[1] != "0" else None
    t0 = time.time()
    items = asyncio.run(bf.fetch_all(mx))
    os.makedirs("out", exist_ok=True)
    json.dump(items, open("out/breadfast.json", "w"), ensure_ascii=False, indent=1)
    if items:
        with open("out/breadfast.csv", "w", newline="", encoding="utf-8-sig") as f:
            w = csv.DictWriter(f, fieldnames=list(items[0].keys())); w.writeheader(); w.writerows(items)
        # اكتب اللي اتغير بس (توفير كتابة Supabase): نقارن بآخر لفة في نفس التشغيل
        last = {}
        try:
            last = json.load(open("out/last.json"))
        except Exception:
            pass
        key = lambda x: [x["price"], x["original_price"], bool(x["in_stock"]), int((time.time() + (zlib.crc32(x["sku"].encode()) % 432000)) // 432000)]
        changed = [x for x in items if last.get(x["sku"]) != key(x)]
        print("== changed", len(changed), "of", len(items), flush=True)
        if changed:
            rpc(changed)
            rpc(site_items(changed), "ingest_products", 50)
        json.dump({x["sku"]: key(x) for x in items}, open("out/last.json", "w"))
    print("== total", len(items), "priced", sum(1 for x in items if x["price"]), "images", sum(1 for x in items if x["image_url"]),
          "arabic", sum(1 for x in items if x["title_ar"]), "on_sale", sum(1 for x in items if x["price"] < x["original_price"]),
          "in_stock", sum(1 for x in items if x["in_stock"]), "secs", round(time.time() - t0))
    sys.exit(0 if items else 1)

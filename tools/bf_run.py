# تشغيل vendor/angry-shopper/breadfast.py زي ما هو (fetch_all)، من غير Supabase.
# التغيير الوحيد: User-Agent بقى اسم جامعنا الحقيقي بدل اسم AngryShopper.
import sys, types, json, csv, asyncio, os
sys.modules["dotenv"] = types.SimpleNamespace(load_dotenv=lambda: None)
sys.modules["supabase"] = types.SimpleNamespace(create_client=None)
sys.modules["store_db"] = types.SimpleNamespace(finish_run=None, save_products=None, start_run=None)
sys.path.insert(0, "vendor/angry-shopper")
import breadfast as bf
bf.HEADERS["User-Agent"] = "OroodBot/1.0 (+https://orood-eg.vercel.app)"
mx = int(sys.argv[1]) if len(sys.argv) > 1 and sys.argv[1] != "0" else None
items = asyncio.run(bf.fetch_all(mx))
os.makedirs("out", exist_ok=True)
json.dump(items, open("out/products.json", "w"), ensure_ascii=False, indent=1)
if items:
    with open("out/products.csv", "w", newline="", encoding="utf-8-sig") as f:
        w = csv.DictWriter(f, fieldnames=list(items[0].keys())); w.writeheader(); w.writerows(items)
print("== total", len(items), "priced", sum(1 for x in items if x["price"]), "images", sum(1 for x in items if x["image_url"]),
      "on_sale", sum(1 for x in items if x["price"] < x["original_price"]), "in_stock", sum(1 for x in items if x["in_stock"]))

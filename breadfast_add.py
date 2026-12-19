"""إضافة منتجات بريدفاست من لينكات المشاركة الرسمية + السعر اللي ظاهر في التطبيق.

المصدر:
- الاسم والصورة والحجم: من صفحة المشاركة العامة catalog.breadfast.com/share/products?id=...
- السعر: بيدخله الأدمن بإيده زي ما شافه في تطبيق بريدفاست (مصدر موثّق: "يدوي من التطبيق") وبيتسجّل معاه وقت التحقق.
- أي منتج سعره ما اتأكدش من 72 ساعة بيختفي من الموقع لوحده (مفيش أسعار قديمة كأنها حالية).

الإدخال (BF_ITEMS): سطر لكل منتج:
    لينك_المشاركة | السعر | السعر_قبل_الخصم (اختياري) | القسم (اختياري)
"""
import html, json, os, re, time, urllib.request, urllib.error

SUPABASE_URL = os.environ["SUPABASE_URL"]
SUPABASE_KEY = os.environ["SUPABASE_KEY"]
TOKEN = os.environ["INGEST_TOKEN"]
UA = "Mozilla/5.0 (compatible; OroodBot/1.0; +https://orood-eg.vercel.app)"
CATS = {"بقالة": "grocery", "سوبرماركت": "grocery", "جمال": "beauty", "عناية": "beauty", "صحة": "health",
        "صيدلية": "health", "البيت": "home", "منظفات": "home", "أطفال": "kids", "اطفال": "kids"}


def share_page(pid):
    u = f"https://catalog.breadfast.com/share/products?id={pid}"
    h = urllib.request.urlopen(urllib.request.Request(u, headers={"User-Agent": UA}), timeout=30).read().decode("utf-8", "ignore")
    meta = dict((m[0], html.unescape(m[1])) for m in re.findall(r'<meta\s+(?:property|name)="([^"]+)"\s+content="([^"]*)"', h))
    title = (meta.get("og:title") or "").replace(" | Breadfast", "").strip()
    size = (meta.get("og:description") or meta.get("description") or "").split("·")[0].strip()
    return {"title": title, "size": size, "image": meta.get("og:image"), "url": u}


def rpc(fn, body):
    req = urllib.request.Request(f"{SUPABASE_URL}/rest/v1/rpc/{fn}", data=json.dumps(body).encode(),
                                 headers={"apikey": SUPABASE_KEY, "Authorization": "Bearer " + SUPABASE_KEY,
                                          "Content-Type": "application/json"})
    return json.loads(urllib.request.urlopen(req, timeout=60).read() or "null")


def num(s):
    s = (s or "").strip().translate(str.maketrans("٠١٢٣٤٥٦٧٨٩٫", "0123456789.")).replace(",", "")
    try:
        return float(s) if s else None
    except ValueError:
        return None


def main():
    items, bad = [], []
    for line in (os.environ.get("BF_ITEMS") or "").replace("\\n", "\n").splitlines():
        if not line.strip():
            continue
        parts = [p.strip() for p in line.split("|")]
        m = re.search(r"id=(\d+)", parts[0])
        price = num(parts[1]) if len(parts) > 1 else None
        if not m or not price:
            bad.append(line); continue
        old = num(parts[2]) if len(parts) > 2 else None
        cat = CATS.get(parts[3], "grocery") if len(parts) > 3 and parts[3] else "grocery"
        try:
            p = share_page(m.group(1))
        except urllib.error.HTTPError as e:
            bad.append(f"{line}  (صفحة المشاركة رجّعت {e.code})"); continue
        if not p["title"]:
            bad.append(f"{line}  (مفيش اسم في صفحة المشاركة)"); continue
        title = f'{p["title"]} - {p["size"]}' if p["size"] and p["size"].lower() not in p["title"].lower() else p["title"]
        items.append({"store": "breadfast", "pid": m.group(1), "title": title[:300], "image": p["image"], "url": p["url"],
                      "price": price, "list_price": old if old and old > price else None,
                      "discount_pct": round((1 - price / old) * 100) if old and old > price else None,
                      "category": cat, "src_category": "manual_app", "in_stock": True})
        print("OK", m.group(1), title, price, old or "", flush=True)
        time.sleep(1.5)
    if items:
        print("ingest:", rpc("ingest_products", {"token": TOKEN, "items": items}))
    print(f"اتضاف/اتحدّث {len(items)} منتج — مرفوض {len(bad)}")
    for b in bad:
        print("  ✗", b)


if __name__ == "__main__":
    main()

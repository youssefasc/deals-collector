# قراءة بس
import sys, re, json, urllib.request
UA = "Mozilla/5.0 (compatible; OroodBot/1.0; +https://orood-eg.vercel.app)"
def get(u):
    return urllib.request.urlopen(urllib.request.Request(u, headers={"User-Agent": UA, "Accept-Language": "ar"}), timeout=40).read().decode("utf-8", "ignore")
for u in ["https://gourmetegypt.com/dairy-eggs?p=2&product_list_limit=36", "https://gourmetegypt.com/food-cupboard?product_list_limit=36"]:
    h = get(u); print("==", u, len(h))
    for m in re.findall(r'<script[^>]*ld\+json[^>]*>(.*?)</script>', h, re.S):
        try: d = json.loads(m)
        except Exception: continue
        if isinstance(d, list): print("products", len(d), [ (x.get("name"), x["offers"][0].get("price"), x.get("sku")) for x in d[:3]])
    print("pages", re.findall(r'[?&]p=(\d+)', h)[:20])
h = get("https://spinneys-egypt.com/ar/marvel-long-grain-rice-white-1kg-spinneys")
for k in ["special_price", "final_price", '"price":', "regular_price", "barcode", '"name"']:
    for m in re.finditer(re.escape(k), h):
        print(k, "::", h[max(0, m.start()-150):m.start()+150].replace("\n", " ")); break
sm = get("https://mcprod.spinneys-egypt.com/media/ar-sitemap.xml")
print("sitemap urls", len(re.findall(r"<loc>", sm)))

import os, re, sys, json, time, collections
os.environ.update(SUPABASE_URL="x", SUPABASE_KEY="x", INGEST_TOKEN="x", GAP="2.5")
sys.path.insert(0, "."); import grocery_http as g
B = "https://spinneys-egypt.com"
rb = g.get(B + "/robots.txt") or ""; print("ROBOTS", re.sub(r"\s*\n\s*", " | ", rb)[:900])
def meta(h):
    m = re.search(r'<script[^>]*id="__NUXT_DATA__"[^>]*>(.*?)</script>', h, re.S)
    if not m: return None
    a = json.loads(m.group(1)); out = {}
    for v in a:
        if isinstance(v, dict):
            for k in v:
                if re.search(r"total|page|count", k, re.I) and isinstance(v[k], int) and v[k] < len(a) and isinstance(a[v[k]], (int, float, str)): out.setdefault(k, a[v[k]])
    return dict(list(out.items())[:14])
home = g.get(B + "/ar") or ""
cats = list(dict.fromkeys(re.findall(r'href="(/ar/category/[^"?#]+)"', home))); print("HOME cats", len(cats), cats[:60])
allc = set(cats); off = [x for x in dict.fromkeys(re.findall(r'href="(/ar/[^"?#]+)"', home)) if re.search("offer|deal|sale|promo", x)]; print("offers links", off[:10])
for c in (cats[:1] + ["/ar/category/household/tableware"]):
    prev = set()
    for q in ("", "?page=2", "?page=3", "?p=2"):
        h = g.get(B + c + q)
        if not h: print(c + q, "none"); continue
        it = g._nuxt_items(h); s = [x.get("sku") for x in it]
        print(c + q, "items", len(it), "new", len(set(s) - prev), "meta", meta(h) if not q else "", s[:4]); prev |= set(s)
        allc |= set(re.findall(r'href="(/ar/category/[^"?#]+)"', h))
        if q == "": print("   sample", {k: it[0].get(k) for k in ("sku", "name", "url_key", "price", "priceBefore", "stock_status", "inStock", "stock", "thumbnail", "small_image", "image")} if it else "", "| with priceBefore>price", sum(1 for x in it if isinstance(x.get("priceBefore"), (int, float)) and x["priceBefore"] > float(x.get("price") or 0)), "| pager", re.findall(r'href="([^"]*[?&]p(?:age)?=\d+[^"]*)"', h)[:5])
print("all cats", len(allc))
sm = g.get("https://mcprod.spinneys-egypt.com/media/ar-sitemap.xml"); ar = [u for u in re.findall(r"<loc>([^<]+)</loc>", sm) if "/ar/" in u]
print("multi segment", sum(u.split("/ar/")[1].strip("/").count("/") >= 1 for u in ar), collections.Counter(u.split("/ar/")[1].split("/")[0] for u in ar if u.split("/ar/")[1].strip("/").count("/") >= 1).most_common(25))

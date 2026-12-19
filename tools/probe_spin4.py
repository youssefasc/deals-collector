import re,json,urllib.request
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
for slug in ["yummy-instant-noodles-hot-spicy-flavor-pig-derivatives-free","star-spagetti-pasta-1kg-spinneys"]:
    h=urllib.request.urlopen(urllib.request.Request("https://spinneys-egypt.com/ar/"+slug,headers={"User-Agent":"Mozilla/5.0 (compatible; OroodBot/1.0)"}),timeout=30).read().decode()
    for it in _nuxt_items(h):
        if it.get("url_key")==slug: print("== ",{k:it.get(k) for k in ("sku","price","inStock","stock","stock_status","only_x_left_in_stock","quantity","cartControl")})

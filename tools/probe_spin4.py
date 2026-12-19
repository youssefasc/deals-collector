import sys,urllib.request
sys.path.insert(0,'.')
import grocery_http as g
for slug in ["yummy-instant-noodles-hot-spicy-flavor-pig-derivatives-free","star-spagetti-pasta-1kg-spinneys"]:
    h=urllib.request.urlopen(urllib.request.Request("https://spinneys-egypt.com/ar/"+slug,headers={"User-Agent":g.UA if hasattr(g,'UA') else "Mozilla/5.0"}),timeout=30).read().decode()
    for it in g._nuxt_items(h):
        if it.get("url_key")==slug: print("== ",{k:it.get(k) for k in ("sku","price","inStock","stock","stock_status","only_x_left_in_stock","quantity")})

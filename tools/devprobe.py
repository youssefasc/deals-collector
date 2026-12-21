# مؤقت: يرفع أسماء بريد فاست الإنجليزي لجدول خاص، ويطبع أسماء الحقول (بس) في رد سبينيس وطلبات
import json, os, re, urllib.request
import grocery_http as g
d = json.load(open("out/breadfast.json"))
items = [{"id": "breadfast:" + x["sku"], "title_en": x.get("title_en"), "brand_en": x.get("brand_en"), "brand_ar": x.get("brand_ar")} for x in d]
for i in range(0, len(items), 1000):
    print("alias", i, g.rpc("ingest_aliases", {"token": g.TOKEN, "items": items[i:i + 1000]}))
sm = g.get("https://mcprod.spinneys-egypt.com/media/ar-sitemap.xml") or ""
u = next(u for u in re.findall(r"<loc>([^<]+)</loc>", sm) if "/ar/" in u and "/product/" in u)
it = g._nuxt_items(g.get(u))
print("spinneys keys", sorted(it[0].keys()) if it else None)
it = g._tal_items(g.get(g.TAL + "rehana-clove-40-gm/s/912635"))
print("talabat keys", sorted(it[0].keys()) if it else None)

# مؤقت: يرفع أسماء بريد فاست الإنجليزي لجدول خاص، ويطبع أسماء الحقول (بس) في رد سبينيس وطلبات
import json, os, re, urllib.request
import grocery_http as g
d = json.load(open("out/breadfast.json"))
items = [{"id": "breadfast:" + x["sku"], "title_en": x.get("title_en"), "brand_en": x.get("brand_en"), "brand_ar": x.get("brand_ar")} for x in d]
sm = g.get("https://mcprod.spinneys-egypt.com/media/ar-sitemap.xml") or ""
us = [u for u in re.findall(r"<loc>([^<]+)</loc>", sm) if "/ar/" in u and not g._SKIP.search(u)]
print("spin urls", len(sm), us[:2]); u = us[len(us)//2]
it = g._nuxt_items(g.get(u))
print("spinneys keys", sorted(it[0].keys()) if it else None)
it = g._tal_items(g.get(g.TAL + "rehana-clove-40-gm/s/912635"))
print("talabat keys", sorted(it[0].keys()) if it else None)

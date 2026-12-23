import os, re, random, collections, json, sys
os.environ.update(SUPABASE_URL="x", SUPABASE_KEY="x", INGEST_TOKEN="x", GAP="2.5")
sys.path.insert(0, "."); import grocery_http as g, urllib.request, urllib.error, time
sm = g.get("https://mcprod.spinneys-egypt.com/media/ar-sitemap.xml")
locs = re.findall(r"<loc>([^<]+)</loc>", sm); ar = [u for u in locs if "/ar/" in u and not g._SKIP.search(u)]
print("sitemap", len(locs), "used", len(ar), "unique", len(set(ar)))
print("shapes", collections.Counter(re.sub(r"[^/]+$", "*", u.split(".com", 1)[1]) for u in ar).most_common(8))
sl = [u.rstrip("/").split("/")[-1] for u in ar]; print("numeric slugs", sum(s.isdigit() for s in sl), "dup slugs", len(sl) - len(set(sl)))
print("lastmod", collections.Counter(re.findall(r"<lastmod>(\d{4}-\d\d)", sm)).most_common(6))
random.seed(5); C = collections.Counter(); ex = collections.defaultdict(list); rel = []
for u in random.sample(ar, 70):
    time.sleep(2.5); slug = u.rstrip("/").split("/")[-1]
    try:
        r = urllib.request.urlopen(urllib.request.Request(urllib.parse.quote(u, safe=":/?&=%#+,;@~"), headers={"User-Agent": g.UA, "Accept-Language": "ar,en;q=0.8"}), timeout=40); h = r.read().decode("utf-8", "ignore"); fin = r.geturl()
    except urllib.error.HTTPError as e:
        if e.code in (403, 429): print("REFUSED", e.code); break
        k = f"http {e.code}"; C[k] += 1; ex[k].append(u); continue
    except Exception as e: C[type(e).__name__] += 1; continue
    it = g._nuxt_items(h); me = next((x for x in it if x.get("url_key") == slug), None); rel.append(len(it))
    if me: k = "ok" if float(me.get("price") or 0) > 0 else "price 0"
    elif not it: k = "no items" + (" redirected" if fin.rstrip("/") != u.rstrip("/") else "")
    else: k = "items but other slug"
    if k != "ok": ex[k].append((u, fin if fin != u else "", len(h), re.sub(r"\s+", " ", (re.search(r"<title>(.*?)</title>", h, re.S) or [0, ""])[1])[:60], [(x.get("url_key"), x.get("sku"), x.get("price")) for x in it[:3]]))
    elif len(ex["ok"]) < 3: ex["ok"].append((u, len(it), [(x.get("url_key"), x.get("sku"), x.get("price"), x.get("priceBefore"), x.get("stock_status"), x.get("name")) for x in it[:4]]))
    C[k] += 1
print("RESULT", dict(C), "items per page", sorted(rel))
for k, v in ex.items():
    print("##", k, len(v))
    for x in v[:7]: print("   ", x)

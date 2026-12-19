import urllib.request,urllib.error,gzip,re
UA="Mozilla/5.0 (compatible; OroodBot/1.0; +https://orood-eg.vercel.app)"
def get(u):
    try:
        b=urllib.request.urlopen(urllib.request.Request(u,headers={"User-Agent":UA}),timeout=40).read()
        try: b=gzip.decompress(b)
        except Exception: pass
        return b.decode("utf-8","ignore")
    except urllib.error.HTTPError as e: return f"HTTP{e.code}"
    except Exception as e: return "ERR"+str(e)
for sm in ["https://www.talabat.com/_sitemap/sitemap.xml.gz","https://www.talabat.com/sitemap/sitemap.xml.gz"]:
    x=get(sm); locs=re.findall(r"<loc>([^<]+)</loc>",x); print("== sm",sm,len(x),len(locs)); [print("==  ",l) for l in locs if "egypt" in l.lower()][:40]
    for l in [l for l in locs if "egypt" in l.lower() and ("grocer" in l.lower() or "mart" in l.lower())][:3]:
        y=get(l); ll=re.findall(r"<loc>([^<]+)</loc>",y); print("== sub",l,len(ll)); [print("==    ",z) for z in ll[:15]]

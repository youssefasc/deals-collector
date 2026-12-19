import urllib.request,urllib.error,gzip,re
UA="Mozilla/5.0 (compatible; OroodBot/1.0; +https://orood-eg.vercel.app)"
def get(u):
    try:
        r=urllib.request.urlopen(urllib.request.Request(u,headers={"User-Agent":UA}),timeout=30);b=r.read()
        try:b=gzip.decompress(b)
        except Exception:pass
        return r.status,b.decode("utf-8","ignore")
    except urllib.error.HTTPError as e:
        b=e.read().decode("utf-8","ignore"); return e.code,("CF" if "Just a moment" in b else "")
    except Exception as e: return "ERR "+type(e).__name__,""
tests={
 "product page":"https://www.talabat.com/egypt/talabat-mart/product/p/s/123",
 "grocery vendor (Kheir Zaman)":"https://www.talabat.com/egypt/grocery/783635/kheir-zaman-mahallat-el-borg-el-mahalla-el-kubra-k132?aid=10768",
 "groceries list":"https://www.talabat.com/egypt/groceries",
 "areas sitemap":"https://www.talabat.com/sitemap/egypt/en/groceries_areas.xml.gz",
 "image CDN":"https://talabat.dhmedia.io/image/product-information-management/673c3c4e0f2fe538108b1fa3.png",
 "pricena talabat":"https://eg.pricena.com/en/search?s=talabat+mart",
}
for k,u in tests.items():
    s,b=get(u); print("== ",k,"|",s,"|",len(b),"|",b[:160].replace("\n"," "))

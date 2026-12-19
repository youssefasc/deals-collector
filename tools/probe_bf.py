# قراءة بس: صفحات بريدفاست العامة
import re, urllib.request
UA = "Mozilla/5.0 (compatible; OroodBot/1.0; +https://orood-eg.vercel.app)"
def get(u):
    try:
        r = urllib.request.urlopen(urllib.request.Request(u, headers={"User-Agent": UA}), timeout=30)
        return r.status, r.read().decode("utf-8", "ignore")
    except Exception as e:
        return getattr(e, "code", "ERR"), str(e)
for u in ["https://catalog.breadfast.com/robots.txt", "https://catalog.breadfast.com/sitemap.xml",
          "https://catalog.breadfast.com/share/products?id=46408709", "https://catalog.breadfast.com/share/categories?id=1",
          "https://www.breadfast.com/sitemap.xml", "https://www.breadfast.com/sitemap_index.xml"]:
    s, h = get(u)
    print("=====", u, s, len(h))
    print(h[:600].replace("\n", " "))
    for pat in [r'price[^<]{0,80}', r'EGP[^<]{0,40}', r'جنيه[^<]{0,40}', r'__NEXT_DATA__', r'ld\+json', r'"id":\s*\d+', r'<loc>[^<]+']:
        f = re.findall(pat, h, re.I)
        if f: print(" ", pat, len(f), f[:5])

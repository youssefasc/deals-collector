# قراءة بس: هل أرقام منتجات بريدفاست متتالية؟ (30 طلب، طلب كل ثانيتين)
import re, time, urllib.request, urllib.error
UA = "Mozilla/5.0 (compatible; OroodBot/1.0; +https://orood-eg.vercel.app)"
ids = list(range(46408700, 46408716)) + [46408709 + k for k in (100, 1000, 10000, -1000, -10000)] + [1000, 50000, 500000, 5000000, 20000000, 40000000, 46000000, 47000000, 48000000]
for i in ids:
    u = f"https://catalog.breadfast.com/share/products?id={i}"
    try:
        h = urllib.request.urlopen(urllib.request.Request(u, headers={"User-Agent": UA}), timeout=20).read().decode("utf-8", "ignore")
        t = re.search(r'og:title" content="([^"]*)"', h)
        print(i, "200", (t.group(1) if t else "-")[:70], flush=True)
    except urllib.error.HTTPError as e:
        print(i, e.code, flush=True)
    except Exception as e:
        print(i, "ERR", type(e).__name__, flush=True)
    time.sleep(2)

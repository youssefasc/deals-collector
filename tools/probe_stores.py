# قراءة بس: robots.txt + الصفحة الرئيسية لمتاجر بقالة مصرية
import re, time, urllib.request, urllib.error
UA = "Mozilla/5.0 (compatible; OroodBot/1.0; +https://orood-eg.vercel.app)"
sites = ["https://www.hyperone.com.eg", "https://hyperone.com.eg", "https://www.kheirzaman.com", "https://kheirzaman.com",
         "https://www.oscarstores.com", "https://www.metro-markets.com", "https://metromarkets.com.eg", "https://www.luluhypermarket.com/en-eg",
         "https://www.kazyon.com", "https://fathallamarket.com", "https://www.seoudisupermarket.com", "https://www.hyperu.com.eg", "https://beim.com.eg"]
def get(u):
    try:
        r = urllib.request.urlopen(urllib.request.Request(u, headers={"User-Agent": UA}), timeout=25)
        return r.status, r.read().decode("utf-8", "ignore")
    except urllib.error.HTTPError as e:
        return e.code, ""
    except Exception as e:
        return "ERR " + type(e).__name__, ""
for s in sites:
    base = re.match(r"https?://[^/]+", s).group(0)
    st, rb = get(base + "/robots.txt")
    dis = [l.strip() for l in rb.splitlines() if l.lower().startswith("disallow")][:8]
    st2, h = get(s)
    plat = "shopify" if "cdn.shopify" in h else "magento" if "Magento" in h or "mage/" in h else "woocommerce" if "woocommerce" in h else "nuxt" if "__NUXT" in h else "next" if "__NEXT_DATA__" in h else "?"
    prices = len(re.findall(r'(?:EGP|ج\.م|جنيه|"price")', h))
    print(f"== {s} | robots {st} {dis} | home {st2} len={len(h)} plat={plat} priceHits={prices}", flush=True)
    time.sleep(2)

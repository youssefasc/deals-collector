import urllib.request,urllib.error,re,collections
UA="Mozilla/5.0 (compatible; OroodBot/1.0; +https://orood-eg.vercel.app)"
def get(u):
    try: r=urllib.request.urlopen(urllib.request.Request(u,headers={"User-Agent":UA}),timeout=40);return r.status,r.read().decode("utf-8","ignore")
    except urllib.error.HTTPError as e: return e.code,""
    except Exception as e: return "ERR "+type(e).__name__,""
for base in ["https://www.metro-markets.com","https://www.hyperone.com.eg"]:
    s,h=get(base+"/")
    hrefs=re.findall(r'href="([^"#]+)"',h)
    print("== n",base,len(hrefs)); print("== sample",[x for x in hrefs if not x.endswith(('.css','.js','.png','.ico','.svg','.woff2'))][:70])
    print("== hints","graphql" in h, "price" in h, re.findall(r'"price[A-Za-z_]*"\s*:\s*[0-9.]+',h)[:5], h.count("data-price-amount"))

import urllib.request,urllib.error,re
UA="Mozilla/5.0 (compatible; OroodBot/1.0; +https://orood-eg.vercel.app)"
def get(u):
    try: r=urllib.request.urlopen(urllib.request.Request(u,headers={"User-Agent":UA}),timeout=30);return r.status,r.read().decode("utf-8","ignore")
    except urllib.error.HTTPError as e: return e.code,""
    except Exception as e: return "ERR "+type(e).__name__,""
for base in ["https://www.metro-markets.com","https://metromarkets.com.eg","https://www.metromarket.com.eg","https://hyperone.com.eg","https://www.hyperone.com.eg","https://www.seoudisupermarket.com","https://seoudisupermarket.com"]:
    s,r=get(base+"/robots.txt"); print("== R",base,s,r[:500].replace("\n"," | "))
    s,h=get(base+"/"); print("== H",base,s,len(h),"shopify" if "cdn.shopify" in h else "magento" if "Magento" in h or "mage/" in h else "nuxt" if "__NUXT" in h else "next" if "__NEXT_DATA__" in h else "?", "ld",h.count("ld+json"), re.findall(r'<title>([^<]{0,80})',h)[:1])

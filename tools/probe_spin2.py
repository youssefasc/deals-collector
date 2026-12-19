import re,urllib.request,json
UA="Mozilla/5.0 (compatible; OroodBot/1.0; +https://orood-eg.vercel.app)"
def get(u):
    try: return urllib.request.urlopen(urllib.request.Request(u,headers={"User-Agent":UA}),timeout=30).read().decode("utf-8","ignore")
    except Exception as e: return "ERR "+str(e)
print("== robots", get("https://spinneys-egypt.com/robots.txt")[:600].replace("\n"," | "))
for u in ["https://spinneys-egypt.com/ar/category/fruits-vegetables","https://spinneys-egypt.com/ar/category/fruits-vegetables?page=2","https://spinneys-egypt.com/ar/deals"]:
    h=get(u)
    prods=set(re.findall(r'/ar/product/([a-z0-9\-]+)',h))
    print("== cat",u,len(h),"prods",len(prods),"prices",re.findall(r'"price":\s*"?([0-9.]+)',h)[:6],"ld",h.count("ld+json"),"nuxt","__NUXT" in h,"next","__NEXT_DATA__" in h)
    i=h.find('"price"'); print("== ctx",h[max(0,i-400):i+200].replace("\n"," "))
p=get("https://spinneys-egypt.com/ar/product/hanady-mixed-oil-s-price-spinneys")
print("== prod",len(p),re.findall(r'"price":\s*"?([0-9.]+)',p)[:4],"amount_off" in p)

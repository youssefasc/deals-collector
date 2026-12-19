import urllib.request,urllib.error,re
UA="Mozilla/5.0 (compatible; OroodBot/1.0; +https://orood-eg.vercel.app)"
def get(u):
    try: r=urllib.request.urlopen(urllib.request.Request(u,headers={"User-Agent":UA}),timeout=40);return r.status,r.read().decode("utf-8","ignore")
    except urllib.error.HTTPError as e: return e.code,""
    except Exception as e: return "ERR "+type(e).__name__,""
for base in ["https://www.metro-markets.com","https://www.hyperone.com.eg"]:
    s,h=get(base+"/")
    cats=sorted(set(re.findall(r'href="('+re.escape(base)+r'/[a-z0-9\-/]+\.html)"',h)))
    print("== cats",base,len(cats),cats[:40])
    for sm in ["/sitemap.xml","/pub/sitemap.xml","/media/sitemap.xml","/sitemap/sitemap.xml"]:
        s2,x=get(base+sm); print("== sm",sm,s2,len(x),x[:200].replace("\n"," "))
    if cats:
        c=cats[min(5,len(cats)-1)]; s3,p=get(c+"?product_list_limit=36")
        print("== cat",c,s3,len(p),"items",p.count("product-item-info"),"prices",re.findall(r'data-price-amount="([0-9.]+)"',p)[:8],"old",p.count('old-price'))
        i=p.find("product-item-info"); print("== snip",re.sub(r"\s+"," ",p[i:i+2500]))

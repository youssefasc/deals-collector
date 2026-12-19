import urllib.request,urllib.error,re,gzip
UA="Mozilla/5.0 (compatible; OroodBot/1.0; +https://orood-eg.vercel.app)"
def get(u):
    try:
        b=urllib.request.urlopen(urllib.request.Request(u,headers={"User-Agent":UA}),timeout=40).read()
        try:b=gzip.decompress(b)
        except Exception:pass
        return 200,b.decode("utf-8","ignore")
    except urllib.error.HTTPError as e: return e.code,""
    except Exception as e: return "ERR "+str(e)[:60],""
s,r=get("https://www.carrefouregypt.com/robots.txt"); print("== robots",s,r[:700].replace("\n"," | "))
s,x=get("https://www.carrefouregypt.com/sitemap.xml"); locs=re.findall(r"<loc>([^<]+)</loc>",x); print("== sm",s,len(locs),locs[:12])
ps=[l for l in locs if "product" in l.lower()]
if ps:
    s,y=get(ps[0]); ll=re.findall(r"<loc>([^<]+)</loc>",y); print("== psm",ps[0],s,len(ll),ll[:3])
    if ll:
        s,p=get(ll[0]); print("== page",s,len(p),"ld",p.count("ld+json"),"next","__NEXT_DATA__" in p, re.findall(r'"price":\s*"?([0-9.]+)',p)[:4])

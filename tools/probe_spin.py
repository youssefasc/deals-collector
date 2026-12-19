import re,urllib.request,collections
UA="Mozilla/5.0 (compatible; OroodBot/1.0; +https://orood-eg.vercel.app)"
def get(u):
    try: return urllib.request.urlopen(urllib.request.Request(u,headers={"User-Agent":UA}),timeout=30).read().decode("utf-8","ignore")
    except Exception as e: return "ERR "+str(e)
sm=get("https://mcprod.spinneys-egypt.com/media/ar-sitemap.xml")
locs=re.findall(r"<loc>([^<]+)</loc>",sm)
print("== locs",len(locs))
print("== hosts",collections.Counter(re.match(r"https?://[^/]+",u).group(0) for u in locs).most_common(5))
print("== depth",collections.Counter(u.count("/") for u in locs).most_common(8))
for u in locs[:5]+locs[400:405]+locs[-5:]: print("== s",u)
for u in [locs[-1],locs[-50],locs[len(locs)//2]]:
    h=get(u); print("== page",u,len(h),"ld" , h.count("application/ld+json"),"Product" in h, re.findall(r'"price":\s*"?([0-9.]+)',h)[:3])
h=get("https://spinneys-egypt.com/ar"); print("== home",len(h), re.findall(r'href="(/ar/[^"]+)"',h)[:30])

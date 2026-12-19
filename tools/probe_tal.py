import urllib.request,urllib.error,re,json
UA="Mozilla/5.0 (compatible; OroodBot/1.0; +https://orood-eg.vercel.app)"
V="/egypt/grocery/619848/maadi-old-el-nahda-street"
def get(u):
    try: r=urllib.request.urlopen(urllib.request.Request("https://www.talabat.com"+u,headers={"User-Agent":UA}),timeout=40);return r.status,r.read().decode("utf-8","ignore")
    except urllib.error.HTTPError as e: return e.code,""
st,h=get(V+"?aid=9838"); print("== vendor",st,len(h),"next","__NEXT_DATA__" in h)
links=sorted(set(re.findall(r'href="('+re.escape(V)+r'/[a-z0-9-]+/[a-z0-9-]+)',h))); print("== links",len(links),links[:5])
if links:
    st,h2=get(links[0]+"?aid=9838"); m=re.search(r'<script id="__NEXT_DATA__"[^>]*>(.*?)</script>',h2,re.S)
    print("== cat",st,len(h2),bool(m))
    if m:
        s=m.group(1); i=s.find('"dhVendorId"'); print("== sample",s[max(0,i-300):i+500])

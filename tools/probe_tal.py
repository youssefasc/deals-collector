import urllib.request,urllib.error,re,json
UA="Mozilla/5.0 (compatible; OroodBot/1.0; +https://orood-eg.vercel.app)"
for u in ["https://www.talabat.com/egypt/talabat-mart/product/rehana-clove-40-gm/s/912635","https://www.talabat.com/egypt/talabat-mart/product/dolphin-tuna-one-piece-spicy-easy-open-200g/s/926967","https://www.talabat.com/egypt/talabat-mart/product/x/s/942088"]:
    try:
        h=urllib.request.urlopen(urllib.request.Request(u,headers={"User-Agent":UA}),timeout=30).read().decode("utf-8","ignore")
    except urllib.error.HTTPError as e: print("== ",u,e.code); continue
    m=re.search(r'<script id="__NEXT_DATA__"[^>]*>(.*?)</script>',h,re.S)
    ld=re.findall(r'application/ld\+json"[^>]*>(.*?)</script>',h,re.S)
    print("== ",u,len(h),"next",bool(m),"ld",len(ld))
    for x in ld: print("== ld",x[:600])
    if m:
        s=m.group(1)
        for k in ["price","originalPrice","title","sku","inStock","image"]:
            print("== k",k,re.findall(r'"'+k+r'":\s*("[^"]{0,90}"|[0-9.]+|true|false)',s)[:3])

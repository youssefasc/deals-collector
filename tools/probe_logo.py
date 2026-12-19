import urllib.request,re
UA="Mozilla/5.0 (compatible; OroodBot/1.0; +https://orood-eg.vercel.app)"
for u in ["https://www.hyperone.com.eg/ar","https://www.metro-markets.com"]:
    h=urllib.request.urlopen(urllib.request.Request(u,headers={"User-Agent":UA}),timeout=40).read().decode("utf-8","ignore")
    print("== ",u,[x for x in re.findall(r'(?:src|href|content)="([^"]+\.(?:png|svg|jpg|webp)[^"]*)"',h) if re.search(r'logo|icon|favicon|apple',x,re.I)][:12])

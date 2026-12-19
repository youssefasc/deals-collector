import urllib.request,urllib.error
UA="Mozilla/5.0 (compatible; OroodBot/1.0; +https://orood-eg.vercel.app)"
for u in ["https://www.talabat.com/robots.txt","https://www.talabat.com/egypt/talabat-mart"]:
    try:
        r=urllib.request.urlopen(urllib.request.Request(u,headers={"User-Agent":UA}),timeout=30);b=r.read().decode("utf-8","ignore");print("== ",u,r.status,len(b),b[:400].replace("\n"," | "))
    except urllib.error.HTTPError as e: print("== ",u,"HTTP",e.code,e.read()[:200])
    except Exception as e: print("== ",u,"ERR",e)

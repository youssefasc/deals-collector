import urllib.request,re
UA="Mozilla/5.0 (compatible; OroodBot/1.0; +https://orood-eg.vercel.app)"
h=urllib.request.urlopen(urllib.request.Request("https://www.hyperone.com.eg/ar",headers={"User-Agent":UA}),timeout=40).read().decode("utf-8","ignore")
print("== og",re.findall(r'property="og:image"[^>]*content="([^"]+)"|content="([^"]+)"[^>]*property="og:image"',h)[:3])
print("== imgs",[x for x in re.findall(r'(?:src|href|srcset)="([^"]+)"',h) if re.search(r'logo',x,re.I)][:15])
print("== svgs",re.findall(r'/_nuxt/[^"\s]*logo[^"\s]*',h,re.I)[:10])

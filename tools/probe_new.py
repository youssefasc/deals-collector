import urllib.request,re,json
UA="Mozilla/5.0 (compatible; OroodBot/1.0; +https://orood-eg.vercel.app)"
h=urllib.request.urlopen(urllib.request.Request("https://www.hyperone.com.eg/ar/category/food-cupboard",headers={"User-Agent":UA}),timeout=40).read().decode()
a=json.loads(re.search(r'<script[^>]*id="__NUXT_DATA__"[^>]*>(.*?)</script>',h,re.S).group(1))
def res(i,d=0):
    if d>6 or not isinstance(i,int) or isinstance(i,bool) or i<0 or i>=len(a): return i
    x=a[i]
    if isinstance(x,dict): return {k:res(y,d+1) for k,y in x.items()}
    if isinstance(x,list):
        if x and isinstance(x[0],str) and x[0] in("Reactive","ShallowReactive","Ref","ShallowRef"): return res(x[1],d) if len(x)>1 else None
        return [res(y,d+1) for y in x]
    return x
n=0
for i,v in enumerate(a):
    if isinstance(v,dict) and "price_range" in v:
        n+=1
        if n==1: print("== keys",list(v.keys())); print("== item",json.dumps(res(i),ensure_ascii=False)[:2500])
print("== count",n)
for k in ["total_count","total_pages","page_info"]:
    for i,v in enumerate(a):
        if isinstance(v,dict) and k in v: print("== pg",k,json.dumps(res(i),ensure_ascii=False)[:300]); break
print("== cats",sorted(set(re.findall(r'href="(/ar/category/[a-z0-9\-/]+)"',h)))[:80])

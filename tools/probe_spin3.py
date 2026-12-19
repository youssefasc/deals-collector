import re,urllib.request,json
UA="Mozilla/5.0 (compatible; OroodBot/1.0; +https://orood-eg.vercel.app)"
def get(u):
    try: return urllib.request.urlopen(urllib.request.Request(u,headers={"User-Agent":UA}),timeout=30).read().decode("utf-8","ignore")
    except Exception as e: return "ERR "+str(e)
def nuxt(h):
    m=re.search(r'<script[^>]*id="__NUXT_DATA__"[^>]*>(.*?)</script>',h,re.S)
    return json.loads(m.group(1)) if m else None
def res(a,i,d=0):
    if d>6 or not isinstance(i,int) or i<0: return i
    v=a[i]
    if isinstance(v,dict): return {k:res(a,x,d+1) for k,x in v.items()}
    if isinstance(v,list):
        if v and isinstance(v[0],str) and v[0] in("Reactive","ShallowReactive","Ref","ShallowRef","EmptyRef"): return res(a,v[1],d) if len(v)>1 else None
        return [res(a,x,d+1) for x in v]
    return v
def prods(h):
    a=nuxt(h); out=[]
    if not a: return out
    for i,v in enumerate(a):
        if isinstance(v,dict) and "priceBefore" in v and "sku" in v:
            p=res(a,i); out.append({k:p.get(k) for k in("sku","name","url_key","price","priceBefore","inStock","stock")}|{"img":str(p.get("thumbnail"))[:120]})
    return out
h=get("https://spinneys-egypt.com/ar/category/fruits-vegetables")
P=prods(h); print("== n",len(P)); [print("== p",json.dumps(x,ensure_ascii=False)[:400]) for x in P[:3]]
for q in ["?p=2","?currentPage=2","?pageNumber=2","/page/2"]:
    P2=prods(get("https://spinneys-egypt.com/ar/category/fruits-vegetables"+q)); print("== pg",q,len(P2),P2[0]["sku"] if P2 else None, "first1",P[0]["sku"] if P else None)
cats=sorted(set(re.findall(r'/ar/category/([a-z0-9\-/]+)',h))); print("== cats",len(cats),cats[:80])
for k in ["total_count","totalCount","total_pages","page_info"]: 
    i=h.find(k); print("== k",k,h[i:i+120] if i>=0 else None)

import urllib.request,urllib.error,re,json
UA="Mozilla/5.0 (compatible; OroodBot/1.0; +https://orood-eg.vercel.app)"
def get(u):
    try: r=urllib.request.urlopen(urllib.request.Request(u,headers={"User-Agent":UA}),timeout=40);return r.status,r.read().decode("utf-8","ignore")
    except urllib.error.HTTPError as e: return e.code,""
    except Exception as e: return "ERR "+type(e).__name__,""
def nuxt(h):
    m=re.search(r'<script[^>]*id="__NUXT_DATA__"[^>]*>(.*?)</script>',h,re.S)
    return json.loads(m.group(1)) if m else None
s,h=get("https://www.hyperone.com.eg/ar/category/food-cupboard")
a=nuxt(h); print("== h1",s,len(h),bool(a))
if a:
    for i,v in enumerate(a):
        if isinstance(v,dict) and "sku" in v and ("price_range" in v or "price" in v):
            print("== keys",list(v.keys())[:60]); 
            def res(i,d=0):
                if d>5 or not isinstance(i,int) or isinstance(i,bool) or i<0 or i>=len(a): return i
                x=a[i]
                if isinstance(x,dict): return {k:res(y,d+1) for k,y in x.items()}
                if isinstance(x,list):
                    if x and isinstance(x[0],str) and x[0] in("Reactive","ShallowReactive","Ref","ShallowRef"): return res(x[1],d) if len(x)>1 else None
                    return [res(y,d+1) for y in x]
                return x
            print("== item",json.dumps(res(i),ensure_ascii=False)[:1500]); break
    i=h.find("totalCount"); print("== tc",h[i:i+80])
s,m=get("https://www.metro-markets.com/categoryl1/Dairy/6"); print("== m",s,len(m))
print("== mprods",len(set(re.findall(r'/product/[^"]+/\d+',m))), re.findall(r'(?:EGP|LE|ج\.م)\s*[0-9.,]+|[0-9.,]+\s*(?:EGP|LE|ج\.م)',m)[:10], "page=" in m)
i=m.find('/product/'); print("== msnip",re.sub(r"\s+"," ",m[i-800:i+1800]))

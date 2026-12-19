import urllib.request,re,json
UA="Mozilla/5.0 (compatible; OroodBot/1.0; +https://orood-eg.vercel.app)"
def get(u):
    try: return urllib.request.urlopen(urllib.request.Request(u,headers={"User-Agent":UA}),timeout=40).read().decode("utf-8","ignore")
    except Exception as e: return "ERR "+str(e)
h=get("https://www.hyperone.com.eg/ar/category/food-cupboard")
print("== hosts",sorted(set(re.findall(r'https://[a-z0-9.\-]+\.[a-z]{2,}',h)))[:40])
print("== gql",re.findall(r'[^"\s]{0,60}graphql[^"\s]{0,40}',h)[:10])
for host in sorted(set(re.findall(r'https://([a-z0-9.\-]*(?:mcprod|api|backend|magento|admin)[a-z0-9.\-]*)',h))):
    print("== robots",host,get("https://"+host+"/robots.txt")[:300].replace("\n"," | "))
p=get("https://www.hyperone.com.eg/ar/product/250-6224004267199")
m=re.search(r'<script[^>]*id="__NUXT_DATA__"[^>]*>(.*?)</script>',p,re.S)
print("== prod",len(p),bool(m), re.findall(r'"(?:price|final_price|regular_price|value|stock_status|sku)":[^,]{0,30}',m.group(1) if m else "")[:20])
print("== ld",[x[:400] for x in re.findall(r'application/ld\+json">(.*?)</script>',p,re.S)][:2])

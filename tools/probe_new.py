import urllib.request,json,urllib.parse
UA="Mozilla/5.0 (compatible; OroodBot/1.0; +https://orood-eg.vercel.app)"
q='{ products(search:"", pageSize:5, currentPage:1, filter:{}) { total_count page_info{total_pages} items { sku name url_key stock_status small_image{url} price_range{ minimum_price{ regular_price{value} final_price{value} } } } } }'
for ep in ["https://www.hyperone.com.eg/graphql"]:
    for store in ["ar","default",None]:
        u=ep+"?query="+urllib.parse.quote(q)
        hd={"User-Agent":UA}
        if store: hd["Store"]=store
        try:
            b=urllib.request.urlopen(urllib.request.Request(u,headers=hd),timeout=40).read().decode()
            print("== ",store,b[:1500])
        except Exception as e: print("== ",store,"ERR",e, getattr(e,'read',lambda:b'')()[:300])

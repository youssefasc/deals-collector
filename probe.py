import grocery_http as g, json, re, sys
for u in json.load(open('urls.json')):
    s=u.rsplit('/',1)[1]
    try: h=g.get(u) or ''
    except g.Blocked as e: print('BLOCK',e); break
    its=g._tal_items(h); m=re.search(r'<title>(.*?)</title>',h); 
    me=[x for x in its if str(x['sku'])==s]
    print(s,'code',g.CODE,'len',len(h),'items',len(its),'me',[(x['price'],x.get('inStock')) for x in me],'title',m and m.group(1)[:80])
    d=re.search(r'<script id="__NEXT_DATA__"[^>]*>(.*?)</script>',h,re.S)
    if d and not me:
        j=json.loads(d.group(1)); pp=j.get('props',{}).get('pageProps',{}); print('  keys',list(pp)[:20], json.dumps({k:v for k,v in pp.items() if not isinstance(v,(dict,list))},ensure_ascii=False)[:300],'page',j.get('page')); print('  sku in html',h.count(s))

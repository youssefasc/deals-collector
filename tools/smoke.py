"""فحص سريع قبل الرفع: الموقع بيفتح من غير أي خطأ جافاسكريبت، بكروت تجريبية."""
import asyncio,json,sys,threading,http.server,functools
from playwright.async_api import async_playwright
P=[{"id":f"{s}:{i}","store":s,"title":t,"image":None,"price":80+i,"list_price":160,"discount_pct":50,"last_change":"2026-12-21T10:00:00Z"} for i,(s,t) in enumerate([("noon_minutes","الملكة مكرونة حلقات 1 كجم"),("hyperone","El Maleka Pasta - 400g"),("talabat","مياه - 6 × 1.5 لتر"),("spinneys","شامبو")])]
class H(http.server.SimpleHTTPRequestHandler):
    def log_message(s,*a):pass
async def main():
    sv=http.server.ThreadingHTTPServer(("127.0.0.1",0),functools.partial(H,directory="site"));threading.Thread(target=sv.serve_forever,daemon=True).start()
    U=f"http://127.0.0.1:{sv.server_port}/"
    async def api(r):
        u=r.request.url
        v={"rank=1":[{"v":{"groups":4000,"rows":[["hyperone",62,3.5,1900],["spinneys",47,7.6,2400],["noon_minutes",17,12.3,2400]]}}],"/api/home":{"hot":P,"drops":P,"fresh":P,"counts":{},"total":4},"/api/sections":[{"v":{"best":P,"lowest":P}}],"/api/super":[{"v":P}],"/api/collections":{"top100":P},"/api/feed":P,"/api/cmp":[{"v":{}}]}
        for k,x in v.items():
            if k in u:return await r.fulfill(json=x)
        if u.startswith(U):return await r.continue_()
        return await r.abort()
    async with async_playwright() as p:
        b=await p.chromium.launch();g=await b.new_page(viewport={"width":390,"height":844},device_scale_factor=2);E=[];g.on("pageerror",lambda e:E.append(str(e)));await g.route("**/*",api)
        for h in ("#/","#/deals","#/super","#/cats","#/collections","#/p/noon_minutes%3A0"):
            await g.goto(U+h);await g.wait_for_timeout(900)
            n=await g.evaluate("document.querySelectorAll('.card').length");print(h,n)
            if h in("#/","#/deals","#/super") and not n:E.append("مفيش كروت في "+h)
            if h=="#/" and len(sys.argv)>1:
                await g.evaluate("document.querySelector('#rankSec').scrollIntoView();scrollBy(0,-420)");await g.wait_for_timeout(300);await g.screenshot(path=sys.argv[1])
        await b.close()
    print("ERR",E) if E else print("OK");sys.exit(1 if E else 0)
asyncio.run(main())

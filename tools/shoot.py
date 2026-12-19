import asyncio,json,time
from playwright.async_api import async_playwright
SITES=[("as","https://theangryshopper.com/"),("as_deals","https://theangryshopper.com/deals"),("mt","https://www.3rood-mtr2a.com/"),("ours","https://orood-eg.vercel.app/"),("ours_deals","https://orood-eg.vercel.app/#/deals")]
async def main():
    rep={}
    async with async_playwright() as p:
        b=await p.chromium.launch()
        for name,url in SITES:
            pg=await b.new_page(viewport={"width":390,"height":844},device_scale_factor=2,is_mobile=True)
            reqs=[];pg.on("requestfinished",lambda r,L=reqs:L.append(r))
            t0=time.time()
            try: await pg.goto(url,wait_until="load",timeout=60000)
            except Exception as e: rep[name]={"err":str(e)[:120]};continue
            tl=round(time.time()-t0,1)
            await pg.wait_for_timeout(4000)
            tot=0
            for r in reqs:
                try: s=await r.sizes(); tot+=s.get("responseBodySize",0)
                except Exception: pass
            m=await pg.evaluate("({imgs:document.images.length,broken:[...document.images].filter(i=>i.complete&&!i.naturalWidth).length,h:document.body.scrollHeight,title:document.title,txt:document.body.innerText.slice(0,1500)})")
            rep[name]={"load_s":tl,"requests":len(reqs),"kb":round(tot/1024),**m}
            for i in range(4):
                await pg.evaluate(f"scrollTo(0,{i*780})");await pg.wait_for_timeout(1200)
                await pg.screenshot(path=f"shots/{name}{i}.jpg",type="jpeg",quality=60)
        await b.close()
    json.dump(rep,open("shots/report.json","w"),ensure_ascii=False,indent=1)
asyncio.run(main())

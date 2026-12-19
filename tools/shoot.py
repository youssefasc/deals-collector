import asyncio,json,time
from playwright.async_api import async_playwright
async def main():
    rep={}
    async with async_playwright() as p:
        b=await p.chromium.launch();pg=await b.new_page(viewport={"width":390,"height":844},device_scale_factor=2,is_mobile=True)
        reqs=[];pg.on("requestfinished",lambda r:reqs.append(r))
        t0=time.time();await pg.goto("https://deals.3rrood.com",wait_until="load",timeout=60000);rep["load_s"]=round(time.time()-t0,1)
        await pg.wait_for_timeout(5000);rep["requests"]=len(reqs)
        rep["txt"]=await pg.evaluate("document.body.innerText.slice(0,2500)")
        for i in range(5):
            await pg.evaluate(f"scrollTo(0,{i*800})");await pg.wait_for_timeout(1500);await pg.screenshot(path=f"shots/mt{i}.jpg",type="jpeg",quality=60)
        links=await pg.evaluate("[...document.querySelectorAll('a')].map(a=>a.href).filter(h=>h.includes('3rrood')).slice(0,40)")
        rep["links"]=links
        await b.close()
    json.dump(rep,open("shots/mt.json","w"),ensure_ascii=False,indent=1)
asyncio.run(main())

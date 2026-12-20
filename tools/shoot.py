import asyncio
from playwright.async_api import async_playwright
async def main():
    async with async_playwright() as p:
        b=await p.chromium.launch();pg=await b.new_page(viewport={"width":390,"height":844},device_scale_factor=2,is_mobile=True)
        logs=[];pg.on("console",lambda m:logs.append(m.text));pg.on("pageerror",lambda e:logs.append("ERR "+str(e)))
        async def onr(r):
            if "/api/live?id" in r.url:
                try: logs.append("LIVEBODY "+(await r.text())[:200])
                except Exception as e: logs.append("bodyerr "+str(e))
        pg.on("response",lambda r:asyncio.ensure_future(onr(r)))
        await pg.goto("https://orood-eg.vercel.app/#/p/breadfast%3A10900814",wait_until="load",timeout=60000);await pg.wait_for_timeout(8000)
        logs.append("LIVE: "+str(await pg.evaluate("(document.querySelector('.livechk')||{}).textContent")))
        logs.append("PP count: "+str(await pg.evaluate("document.querySelectorAll('.pp').length")))
        logs.append("HAS liveCheck: "+str(await pg.evaluate("typeof liveCheck")))
        open("shots/log.txt","w").write("\n".join(logs))
        await pg.evaluate("scrollTo(0,250)");await pg.wait_for_timeout(800);await pg.screenshot(path="shots/live.jpg",type="jpeg",quality=65)
        await b.close()
asyncio.run(main())

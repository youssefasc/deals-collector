import asyncio
from playwright.async_api import async_playwright
async def main():
    async with async_playwright() as p:
        b=await p.chromium.launch();pg=await b.new_page(viewport={"width":390,"height":844},device_scale_factor=2,is_mobile=True)
        errs=[];pg.on("pageerror",lambda e:errs.append(str(e)))
        await pg.goto("https://orood-eg.vercel.app/#/",wait_until="load",timeout=60000);await pg.wait_for_timeout(6000)
        await pg.screenshot(path="shots/h1.jpg",type="jpeg",quality=60)
        await pg.evaluate("scrollTo(0,560)");await pg.wait_for_timeout(1500);await pg.screenshot(path="shots/h2.jpg",type="jpeg",quality=60)
        await pg.goto("https://orood-eg.vercel.app/#/deals",wait_until="load");await pg.wait_for_timeout(5000);await pg.screenshot(path="shots/h3.jpg",type="jpeg",quality=60)
        open("shots/log.txt","w").write("\n".join(errs))
        await b.close()
asyncio.run(main())

import asyncio
from playwright.async_api import async_playwright
async def main():
    async with async_playwright() as p:
        b=await p.chromium.launch();pg=await b.new_page(viewport={"width":390,"height":844},device_scale_factor=2,is_mobile=True)
        await pg.goto("https://orood-eg.vercel.app/#/super",wait_until="networkidle",timeout=60000);await pg.wait_for_timeout(5000)
        await pg.click("#spChips .chip[data-v=breadfast]");await pg.wait_for_timeout(1000)
        for i,y in enumerate([300,1100]):
            await pg.evaluate(f"scrollTo(0,{y})");await pg.wait_for_timeout(5000);await pg.screenshot(path=f"shots/img{i}.jpg",type="jpeg",quality=70)
        n=await pg.evaluate("[...document.querySelectorAll('.card .img img')].map(i=>[i.complete,i.naturalWidth,i.className]).filter(x=>!x[1]).length")
        t=await pg.evaluate("document.querySelectorAll('.card .img img').length")
        open("shots/errors.txt","w").write(f"broken {n} of {t}")
        await b.close()
asyncio.run(main())

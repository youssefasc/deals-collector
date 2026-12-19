import sys,asyncio
from playwright.async_api import async_playwright
async def main():
    async with async_playwright() as p:
        b=await p.chromium.launch()
        for name,url in [("now","https://orood-eg.vercel.app/"),("new","https://orood-eg.vercel.app/preview.html")]:
            pg=await b.new_page(viewport={"width":390,"height":844},device_scale_factor=2,is_mobile=True)
            await pg.goto(url,wait_until="networkidle",timeout=60000);await pg.wait_for_timeout(5000)
            for i,y in enumerate([0,800,1600]):
                await pg.evaluate(f"scrollTo(0,{y})");await pg.wait_for_timeout(1200)
                await pg.screenshot(path=f"shots/{name}{i}.jpg",type="jpeg",quality=80)
        await b.close()
asyncio.run(main())

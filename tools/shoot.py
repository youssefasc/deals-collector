import asyncio
from playwright.async_api import async_playwright
async def main():
    async with async_playwright() as p:
        b=await p.chromium.launch();pg=await b.new_page(viewport={"width":390,"height":844},device_scale_factor=2,is_mobile=True)
        await pg.goto("https://orood-eg.vercel.app/#/deals",wait_until="networkidle",timeout=60000);await pg.wait_for_timeout(5000)
        await pg.screenshot(path="shots/v3_0.jpg",type="jpeg",quality=60)
        await pg.click("#stChips .chip[data-v=breadfast]");await pg.wait_for_timeout(4000);await pg.screenshot(path="shots/v3_1.jpg",type="jpeg",quality=60)
        await b.close()
asyncio.run(main())

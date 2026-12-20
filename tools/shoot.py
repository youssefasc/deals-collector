import asyncio
from playwright.async_api import async_playwright
async def main():
    async with async_playwright() as p:
        b=await p.chromium.launch();pg=await b.new_page(viewport={"width":390,"height":844},device_scale_factor=2,is_mobile=True)
        await pg.goto("https://orood-eg.vercel.app/#/p/breadfast%3A10900814",wait_until="load",timeout=60000);await pg.wait_for_timeout(7000)
        await pg.evaluate("scrollTo(0,250)");await pg.wait_for_timeout(800);await pg.screenshot(path="shots/live.jpg",type="jpeg",quality=65)
        await b.close()
asyncio.run(main())

import asyncio
from playwright.async_api import async_playwright
U=["https://www.hyperone.com.eg/apple-touch-icon.png","https://www.hyperone.com.eg/maskable-icon-512x512.png","https://www.hyperone.com.eg/favicon-96x96.png","https://www.hyperone.com.eg/favicon.svg","https://www.google.com/s2/favicons?domain=hyperone.com.eg&sz=128"]
async def main():
    async with async_playwright() as p:
        b=await p.chromium.launch();pg=await b.new_page(viewport={"width":900,"height":260})
        html="<body style='background:#ddd;display:flex;gap:10px'>"+"".join(f"<div><img src='{u}' style='width:160px;height:160px;object-fit:contain;background:#fff'><br>{i}</div>" for i,u in enumerate(U))+"</body>"
        await pg.set_content(html);await pg.wait_for_timeout(6000);await pg.screenshot(path="shots/ho_logos.png");await b.close()
asyncio.run(main())

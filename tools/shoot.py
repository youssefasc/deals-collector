import asyncio
from playwright.async_api import async_playwright
U="https://orood-eg.vercel.app/"
G="box-shadow:0 8px 24px rgba(20,22,28,.10)!important;"
BASE=""".top,body.is-home .top{border-radius:0!important;border:0!important;box-shadow:none!important}
.brand b{color:#14130f!important;text-shadow:none!important}.brand .logo{box-shadow:none!important}
.brand small{background:rgba(255,255,255,.75)!important;color:#14130f!important;border:1px solid #ebe4da}
.topsearch{background:#fff!important;box-shadow:none!important;border:1.5px solid #e6ddd1!important}
.statcard2{box-shadow:none!important;border:1px solid #ece5da}"""
V={
"1":BASE+""".top{background:linear-gradient(transparent 62%,#f4f5f8),radial-gradient(120% 150% at 0 20%,#fbdfd3 0,#fae8df 38%,#f6f4ef 78%)!important}""",
"2":BASE+""".top{background:linear-gradient(transparent 62%,#f4f5f8),radial-gradient(120% 150% at 0 10%,#ffc9ad 0,#fddfcf 36%,#f7f3ec 78%)!important}.topsearch{border:2px solid #14130f!important;border-radius:999px!important}""",
"3":BASE+""".top{background:linear-gradient(transparent 62%,#f4f5f8),radial-gradient(75% 120% at 0 0,#fcd9ca 0,transparent 75%),radial-gradient(70% 110% at 100% 100%,#fde6d8 0,transparent 75%),#f7f4ee!important}.brand small{background:#14130f!important;color:#fff!important;border:0}""",
}
async def main():
    async with async_playwright() as p:
        b=await p.chromium.launch()
        for h,n in (("#/","h"),("#/deals","d")):
            for k,c in V.items():
                pg=await b.new_page(viewport={"width":390,"height":560},device_scale_factor=2,is_mobile=True)
                await pg.goto(U+h,wait_until="load",timeout=60000);await pg.wait_for_timeout(4500)
                await pg.add_style_tag(content=c);await pg.wait_for_timeout(700)
                await pg.screenshot(path=f"shots/hd_{n}{k}.jpg",type="jpeg",quality=88);await pg.close()
        await b.close()
asyncio.run(main())

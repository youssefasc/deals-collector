import asyncio
from playwright.async_api import async_playwright
U="https://orood-eg.vercel.app/"
G="box-shadow:0 8px 24px rgba(20,22,28,.10)!important;"
V={
"1":""".top{background:radial-gradient(90% 130% at 100% 0,#ff6a1f 0,#ff8b3dcc 28%,#ffb98455 52%,transparent 72%),radial-gradient(70% 90% at 0 0,#14161c 0,#14161c99 22%,#14161c22 50%,transparent 68%),radial-gradient(80% 70% at 40% 110%,#ffd9bd 0,transparent 70%),#fff!important}
 .brand b{color:#14161c!important;text-shadow:0 0 14px #ffffff88!important}.brand small{background:#14161c!important;color:#fff!important}
 .topsearch{background:rgba(255,255,255,.78)!important;-webkit-backdrop-filter:blur(14px);backdrop-filter:blur(14px);border:1.5px solid #fff!important;"""+G+"}",
"2":""".top{background:radial-gradient(75% 110% at 0 0,#ff6a1f 0,#ff6a1fbb 25%,#ff6a1f33 52%,transparent 72%),radial-gradient(60% 80% at 60% 120%,#ff8b3d88 0,transparent 70%),radial-gradient(40% 60% at 38% -10%,#ffffff66 0,transparent 75%),#101218!important}
 .brand small{background:rgba(255,255,255,.14)!important;border:1px solid rgba(255,255,255,.18)}
 .topsearch{background:rgba(255,255,255,.94)!important;border:0!important;box-shadow:0 8px 26px rgba(0,0,0,.35)!important}""",
"3":""".top{background:radial-gradient(85% 125% at 100% 0,#101218 0,#101218f2 34%,#10121899 52%,transparent 76%),radial-gradient(70% 100% at 0 100%,#fff 0,#ffffffcc 22%,#ffffff33 52%,transparent 72%),linear-gradient(100deg,#ff9a4d,#ff5a1f)!important}
 .brand small{background:rgba(255,255,255,.16)!important;border:1px solid rgba(255,255,255,.2)}
 .topsearch{background:rgba(255,255,255,.95)!important;border:0!important;box-shadow:0 8px 24px rgba(20,22,28,.22)!important}""",
"4":""".top,body.is-home .top{border-radius:0!important;background:radial-gradient(60% 75% at 85% 5%,#ff6a1f77 0,transparent 75%),radial-gradient(55% 70% at 10% 15%,#ffb37a88 0,transparent 75%),linear-gradient(#fff3ea,#f4f5f8)!important}
 .brand b{color:#14161c!important;text-shadow:none!important}.brand small{background:rgba(255,255,255,.7)!important;color:#14161c!important;border:1px solid #fff}
 .topsearch{background:rgba(255,255,255,.85)!important;border:2px solid #14161c!important;box-shadow:none!important}""",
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

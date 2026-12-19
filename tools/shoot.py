import asyncio
from playwright.async_api import async_playwright
B="https://orood-eg.vercel.app/"
PAGES=[("home",B,[0,900,1800,2700,3600,4500]),("deals",B+"#/deals",[0]),("store_bf",B+"#/deals?store=breadfast",[0]),("store_tal",B+"#/deals?store=talabat",[0]),
       ("cats",B+"#/cats",[0]),("coupons",B+"#/coupons",[0]),("search",B+"#/search?q=%D8%B3%D9%83%D8%B1",[0])]
async def main():
    errs=[]
    async with async_playwright() as p:
        b=await p.chromium.launch()
        for name,url,ys in PAGES:
            pg=await b.new_page(viewport={"width":390,"height":844},device_scale_factor=2,is_mobile=True)
            pg.on("pageerror",lambda e,n=name: errs.append(f"{n}: JS {e}"))
            pg.on("response",lambda r,n=name: errs.append(f"{n}: HTTP {r.status} {r.url[:120]}") if r.status>=400 and "orood" in r.url else None)
            await pg.goto(url,wait_until="networkidle",timeout=60000);await pg.wait_for_timeout(6000)
            for i,y in enumerate(ys):
                await pg.evaluate(f"scrollTo(0,{y})");await pg.wait_for_timeout(1500)
                await pg.screenshot(path=f"shots/{name}{i}.jpg",type="jpeg",quality=70)
            if name=="store_bf":
                a=await pg.query_selector("a.card")
                if a:
                    await a.click();await pg.wait_for_timeout(5000);await pg.screenshot(path="shots/pdp_bf.jpg",type="jpeg",quality=70)
                    h=await pg.eval_on_selector("#buyBtn","e=>e.href") if await pg.query_selector("#buyBtn") else "none"
                    errs.append("pdp_bf buy href: "+h)
        await b.close()
    open("shots/errors.txt","w").write("\n".join(errs) or "no errors")
asyncio.run(main())

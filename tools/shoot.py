import asyncio, json
from urllib.parse import quote
from playwright.async_api import async_playwright
U = "https://orood-eg.vercel.app/"
JS = """()=>{const c=[...document.querySelectorAll('a.card')];const g=[...(document.querySelector('#grid')?document.querySelectorAll('#grid .card'):document.querySelectorAll('.grid .card'))].map(x=>x.getAttribute('href'));
return {cards:c.length,grid:g.length,dup:g.length-new Set(g).size,cheaper_elsewhere:c.filter(x=>/أرخص في/.test(x.innerText)).length,sample:c.filter(x=>/أرخص في/.test(x.innerText)).slice(0,4).map(x=>x.innerText.replace(/\\n/g,' ').slice(0,110)),sent:(document.querySelector('#sent')||{}).textContent}}"""
async def main():
    async with async_playwright() as p:
        b=await p.chromium.launch();pg=await b.new_page(viewport={"width":390,"height":844},device_scale_factor=2,is_mobile=True)
        errs=[];pg.on("pageerror",lambda e:errs.append(str(e)));res={}
        T={"home":"#/","deals":"#/deals","search":"#/deals?q="+quote("الملكة حلقات"),"search2":"#/deals?q="+quote("جهينة لبن"),"cheap":"#/deals?q="+quote("مكرونة")+"&sort=cheap","drop":"#/deals?type=drop","pct":"#/deals?type=disc&sort=pct","noon":"#/deals?store=noon_minutes&q="+quote("الملكة"),"super":"#/super"}
        for k,h in T.items():
            await pg.goto(U+h,wait_until="load",timeout=60000);await pg.wait_for_timeout(6000)
            for _ in range(3):
                await pg.evaluate("scrollTo(0,document.body.scrollHeight)");await pg.wait_for_timeout(1500)
            res[k]=await pg.evaluate(JS)
            if k in("search","super","home","deals"):
                await pg.evaluate("scrollTo(0,0)");await pg.wait_for_timeout(500);await pg.screenshot(path=f"shots/{k}_top.jpg",type="jpeg",quality=60)
                await pg.evaluate("scrollTo(0,750)");await pg.wait_for_timeout(1500);await pg.screenshot(path=f"shots/{k}.jpg",type="jpeg",quality=60)
        open("shots/log.txt","w").write(json.dumps(res,ensure_ascii=False,indent=1)+"\n"+"\n".join(errs))
        await b.close()
asyncio.run(main())

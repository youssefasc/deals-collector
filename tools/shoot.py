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
        async def shot(n):
            await pg.wait_for_timeout(2500);await pg.screenshot(path=f"shots/{n}.jpg",type="jpeg",quality=80)
        async def go(h):
            await pg.goto("about:blank");await pg.goto(U+h,wait_until="load",timeout=60000);await pg.wait_for_timeout(5000);await pg.add_script_tag(path="tools/mock.js")
        S="#/deals?q="+quote("الملكة حلقات")
        await go(S);G="scrollTo(0,document.querySelector('#grid').getBoundingClientRect().top+scrollY-170)"
        await pg.evaluate(G);await shot("m13_a");await pg.evaluate("MOCK.cards()");await shot("m13_b")
        await go("#/deals");await shot("m5_a");await pg.evaluate("MOCK.add(MOCK.css5)");await shot("m5_b")
        await go("#/");await shot("m6_a");await pg.evaluate("document.querySelector('#bestRail').scrollIntoView({block:'center'})");await shot("m6_c")
        await pg.evaluate("MOCK.add(MOCK.css6)");await shot("m6_d");await pg.evaluate("scrollTo(0,0)");await shot("m6_b")
        await pg.goto(U+"#/");await go("#/");await pg.evaluate("document.querySelector('#rankSec').scrollIntoView({block:'center'})");await shot("rank")
        await go("#/cats");await shot("cats")
        open("shots/log.txt","w").write(json.dumps(res,ensure_ascii=False,indent=1)+"\n"+"\n".join(errs))
        await b.close()
asyncio.run(main())

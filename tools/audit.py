"""فحص المسافات في كل الصفحات: حاجات لازقة في بعض، متداخلة، أو طالعة برا الشاشة."""
import asyncio,json
from urllib.parse import quote
from playwright.async_api import async_playwright
U="https://orood-eg.vercel.app/"
JS="""()=>{const out=[],W=innerWidth,name=e=>e.tagName.toLowerCase()+(e.id?'#'+e.id:'')+(e.className&&e.className.split?'.'+e.className.trim().split(/\\s+/).join('.'):'')+' «'+(e.innerText||'').trim().replace(/\\s+/g,' ').slice(0,26)+'»';
const vis=e=>{const s=getComputedStyle(e),r=e.getBoundingClientRect();return s.display!=='none'&&s.visibility!=='hidden'&&!['absolute','fixed','sticky'].includes(s.position)&&r.width>4&&r.height>4};
const seen=new Set();
for(const p of document.querySelectorAll('#app,#app *,.top-in,.foot,.foot *,.sheet,.sheet *')){if(p.closest('svg')||['SELECT','P','H1','H2','B','SPAN','SMALL'].includes(p.tagName))continue;const k=[...p.children].filter(vis);
 for(let i=0;i<k.length;i++){const a=k[i].getBoundingClientRect(),scr=k[i].closest('.rail,.tgrid,.chips');if(!scr&&(a.right>W+1||a.left<-1))out.push('OUT '+name(k[i]));
  if(k[i].scrollWidth>k[i].clientWidth+2&&!scr&&!/(auto|scroll|hidden)/.test(getComputedStyle(k[i]).overflowX)&&getComputedStyle(k[i]).display!=='inline')out.push('CUT '+name(k[i]));
  for(let j=i+1;j<k.length;j++){const b=k[j].getBoundingClientRect();const ox=Math.min(a.right,b.right)-Math.max(a.left,b.left),oy=Math.min(a.bottom,b.bottom)-Math.max(a.top,b.top);
   const box=e=>{const s=getComputedStyle(e);return parseFloat(s.borderTopWidth)>0||(s.backgroundColor!=='rgba(0, 0, 0, 0)')};
   const deep=e=>box(e)||[...e.children].some(c=>vis(c)&&box(c)&&Math.abs(c.getBoundingClientRect().bottom-e.getBoundingClientRect().bottom)<2);
   if(ox>8&&oy>2)out.push('OVER '+oy.toFixed(0)+' '+name(k[i])+' × '+name(k[j]));
   else if(ox>8&&oy<=2&&oy>-5&&deep(k[i])&&deep(k[j]))out.push('TIGHT '+(-oy).toFixed(0)+'px '+name(k[i])+' | '+name(k[j]));
   else if(oy>8&&ox<=2&&ox>-4&&box(k[i])&&box(k[j]))out.push('TIGHT-H '+(-ox).toFixed(0)+'px '+name(k[i])+' | '+name(k[j]))}}}
if(document.documentElement.scrollWidth>W+1)out.push('PAGE WIDER '+document.documentElement.scrollWidth);
const c={};for(const x of out){const g=x.replace(/«.*?»/g,'');(c[g]=c[g]||[0,x])[0]++}return Object.values(c).map(([n,x])=>n+'x '+x)}"""
P={"home":"#/","deals":"#/deals","store":"#/deals?store=spinneys&cat=snacks","search":"#/deals?q="+quote("مكرونة"),"none":"#/deals?q=zzzqqq","super":"#/super","cats":"#/cats","cols":"#/collections","prod":"#/p/hyperone%3A6224001105012","sheet":"#/deals"}
async def main():
    async with async_playwright() as p:
        b=await p.chromium.launch();res={}
        for W in (390,360,820):
            for n,h in P.items():
                g=await b.new_page(viewport={"width":W,"height":844},device_scale_factor=2 if W==390 else 1,is_mobile=W<500)
                await g.goto(U+h,wait_until="load",timeout=60000);await g.wait_for_timeout(5000)
                if n=="sheet":await g.evaluate("document.querySelector('#fltBtn').click()");await g.wait_for_timeout(700)
                res[f"{n}@{W}"]=await g.evaluate(JS)
                if W==390:
                    await g.screenshot(path=f"shots/a_{n}.jpg",type="jpeg",quality=70)
                    if n=="prod":await g.evaluate("scrollTo(0,330)");await g.wait_for_timeout(500);await g.screenshot(path="shots/a_prodm.jpg",type="jpeg",quality=70)
                    if n in("home","prod"):
                        await g.evaluate("document.querySelector('.botnav,.bnav,nav.bot')?.remove()")
                        for i in range(1,5):
                            await g.evaluate(f"scrollTo(0,{i*760})");await g.wait_for_timeout(900);await g.screenshot(path=f"shots/a_{n}{i}.jpg",type="jpeg",quality=60)
                await g.close()
        open("shots/audit.json","w").write(json.dumps(res,ensure_ascii=False,indent=1));await b.close()
asyncio.run(main())

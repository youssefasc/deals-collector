import {pass} from './_sb.js';
import {addBest} from './_best.js';
import {tursoReady,one} from './_turso.js';
export const config={runtime:'edge'};
// بندمج ملخص أمازون (من Turso) مع ملخص باقي المتاجر
const by=(k,desc=true)=>(a,b)=>{const x=a[k],y=b[k];if(x==null)return 1;if(y==null)return -1;const X=typeof x==='string'?Date.parse(x):x,Y=typeof y==='string'?Date.parse(y):y;return desc?Y-X:X-Y};
const mix=(a=[],b=[],k,n)=>a.concat(b).sort(by(k)).slice(0,n);
export default async function(){
  const r=await pass('site_snapshot?k=eq.home&select=v,at',20);
  if(!r.ok)return r;
  const [row]=await r.json();
  const h=row?{...row.v,at:row.at}:{};
  const cs=(h.config&&h.config.stores)||{},LIVE=Object.keys(cs).filter(k=>cs[k]&&cs[k].on&&!cs[k].hidden);
  const H=Object.keys(cs).filter(k=>!LIVE.includes(k)).concat(['amazon','amazon_resale']),ok=x=>x&&(LIVE.length?LIVE.includes(x.store):!H.includes(x.store));
  for(const k of ['hot','drops','fresh'])if(Array.isArray(h[k]))h[k]=h[k].filter(ok);
  if(h.rails)for(const c of Object.keys(h.rails))h.rails[c]=(h.rails[c]||[]).filter(ok);
  for(const k of ['counts','all_counts','maxdisc'])if(h[k])for(const s of H){const n=h[k][s]||0;delete h[k][s];if(k==='counts')h.total=Math.max(0,(h.total||0)-n);if(k==='all_counts')h.all_total=Math.max(0,(+h.all_total||0)-n)}
  if(false&&tursoReady()){
    try{
      const [m]=await one(`SELECT v FROM meta WHERE k='home'`);
      const a=m&&JSON.parse(m.v);
      if(a){
        h.hot=mix(h.hot,a.hot,'score',24);
        h.drops=mix(h.drops,a.drops,'last_change',16);
        h.fresh=mix(h.fresh,a.fresh,'first_seen',20);
        h.rails=h.rails||{};for(const c of Object.keys(a.rails||{}))h.rails[c]=mix(h.rails[c],a.rails[c],'score',14);
        const c=a.counts||{};
        h.counts={...(h.counts||{}),amazon:c.deals||0};h.total=(h.total||0)+(c.deals||0);
        h.all_counts={...(h.all_counts||{}),amazon:c.all||0};h.all_total=(+h.all_total||0)+(c.all||0);
        h.drops_24h=(h.drops_24h||0)+(c.drops_24h||0);
        if(c.maxdisc!=null)h.maxdisc={...(h.maxdisc||{}),amazon:c.maxdisc};
        h.amazon_at=a.at;
      }
    }catch(e){}
  }
  await addBest([h.hot||[],h.drops||[],h.fresh||[]]);
  return new Response(JSON.stringify(h),{headers:r.headers});
}

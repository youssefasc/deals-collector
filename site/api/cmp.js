import {pass,SB,KEY} from './_sb.js';
export const config={runtime:'edge'};
// مقارنة الأسعار: من غير id = ملخص صغير لكل المنتجات المتطابقة، وبـ id = نفس المنتج في كل المتاجر
export default async function(req){
  const id=new URL(req.url).searchParams.get('id');
  if(new URL(req.url).searchParams.get('rank'))return pass('site_snapshot?k=eq.rank&select=v,at',600);
  if(!id)return pass('site_snapshot?k=eq.cmp&select=v,at',300);
  if(id.length>120)return new Response('bad',{status:400});
  const r=await fetch(SB+'rpc/cmp_group',{method:'POST',headers:{apikey:KEY,Authorization:'Bearer '+KEY,'Content-Type':'application/json'},body:JSON.stringify({p_id:id})});
  return new Response(await r.text(),{status:r.status,headers:{'content-type':'application/json; charset=utf-8','cache-control':r.ok?'public, s-maxage=120, stale-while-revalidate=300':'no-store','access-control-allow-origin':'*'}});
}

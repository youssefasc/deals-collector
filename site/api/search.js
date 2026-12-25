import {SB,KEY} from './_sb.js';
import {addBest} from './_best.js';
export const config={runtime:'edge'};
// البحث: بيفهم الأسامي المختلفة لنفس الحاجة، وبيدوّر كمان بأسامي نفس المنتج في المتاجر التانية، وبيرجّع الأرخص من كل منتج
const S=['rel','cheap','exp','pct','drop','low','score','new'],T=['drop','disc','lowest'];
export default async function(req){
  const p=new URL(req.url).searchParams,q=(p.get('q')||'').trim().slice(0,120),n=(k,m)=>Math.min(Math.max(parseInt(p.get(k))||0,0),m);
  if(!q)return new Response('[]',{headers:{'content-type':'application/json'}});
  const st=(p.get('stores')||'').split(',').filter(x=>/^[a-z_0-9]{2,30}$/.test(x)).slice(0,20);
  const body={p_q:q,p_stores:st.length?st:null,p_cat:/^[a-z_]{2,20}$/.test(p.get('cat')||'')?p.get('cat'):null,p_type:T.includes(p.get('type'))?p.get('type'):null,p_pct:n('pct',100),p_since:n('since',1000),p_sort:S.includes(p.get('sort'))?p.get('sort'):'rel',p_limit:n('limit',60)||30,p_offset:n('offset',5000)};
  const r=await fetch(SB+'rpc/search_products',{method:'POST',headers:{apikey:KEY,'accept-encoding':'gzip',Authorization:'Bearer '+KEY,'Content-Type':'application/json'},body:JSON.stringify(body)});
  let t=await r.text();
  if(r.ok)try{const a=JSON.parse(t);await addBest([a],null,false);t=JSON.stringify(a)}catch(e){}
  return new Response(t,{status:r.status,headers:{'content-type':'application/json; charset=utf-8','cache-control':r.ok?'public, s-maxage=10':'no-store','access-control-allow-origin':'*'}});
}

// ⚠️ ده رابط البيانات الخاص بالبوت والتطبيق (أمازون مصر وأمازون ناو). متعدّلوش مع تعديلات الموقع.
import {pass,SB,KEY} from './_sb.js';
import {tursoReady} from './_turso.js';
import {wants,query,parse,comparator} from './_amz.js';
export const config={runtime:'edge'};
const out=(rows,maxAge)=>new Response(JSON.stringify(rows),{headers:{'content-type':'application/json; charset=utf-8','cache-control':`public, s-maxage=${maxAge}, stale-while-revalidate=300`,'access-control-allow-origin':'*'}});
export default async function(req){
  const p=new URL(req.url).searchParams.get('p')||'';
  if(p.length>1800)return new Response('bad',{status:400});
  // أمازون الأساسي متخزن في Turso: صفحة منتج أمازون وتاريخ سعره بيتقروا من هناك
  const w=tursoReady()?wants(p):'none';
  if(w==='only'&&/^(products\?id=eq\.|price_history\?)/.test(p)){
    try{return out(await query(p),30)}catch(e){return new Response('bad',{status:400})}
  }
  if(!(/^deals_feed\?select=/.test(p)||(/^products\?select=/.test(p)&&(/&store=eq\.[a-z_0-9]+&/.test(p)||/&(title=ilike|and=\((or\()?title\.ilike)/.test(p)||/&order=first_seen\.desc&/.test(p)))))return new Response('bad',{status:400});
  if(w==='none')return pass(p,15);
  // قوايم عروض أمازون: نفس النتيجة بتتقرا من القاعدة مرة كل ١٠ دقايق بالكتير (الميني آب بيسأل كل دقيقة ونص، وحد القراية في Turso ٥٠٠ مليون صف في الشهر)
  if(w==='only'){try{return out(await query(p),600)}catch(e){return new Response('[]',{status:200,headers:{'content-type':'application/json'}})}}
  // كل المتاجر: بنجيب من الاتنين ونرتّب مع بعض
  const q=parse(p),need=q.limit+q.offset;
  const p2=p.replace(/([?&])limit=\d+/,`$1limit=${need}`).replace(/([?&])offset=\d+/,'$1offset=0');
  const [a,b]=await Promise.all([
    fetch(SB+p2,{headers:{apikey:KEY,Authorization:'Bearer '+KEY}}).then(r=>r.ok?r.json():null).catch(()=>null),
    query(p,{limit:need,offset:0}).catch(()=>[]),
  ]);
  if(!a)return pass(p,15);
  const rows=a.concat(b);
  if(q.order.length)rows.sort(comparator(q.order));
  return out(rows.slice(q.offset,q.offset+q.limit),15);
}

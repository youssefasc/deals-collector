import {SB,KEY} from './_sb.js';
// الأرخص هو الأساسي: كل منتج له نفس المنتج أرخص في متجر تاني بيتحط معاه «best» = بيانات الأرخص، والموقع بيعرضه مكانه.
// لو حصلت أي مشكلة بنرجّع القايمة زي ما هي.
// ومع كل منتج «last_seen» = آخر مرة اتأكدنا من سعره هو (سبينيس وطلبات، والباقي لفته قصيرة ومكتوبة للمتجر كله)
export async function addBest(lists,stores,best=true){
  try{
    const ids=[...new Set(lists.flat().filter(x=>x&&x.id).map(x=>x.id))].slice(0,1500);
    if(!ids.length)return;
    const r=await fetch(SB+'rpc/list_extra',{method:'POST',headers:{apikey:KEY,'accept-encoding':'gzip',Authorization:'Bearer '+KEY,'Content-Type':'application/json'},body:JSON.stringify({p_ids:ids,p_stores:stores&&stores.length?stores:null,p_best:best}),signal:AbortSignal.timeout(4000)});
    if(!r.ok)return;
    const j=await r.json()||{},m=j.best||{},t=j.seen||{};
    for(const l of lists)for(const x of l)if(x){if(t[x.id])x.last_seen=t[x.id];const b=m[x.id];if(b){if(t[b.id])b.last_seen=t[b.id];x.best=b}}
  }catch(e){}
}

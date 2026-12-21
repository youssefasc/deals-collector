import {SB,KEY} from './_sb.js';
// الأرخص هو الأساسي: كل منتج له نفس المنتج أرخص في متجر تاني بيتحط معاه «best» = بيانات الأرخص، والموقع بيعرضه مكانه.
// لو حصلت أي مشكلة بنرجّع القايمة زي ما هي.
export async function addBest(lists,stores){
  try{
    const ids=[...new Set(lists.flat().filter(x=>x&&x.id).map(x=>x.id))].slice(0,1500);
    if(!ids.length)return;
    const r=await fetch(SB+'rpc/best_rows',{method:'POST',headers:{apikey:KEY,Authorization:'Bearer '+KEY,'Content-Type':'application/json'},body:JSON.stringify({p_ids:ids,p_stores:stores&&stores.length?stores:null}),signal:AbortSignal.timeout(4000)});
    if(!r.ok)return;
    const m=await r.json()||{};
    for(const l of lists)for(const x of l)if(x&&m[x.id])x.best=m[x.id];
  }catch(e){}
}

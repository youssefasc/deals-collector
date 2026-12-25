import {pass} from './_sb.js';
import {addBest} from './_best.js';
export const config={runtime:'edge'};
export default async function(){
  const r=await pass('site_snapshot?k=eq.collections&select=v,at',20);
  if(!r.ok)return r;
  const [row]=await r.json();
  if(row)await addBest(Object.values(row.v||{}).filter(Array.isArray),null,false);
  return new Response(JSON.stringify(row?{...row.v,at:row.at}:{}),{headers:r.headers});
}

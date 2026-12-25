import {pass} from './_sb.js';
import {addBest} from './_best.js';
export const config={runtime:'edge'};
export default async function(){
  const r=await pass('site_snapshot?k=eq.super&select=v,at',120,200);   // القايمة بتتجهز كل دقيقتين، وأقصى عمر للنسخة زي ما كان
  if(!r.ok)return r;
  const j=await r.json(),v=(j[0]&&j[0].v)||{};
  await addBest([Array.isArray(v)?v:[]]);
  return new Response(JSON.stringify(j),{headers:r.headers});
}

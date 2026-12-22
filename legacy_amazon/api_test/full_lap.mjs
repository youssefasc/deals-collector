import http from 'http';import{DatabaseSync}from'node:sqlite';import assert from'assert';
const db=new DatabaseSync(':memory:');let F=0,bump=0,mode='ok',seen=[];const N=3000; // كتالوج وهمي: كل كلمة ليها عدد منتجات مختلف وأسعار موزعة
const store=new Map();const P=await import('./api/_amzplan.js');
P.PLAN.forEach((p,k)=>{const n=k%3===0?40:260;for(let j=0;j<n;j++){const a='B0'+String(k).padStart(3,'0')+String(j).padStart(5,'0');store.set(a,{a,k,price:5+((j*37)%400)*(j%9===0?40:3),t:(p.cat==='phones'&&j%2?'جراب ':'منتج ')+j})}});
const item=x=>({asin:x.a,detailPageURL:'https://www.amazon.eg/dp/'+x.a,itemInfo:{title:{displayValue:x.t}},customerReviews:{count:9,starRating:{value:4.1}},images:{primary:{large:{url:'https://m/x.jpg'}}},offersV2:{listings:[{isBuyBoxWinner:true,condition:{value:'New'},availability:{type:'IN_STOCK'},price:{money:{amount:x.price-bump,currency:'EGP'},...(x.price%2?{savingBasis:{money:{amount:x.price*2}}}:{})}}]}});
const body=r=>new Promise(k=>{let b='';r.on('data',d=>b+=d).on('end',()=>k(b))});
http.createServer(async(q,r)=>{const b=await body(q),out=(s,o)=>{r.writeHead(s,{'content-type':'application/json'});r.end(JSON.stringify(o))};
 if(q.url=='/token')return out(200,{access_token:'T',expires_in:3600});
 if(q.url=='/v2/pipeline'){return out(200,{results:JSON.parse(b).requests.map(x=>{if(x.type=='close')return{type:'ok'};try{const s=db.prepare(x.stmt.sql),rows=s.all(...x.stmt.args.map(v=>v.type=='null'?null:v.type=='text'?v.value:Number(v.value))),c=rows.length?Object.keys(rows[0]):[];return{type:'ok',response:{result:{cols:c.map(name=>({name})),rows:rows.map(o=>c.map(k=>o[k]===null?{type:'null'}:typeof o[k]=='number'?{type:Number.isInteger(o[k])?'integer':'float',value:String(o[k])}:{type:'text',value:o[k]}))}}}}catch(e){return{type:'error',error:{message:e.message+x.stmt.sql.slice(0,90)}}}})})}
 const j=JSON.parse(b);if(mode=='flaky'&&++F%2){r.writeHead(429,{'content-type':'application/json'});return r.end('{"type":"ThrottleException"}')}if(q.url.endsWith('listFeeds'))return out(403,{reason:'AuthorizationFailed'});if(mode=='403')return out(403,{type:'AccessDeniedException',reason:'AssociateNotEligible'});
 if(q.url.endsWith('getItems'))return out(200,{itemsResult:{items:j.itemIds.filter(a=>store.has(a)).map(a=>item(store.get(a)))}});
 seen.push(j);assert(j.itemPage<=10&&j.itemCount<=10&&j.keywords);const k=P.PLAN.findIndex(p=>p.keywords==j.keywords&&p.node==j.browseNodeId);
 const l=[...store.values()].filter(x=>x.k===k&&(!j.minPrice||x.price>=j.minPrice/100)&&(!j.maxPrice||x.price<=j.maxPrice/100)&&(!j.minSavingPercent||x.price%2));
 out(200,{searchResult:{totalResultCount:l.length,items:l.slice((j.itemPage-1)*10,j.itemPage*10).map(item)}})
}).listen(8098,async()=>{const B='http://127.0.0.1:8098';Object.assign(process.env,{B:'60000',TURSO_DATABASE_URL:B,TURSO_AUTH_TOKEN:'x',AMZ_CREATORS_BASE:B,AMZ_CREATORS_TOKEN_URL:B+'/token',AMZ_CREATORS_ID:'i',AMZ_CREATORS_SECRET:'s'});
 db.exec('CREATE TABLE meta(k TEXT PRIMARY KEY,v TEXT)');const src=(await import('fs')).readFileSync('./api/amazon-api.js','utf8');
 const h=(await import('./api/amazon-api.js')).default;const go=async m=>(await h(new Request('http://x/?mode='+m,{headers:{authorization:'ok'}}))).json();const one=q=>db.prepare(q).get();
 const st=()=>JSON.parse(one("select v from meta where k='api_collector'").v);
 process.env.B='1500';let r,n=0;do{r=await go('run');n++;assert(r.ok,JSON.stringify(r))}while(st().laps<1&&n<60);
 const c=one('select count(*) n from api_catalog').n;console.log('runs',n,'requests',st().used,'catalog',c,'of',store.size,'=',(c/store.size*100).toFixed(1)+'%');
 console.log('banded searches',seen.filter(x=>x.minPrice).length,'hot',seen.filter(x=>x.minSavingPercent).length,'no-discount kept',one('select count(*) n from api_offer where discount_pct is null').n);
 console.log('phones split',JSON.stringify(db.prepare("select category,count(*) n from api_catalog where asin<'B0003' group by 1").all()));
 const s0=st();bump=1;db.exec("update api_offer set checked='2026-01-01T00:00:00Z'");console.log('live when stale:',one('select count(*) n from api_live').n);
 r=await go('run');console.log('price pass',r.prices,'history',one('select count(*) n from api_history where asin in (select asin from api_offer where prev_price is not null)').n,'live',JSON.stringify(one('select price,prev_price,low_price,rating from api_live where prev_price is not null limit 1')));
 console.log('doors',JSON.stringify((await go('access')).doors));mode='flaky';r=await go('run');console.log('429 then ok:',r.ok,r.catalog+r.prices>0);
 mode='403';r=await go('run');const s1=st();console.log('refused',r.err.reason,'wait h',Math.round((s1.wait-Date.now())/36e5),'catalog kept',one('select count(*) n from api_catalog').n>=c);const X=await import('./api/_amzextras.js');console.log('coupon',X.couponOf('وفر ١٠٪ بالكوبون'),X.couponOf('Save 15% with coupon'),X.promoText({promotions:[{label:{fragments:[{text:'أنت تدفع '},{money:{amount:4740}}]}}]}),X.eventOf('Black Friday Deal'));process.exit()});

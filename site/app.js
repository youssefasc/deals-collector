const SB='https://unwzvhdwxmlmknvgvrhp.supabase.co/rest/v1/';
const KEY='eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InVud3p2aGR3eG1sbWtudmd2cmhwIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTUwMjQ5MzUsImV4cCI6MjExMDYwMDkzNX0.g_500nSaAP5lF6N69ofsvozust1BpzbBU7kZXtooAyM';
const H={apikey:KEY,Authorization:'Bearer '+KEY};
const CATS=[['','🛍️','الكل'],['dairy','🥛','ألبان وبيض وجبن'],['meat','🍗','لحوم وفراخ وسمك'],['fresh','🥬','خضار وفاكهة'],['pantry','🍚','بقالة وزيوت ورز'],['bakery','🍞','مخبوزات وفطار'],['drinks','🥤','مشروبات وقهوة وشاي'],['snacks','🍫','سناكس وحلويات'],['frozen','🧊','مجمدات وآيس كريم'],['cleaning','🧽','منظفات ومستلزمات البيت'],['personal','🧴','عناية شخصية وتجميل'],['baby','🍼','أطفال'],['pets','🐾','حيوانات أليفة'],['other','📦','أخرى']];
const RAILS=[['mobiles','📱 موبايلات بخصم'],['laptops','💻 لابتوبات'],['tvs','📺 شاشات'],['appliances','🧺 أجهزة منزلية'],['audio','🎧 سماعات'],['gaming','🎮 جيمنج'],['grocery','🛒 سوبرماركت'],['beauty','💄 جمال وعناية'],['home','🏠 البيت والمطبخ'],['fashion','👟 موضة']];
const SORTS=[['new','الأحدث'],['score','الأكثر تميزاً'],['pct','الأعلى خصماً'],['drop','الأكبر انخفاضاً في السعر'],['low','أقل سعر مسجّل'],['cheap','السعر: من الأقل للأعلى'],['exp','السعر: من الأعلى للأقل']];
const TYPES=[['','كل العروض'],['fresh','🆕 وصل حالاً'],['drop','📉 نزل سعره'],['lowest','⭐ أقل سعر تاريخي'],['disc','🏷 عليه خصم']];
const SINCE=[[0,'أي وقت'],[1,'آخر ساعة'],[24,'آخر 24 ساعة'],[168,'آخر أسبوع']];
const PCTS=[[0,'أي خصم'],[20,'+20%'],[40,'+40%'],[60,'+60%'],[80,'+80%']];
const PAGE=30;
let BOT_URL='https://t.me/AmazonEGOffersBot';
let SITE={},HOME=null,CHECKED={};
const CMPON=true;   // مقارنة الأسعار شغالة للكل
let CMP=(CMPON&&ls_get('cmp_v1'))||{};
function ls_get(k){try{return JSON.parse(localStorage.getItem(k))}catch(e){return null}}
// باقي المتاجر بأسعارها على الكارت. الأسعار بتيجي أول ما الكارت يقرب من الشاشة، ولحد ما تيجي بيبان السطر المختصر
const GRP=new Map();   // id -> {t,rows}
function cmpLine(p){const e=CMP[p.id];if(!e)return '';const [n,mn,mst]=e,g=GRP.get(p.id);
  if(g&&g.rows){const vis=visibleStores().filter(x=>x[3]),o=g.rows.filter(x=>x.store!==p.store&&vis.some(a=>a[0]===x.store));
    if(o.length)return `<div class="oth">${o.map(x=>{const s=vis.find(a=>a[0]===x.store);return `<span class="${+x.price<+p.price-0.009?'lo':''}"><img src="${storeLogo(s[0],s[2],64)}" alt="${esc(s[1])}" title="${esc(s[1])}" width="18" height="18" loading="lazy">${fmt(x.price)} ج</span>`}).join('')}</div>`}
  return (+p.price)<=(+mn)+0.009||mst===p.store?`🏷️ أرخص سعر بين ${n==2?'متجرين':n+' متاجر'}`:`💡 أرخص في ${esc(storeName(mst))} بـ ${fmt(mn)} ج`}
const cmpIO=new IntersectionObserver(es=>es.forEach(async x=>{if(!x.isIntersecting)return;const d=x.target,id=d.dataset.i;cmpIO.unobserve(d);const g=GRP.get(id);
  if(!g||Date.now()-g.t>3e5){const job=(g&&g.job)||fetch('/api/cmp?id='+encodeURIComponent(id)).then(r=>r.ok?r.json():null).catch(()=>null);GRP.set(id,{t:Date.now(),rows:g&&g.rows,job});
    const v=await job;if(Array.isArray(v))GRP.set(id,{t:Date.now(),rows:v.filter(y=>y.in_stock&&+y.price>0&&Date.now()-new Date(y.last_seen)<6*864e5)})}
  else if(g.job)await g.job;
  const p=SEEN.get(id);if(p)d.innerHTML=cmpLine(p)}),{rootMargin:'500px'});
let cmpT=0;function cmpScan(){cmpT=0;document.querySelectorAll('.cmpl[data-i]:not([data-w])').forEach(d=>{if(CMP[d.dataset.i]){d.dataset.w=1;cmpIO.observe(d)}})}
new MutationObserver(()=>{if(!cmpT)cmpT=setTimeout(cmpScan,60)}).observe(document.getElementById('app'),{childList:true,subtree:true});
// الأرخص هو الأساسي: لو نفس المنتج أرخص في متجر تاني بنعرض الأرخص مكانه، ومن غير تكرار في نفس القايمة.
// ok = شرط القايمة (مثلا «نزل سعره»): لو الأرخص مش محققه مابنعرضش المنتج هناك بدل ما نقول معلومة غلط
function cheapTop(rows,ok,shown){shown=shown||new Set();const out=[];for(const p of rows||[]){const b=p.best||p;if(p.best&&ok&&!ok(b))continue;if(shown.has(b.id))continue;shown.add(b.id);out.push(b)}return out}
const okDisc=b=>b.discount_pct>0,okDrop=b=>b.drop_pct>0,okLow=b=>b.low_price&&+b.price<=+b.low_price&&+b.high_price>+b.price;
const okFeed=()=>{const t=st.type,c=st.pct;return b=>(t!=='drop'||okDrop(b))&&(t!=='lowest'||(okDrop(b)&&+b.price<=+b.low_price))&&(t!=='disc'||okDisc(b))&&(!c||b.discount_pct>=c)};
const pageSort=r=>st.sort==='cheap'?r.sort((a,b)=>a.price-b.price):st.sort==='exp'?r.sort((a,b)=>b.price-a.price):r;
async function loadCmp(){if(!CMPON)return;try{const [r]=await (await fetch('/api/cmp')).json();CMP=(r&&r.v)||{};localStorage.setItem('cmp_v1',JSON.stringify(CMP));
  document.querySelectorAll('.cmpl').forEach(d=>{const p=SEEN.get(d.dataset.i);d.innerHTML=p?cmpLine(p):''})}catch(e){}}
async function loadChecked(){try{const r=await (await fetch('/api/live?checked=1')).json();CHECKED={};(r||[]).forEach(x=>CHECKED[x.store]=x.at)}catch(e){}}
loadChecked();setInterval(loadChecked,60000);
const STORES=[['carrefour','كارفور','carrefouregypt.com',1],['talabat','طلبات مارت','talabat.com',1],['noon_minutes','نون مينتس','noon.com',1],['spinneys','سبينيس','spinneys-egypt.com',1],['hyperone','هايبر وان','hyperone.com.eg',1],['breadfast','بريد فاست','breadfast.com',1]];
const st={type:'',since:0,store:'',sort:'new',cat:'',pct:0,q:'',offset:0,seen:new Set(),first:true,done:false};
const SEEN=new Map(); // id -> row (for instant product page)
const $=id=>document.getElementById(id);
const fmt=n=>n==null?'':Number(n).toLocaleString('en-US',{maximumFractionDigits:0});
const ago=t=>{const s=(Date.now()-new Date(t))/1000;if(s<60)return'دلوقتي';if(s<3600)return'من '+Math.floor(s/60)+' د';if(s<86400)return'من '+Math.floor(s/3600)+' س';return'من '+Math.floor(s/86400)+' يوم'};
const thumb=u=>!u?u:/media-amazon\.com/.test(u)?u.replace(/\._[^/]*_\.(jpg|jpeg|png|webp)$/i,'.$1').replace(/\.(jpg|jpeg|png|webp)$/i,'._AC_UL320_.$1'):/^https?:\/\//.test(u)?'https://wsrv.nl/?trim=12&w=320&h=320&fit=contain&we&output=webp&q=80&url='+encodeURIComponent(u.replace(/^https?:\/\//,'')):u;
const big=u=>u&&/media-amazon\.com/.test(u)?u.replace(/\._[^/]*_\.(jpg|jpeg|png|webp)$/i,'.$1').replace(/\.(jpg|jpeg|png|webp)$/i,'._AC_SL800_.$1'):u;
const esc=s=>(s==null?'':String(s)).replace(/[&<>"]/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;'}[c]));
const ls={get(k){try{return JSON.parse(localStorage.getItem(k))}catch(e){return null}},set(k,v){try{localStorage.setItem(k,JSON.stringify(v))}catch(e){}}};
async function q(path){const r=await fetch(SB+path,{headers:H});if(!r.ok)throw new Error(r.status);return r.json()}
const HIDE_ST=['amazon','amazon_resale','amazon_now'];
function liveStores(){try{return visibleStores().filter(x=>x[3]).map(x=>x[0])}catch(e){return []}}
function noAmz(p){if(!/^(deals_feed|products)\?select=/.test(p)||/[?&]store=(eq|in)\./.test(p)||/[?&]id=eq\./.test(p))return p;const l=liveStores();return l.length?p+'&store=in.('+l.join(',')+')':p+'&store=not.in.('+HIDE_ST.join(',')+')'}
async function cdn(path,signal){path=noAmz(path);const r=await fetch('/api/feed?p='+encodeURIComponent(path),{signal});if(!r.ok)throw new Error(r.status);return r.json()}

/* ---------- stores ---------- */
function allStores(){const o=SITE.stores||{};const extra=Object.keys(o).filter(k=>!STORES.some(s=>s[0]===k)).map(k=>[k,o[k].name||k,o[k].domain||'',o[k].on?1:0]);return STORES.concat(extra)}
function storeLogo(k,dom,sz){const c=(SITE.stores||{})[k];return c&&c.logo?c.logo:`https://www.google.com/s2/favicons?domain=${dom}&sz=${sz||128}`}
function visibleStores(){const o=SITE.stores||{};return allStores().filter(x=>!HIDE_ST.includes(x[0])&&!(o[x[0]]&&o[x[0]].hidden)).map(x=>{const c=o[x[0]];return c?[x[0],c.name||x[1],x[2],c.on===undefined?x[3]:(c.on?1:0)]:x}).sort((a,b)=>b[3]-a[3])}
function storeName(k){const o=(SITE.stores||{})[k];return (o&&o.name)||(allStores().find(x=>x[0]===k)||[,'المتجر'])[1]}
const SCOL={breadfast:['#f6ecf6','#7a1f7a'],talabat:['#fff0e8','#c8460a'],carrefour:['#ebf1fb','#1f4fa8'],hyperone:['#eef1fb','#0d3aa9'],spinneys:['#ecf6ef','#2e7d4f'],noon_minutes:['#fffbe0','#8a7300']};
const scol=k=>SCOL[k]||['#f3f4f6','#4b5563'];
function storeTag(k){const s=allStores().find(x=>x[0]===k);return s?`<span class="store-name" style="background:${scol(k)[0]};color:${scol(k)[1]}"><img src="${storeLogo(k,s[2],32)}" alt="" loading="lazy" width="16" height="16">${esc(storeName(k))}</span>`:''}
function visibleCats(){const h=SITE.hidden_cats||[];return CATS.filter(c=>!h.includes(c[0]))}

/* ---------- الحجم من اسم المنتج (لو مش واضح مبنكتبش حاجة) ---------- */
const SZ_U={'كجم':['كجم'],'كيلوجرام':['كجم'],'كيلو جرام':['كجم'],'كيلو':['كجم'],'ك':['كجم'],'kilo':['كجم'],'kg':['كجم'],'kgs':['كجم'],'k':['كجم'],'جم':['جم'],'جرام':['جم'],'جرامات':['جم'],'غرام':['جم'],'غ':['جم'],'ج':['جم'],'g':['جم'],'gm':['جم'],'gms':['جم'],'gr':['جم'],'gram':['جم'],'grams':['جم'],'مل':['مل'],'ملي':['مل'],'مللي':['مل'],'ملل':['مل'],'ml':['مل'],'لتر':['لتر'],'ل':['لتر'],'l':['لتر'],'lt':['لتر'],'ltr':['لتر'],'liter':['لتر'],'litre':['لتر'],'liters':['لتر']};
const SZ_RE=new RegExp('(^|[^\\d.,/\\\\+a-z\\u0621-\\u064a])(\\d+(?:[.,]\\d+)?)\\s*-?\\s*('+Object.keys(SZ_U).sort((a,b)=>b.length-a.length).join('|')+')(?![\\da-z\\u0621-\\u064a])','g');
const SZ_ONE='(?:جم|جرام|مللي|ملي|مل|لتر|كجم|كيلو|gm|g|ml|l|kg)';
function sizeOf(t){t=String(t||'').toLowerCase().replace(/[٠-٩]/g,d=>'٠١٢٣٤٥٦٧٨٩'.indexOf(d)).replace(/٫/g,'.').replace(/[\u200e\u200f\u0640]/g,'');
  const all=[...t.matchAll(SZ_RE)].map(m=>[+m[2].replace(',','.'),SZ_U[m[3]][0]]).filter(x=>x[0]>0&&x[0]<10000);if(!all.length)return null;
  const base=([q,u])=>u==='كجم'||u==='لتر'?[q*1000,u==='كجم'?'جم':'مل']:[q,u];
  if(new Set(all.map(x=>base(x).join(''))).size>1||/\d\s*\+\s*\d/.test(t))return null;
  let [q,u]=base(all[0]);if(q<1||q>30000||/\b[48]k\b.*|\btv\b|uhd|شاشة/.test(t)&&/\d\s*k\b/.test(t))return null;
  const cm=/سم|cm|inch|بوصة|مخدة|فوطة|فوطه|منشفة|كيس|اكياس|أكياس/.test(t),m=cm?null:t.match(new RegExp('(?:^|[^\\d.])(\\d{1,2})\\s*[x×*]\\s*\\d+(?:[.,]\\d+)?\\s*'+SZ_ONE))||t.match(new RegExp('\\d\\s*'+SZ_ONE+'\\s*[x×*]\\s*(\\d{1,2})(?![\\d.])'));
  if(!cm&&/\d\s*[x×*]\s*1(?!\d)/.test(t))return null;const n=m&&+m[1]>1?+m[1]:1;
  const lb=q>=1000?+(q/1000).toFixed(2)+' '+(u==='جم'?'كجم':'لتر'):+q.toFixed(1)+' '+u;return {q,u,n,label:n>1?n+' × '+lb:lb}}

/* سعر الكيلو/اللتر: للحاجات اللي بتتوزن بس (مش أجهزة ولا شنط ولا علب) */
const UP_NO=/\d\s*(?:w|watt|وات|v|فولت)(?![a-z\u0621-\u064a])|washing machine|washer|dryer|inverter|chopper|كبة|مكواة|iron\b|ميكروويف|سخان|غلاي|خلاط|عجان|قلاي|شنط|حقيب|سلة|باسكت|ترمس|تيرمس|مج |كوب|علبة ثلاجة|علبه ثلاجه|طقم|حل[ةه] |طنجر|فرن|ثلاج|غسال|مكنس|كيس|أكياس|اكياس|مخد|فوط|منشف|لحاف|بطاني|سجاد|برفان|بارفان|عطر|سيروم|مكياج|روج|كونسيلر|ماسكارا|microwave|heater|kettle|blender|mixer|kitchen machine|fryer|oven|fridge|refrigerator|freezer|mini bar|minibar|backpack|\bbags?\b|\bbin\b|basket|container|thermos|flask|\bmug\b|\bcup\b|\bjug\b|\bpot\b|cooker|vacuum|pillow|towel|duvet|perfume|parfum|\bedp\b|\bedt\b|serum|mascara|concealer|lipstick/i;
function unitPrice(p){const z=sizeOf(p.title);if(!z||!(+p.price>0)||(z.u!=='جم'&&z.u!=='مل')||UP_NO.test(p.title))return '';const q=z.q*z.n,u=p.price/q*1000;if(q<50||z.q>=20000||u>3000||+p.price>2500)return '';
  return `<div class="unitp">${z.u==='جم'?'الكيلو':'اللتر'} بـ ${u>=20?fmt(u):+u.toFixed(1)} ج</div>`}

/* ---------- card ---------- */
function card(p,live){
  SEEN.set(p.id,p);
  const fresh=live&&!st.first&&!st.seen.has(p.id+p.price);if(live)st.seen.add(p.id+p.price);
  const lp=+p.list_price,pr=+p.price,prev=+p.prev_price;
  const was=lp>pr?lp:(p.drop_pct>0&&prev>pr?prev:0);
  const pct=p.discount_pct>0?p.discount_pct:(was?Math.round((1-pr/was)*100):0);
  const atLow=p.low_price&&pr<=+p.low_price&&p.drop_pct>0;
  const sc=p.score||0;
  return `<a class="card${fresh?' fresh':''}" style="--sc:${scol(p.store)[1]}" href="#/p/${encodeURIComponent(p.id)}">
  <div class="img">${p.image?`<img loading="lazy" decoding="async" src="${esc(thumb(p.image))}" alt="" onload="this.classList.add('ok')" data-o="${esc(p.image)}" onerror="if(this.dataset.o&&this.src!==this.dataset.o){this.src=this.dataset.o;this.dataset.o=''}else{this.outerHTML='<span class=noimg>📦</span>'}">`:'<span class="noimg">📦</span>'}
  ${pct>0?`<span class="off">-${pct}%</span>`:''}${p.fake_discount?'<span class="fakeb">⚠️ خصم مشكوك</span>':atLow?'<span class="lowb">⭐ أقل سعر</span>':''}${p.drop_pct>0?`<span class="dropb">↓ نزل ${p.drop_pct}%</span>`:''}${p.first_seen&&Date.now()-new Date(p.first_seen)<864e5?`<span class="newb">🆕 ${ago(p.first_seen)}</span>`:''}${(z=>z?`<span class="szb">${z.label}</span>`:'')(sizeOf(p.title))}</div>
  <div class="body"><div class="ctop">${storeTag(p.store)}</div><div class="title">${esc(p.title)}</div>
  <div class="price"><b>${fmt(pr)} <small>ج.م</small></b>${was?`<s>${fmt(was)}</s>`:''}</div>
  ${unitPrice(p)}
  ${was&&was-pr>=1&&!p.fake_discount?`<div class="save">وفّر ${fmt(was-pr)} جنيه</div>`:''}
  ${CMPON?`<div class="cmpl" data-i="${esc(p.id)}">${cmpLine(p)}</div>`:''}
  ${CHECKED[p.store]?`<div class="chk">✓ السعر متأكد منه ${ago(CHECKED[p.store])}</div>`:''}
  <div class="hotbar" title="قوة اللقطة ${sc}"><i style="width:${Math.max(4,sc)}%"></i></div>
  <div class="cfoot"><span title="آخر مرة السعر اتغير — الجامع بيتابع المنتج باستمرار">${Date.now()-new Date(p.last_change)<36e5?'🔥 السعر اتغير '+ago(p.last_change):'✅ نفس السعر من '+ago(p.last_change).replace(/^من /,'')}</span></div></div></a>`;
}
const skel=n=>Array.from({length:n},()=>'<div class="sk"></div>').join('');

const stale=k=>{const t=HOME&&HOME.lastseen&&HOME.lastseen[k];return t&&Date.now()-new Date(t)>6*3600e3?t:null};
/* ---------- home ---------- */
async function getHome(){
  const r=await fetch('/api/home');if(!r.ok)throw 0;const h=await r.json();if(!h||!h.hot)throw 0;
  HOME=h;if(h.config)Object.assign(SITE,h.config);
  try{const rows=await q('site_config?select=key,value');rows.forEach(r=>{SITE[r.key]=r.value;h.config=h.config||{};h.config[r.key]=r.value})}catch(e){}
  ls.set('home_v2',h);return h;
}
function home(){setNav('home');document.body.classList.remove('pp-open');clearInterval(timer);
  const app=$('app');const s=SITE;
  app.innerHTML=`<section class="statcard2" id="landStats"></section>
  <section class="storebox2" id="stores"><h2 class="h2s">المتاجر</h2><div class="stores2" id="storeGrid"></div></section>
  <section class="sec"><div class="sec-h"><h2>عروض سوبر ماركت متتفوتش</h2><a href="#/super">الكل</a></div><div id="smChips"></div><div class="rail" id="smRail">${skel(6)}</div></section>
  <section class="sec"><div class="sec-h"><div><h2>🔥 أفضل عروض النهارده</h2><p>أقوى اللقطات النهارده من كل متجر</p></div><a href="#/deals?type=disc">شوف الكل ←</a></div><div class="rail" id="bestRail">${skel(6)}</div></section>
  <section class="sec"><div class="sec-h"><div><h2>🏷️ أعلى الخصومات</h2><p>أكبر نسبة خصم دلوقتي من كل المتاجر</p></div><a href="#/deals?type=disc">شوف الكل ←</a></div><div class="rail" id="discRail">${skel(6)}</div></section>
  <section class="sec"><div class="sec-h"><div><h2>💸 أرخص المنتجات</h2><p>منتجات سعرها دلوقتي أقل سعر سجلناه ليها</p></div><a href="#/deals?type=lowest">شوف الكل ←</a></div><div class="rail" id="lowRail">${skel(6)}</div></section>
  <section class="sec" id="rankSec" hidden></section>
  <a class="tgban" href="https://t.me/offer_egypt" data-chan target="_blank" rel="noopener"><span>📢</span><div><b>انضم لقناة التليجرام — أهم حاجة!</b><small>أقوى اللقطات بتوصلك أول بأول قبل ما تخلص</small></div><i>انضم ←</i></a>
  <section class="sec"><div class="sec-h"><h2>إزاي بنشتغل؟</h2></div><div class="howc">
   <div><i>⏰</i><b>بنتابع على طول</b><span>بنقرا أسعار آلاف المنتجات من المتاجر المصرية كذا مرة في اليوم.</span></div>
   <div><i>🔎</i><b>بنكشف الخصم الوهمي</b><span>بنقارن سعر المنتج بتاريخه، ولو الخصم متضخم بنعلّم عليه.</span></div>
   <div><i>💸</i><b>إنت بتوفّر</b><span>تعرف إيه اللي نزل سعره دلوقتي وتشتري في الوقت الصح.</span></div>
  </div></section>
  <section class="hfoot"><div class="hf-b"><img src="logo.jpg" alt="" width="40" height="40"><b>عروض متتفوتش</b></div>
   <p>أسعار وعروض أهم المتاجر المصرية في مكان واحد، بتتحدث على طول عشان متدفعش أكتر من اللازم.</p>
   <h4>تصفّح</h4><a href="#/deals">عروض النهارده</a><a href="#/cats">كل الأقسام</a><a href="#/deals?type=drop">نزل سعره دلوقتي</a>
   <h4>المتاجر اللي بنتابعها</h4><div id="hfStores"></div>
   <small>الأسعار متاخدة من موقع أو تطبيق كل متجر، وممكن تختلف حسب الفرع أو تتغير خلال اليوم. عروض متتفوتش مش تابع لأي متجر. اتأكد دايماً من السعر قبل ما تدفع.</small>
  </section>
  `;
  applySite();
  $('hfStores').innerHTML=visibleStores().filter(x=>x[3]).map(([k,n])=>`<a href="#/deals?store=${k}">${esc(n)}</a>`).join('');
  $('storeGrid').onclick=e=>{const a=e.target.closest('.store');if(a&&a.dataset.soon){e.preventDefault();toast('متجر '+a.dataset.soon+' هيتضاف قريباً 🔜')}};
  const cached=HOME||ls.get('home_v2');if(cached)drawHome(cached);
  const fresh=()=>cdn(freshQuery(0,20).replace(/&store=[^&]*|&category=[^&]*|&discount_pct=[^&]*/g,'')).then(r=>{const el=$('freshRail');if(el&&r.length)el.innerHTML=cheapTop(r).map(p=>card(p)).join('')}).catch(()=>{});
  const secs=()=>fetch('/api/sections').then(r=>r.json()).then(([x])=>{const v=(x&&x.v)||{};const put=(id,rows,ok)=>{const e=$(id);rows=cheapTop(rows,ok);if(e&&rows.length)e.innerHTML=rows.map(p=>card(p.list_price||!p.high_price?p:{...p,list_price:p.high_price})).join('')};put('bestRail',v.best,okDisc);put('lowRail',v.lowest,okLow)}).catch(()=>{});
  const sm=()=>superRows().then(r=>{const e=$('smRail');if(!e)return;const c=$('smChips');if(c){c.outerHTML=superChips(r,'smChips');$('smChips').onclick=ev=>{const b=ev.target.closest('.chip');if(b){SUPER_ST=b.dataset.v;sm()}}}
    const f=superFilt(r);e.innerHTML=f.length?f.slice(0,24).map(p=>card(p)).join(''):'<div class="empty">مفيش عروض دلوقتي في المتجر ده</div>'}).catch(()=>{});
  const disc=()=>cdn('deals_feed?select=id,store,title,image,price,list_price,prev_price,discount_pct,drop_pct,low_price,score,fake_discount,last_change&image=not.is.null&fake_discount=is.false&discount_pct=gte.10&order=discount_pct.desc&limit=20').then(r=>{const e=$('discRail');if(e&&r.length)e.innerHTML=cheapTop(r,okDisc).sort((a,b)=>b.discount_pct-a.discount_pct).map(p=>card(p)).join('')}).catch(()=>{});
  const rank=()=>fetch('/api/cmp?rank=1').then(r=>r.json()).then(([x])=>{const e=$('rankSec'),v=x&&x.v;if(!e||!v||!v.rows||v.rows.length<2)return;const vis=visibleStores().filter(a=>a[3]).map(a=>a[0]);
    e.innerHTML=`<div class="sec-h"><div><h2>🏆 مين الأرخص؟</h2><p>كل متجر بيطلع الأرخص في كام % من المنتجات اللي بيبيعها هو ومتاجر تانية</p></div></div><div class="rank">${v.rows.filter(a=>vis.includes(a[0])).map(([k,pc,ov],i)=>{const s=allStores().find(a=>a[0]===k);return `<a href="#/deals?store=${k}"><i>${i+1}</i><img src="${storeLogo(k,s[2],64)}" alt="" width="26" height="26" loading="lazy"><b>${esc(storeName(k))}</b><small>أغلى من الأرخص بـ ${ov}% في المتوسط</small><em>${pc}%</em><u><s style="width:${pc}%;background:${scol(k)[1]}"></s></u></a>`}).join('')}</div><p class="ranknote">محسوبة على ${fmt(v.groups)} منتج متطابق بين المتاجر، وبتتحدث كل نص ساعة. لو متجرين بنفس السعر بيتحسبوا الاتنين.</p>`;e.hidden=false}).catch(()=>{});rank();
  const refresh=()=>{getHome().then(drawHome).catch(()=>{});secs();disc();sm()};refresh();
  timer=setInterval(()=>{if(!document.hidden)refresh()},30000);
  document.title='عروض متتفوتش — أفضل عروض المتاجر المصرية في مكان واحد';
}
function drawHome(h){
  {const el=$('freshRail');if(el&&h&&h.fresh&&h.fresh.length&&el.querySelector('.sk'))el.innerHTML=cheapTop(h.fresh).map(p=>card(p)).join('')}
  if(!$('storeGrid'))return;const c=h.counts||{},ac=h.all_counts||{};
  $('storeGrid').innerHTML=visibleStores().map(([k,n,dom,on])=>`<a class="store store2 ${on?'':'soon'}" style="background:${scol(k)[0]};color:${scol(k)[1]}" href="${on?'#/deals?store='+k:'#'}" data-soon="${on?'':esc(n)}"><span class="lg"><img src="${storeLogo(k,dom)}" alt="" loading="lazy" onerror="this.replaceWith(document.createTextNode('${esc(n[0])}'))"></span><b>${esc(n)}</b><small>${on?(c[k]?fmt(c[k])+' عرض':'مباشر'):'قريباً'}</small>${on&&stale(k)?`<em class="paused">⏸ ${ago(stale(k))}</em>`:''}</a>`).join('');
  const big=n=>n>=10000?(Math.round(n/1000))+'K':fmt(n);
  $('landStats').innerHTML=`<div><b class="hl">${fmt(h.total)}</b><span>عرض شغال</span></div><div><b>${big(h.all_total||h.total)}</b><span>منتج</span></div><div><b>${fmt(h.drops_24h)}</b><span>سعر نزل</span></div>`;
  const rail=(el,rows)=>{const e=$(el);if(e)e.innerHTML=rows.length?rows.map(p=>card(p)).join(''):'<div class="empty">لسه مفيش</div>'};
  rail('hotRail',cheapTop(h.hot,okDisc));rail('dropRail',cheapTop(h.drops,okDrop));
  
  applySite();
}

/* ---------- feed ---------- */
function freshQuery(off,limit){
  let q='products?select=id,store,title,image,price,list_price,prev_price,discount_pct,drop_pct,low_price,score,fake_discount,last_change,first_seen&hidden=is.false&in_stock=is.true&image=not.is.null';
  if(st.store)q+='&store=eq.'+st.store;else if(st.stores&&st.stores.length)q+='&store=in.('+st.stores.join(',')+')';
  if(st.cat)q+='&category=eq.'+st.cat;
  if(st.pct)q+='&discount_pct=gte.'+st.pct;
  return q+'&order=first_seen.desc&limit='+(limit||PAGE)+'&offset='+(off||0);
}
function buildQuery(off){
  if(st.type==='fresh'&&!st.q)return freshQuery(off);
  if(st.q){ // البحث بيدوّر في كل المنتجات، وكل كلمة لوحدها (مش الجملة لازقة)
    const words=st.q.replace(/[*,()%.]/g,' ').split(/\s+/).filter(w=>w.length>0).slice(0,6);
    let q='products?select=id,store,title,image,price,list_price,prev_price,discount_pct,drop_pct,low_price,score,fake_discount,last_change&hidden=is.false&in_stock=is.true';
    // كل كلمة بنبحث بيها بالعربي والإنجليزي (سامسونج = samsung)
    const SYN=[['samsung','سامسونج','سامسونغ'],['apple','ابل','أبل'],['iphone','ايفون','آيفون'],['ultra','الترا','ألترا'],['pro','برو'],['max','ماكس'],['plus','بلس'],['galaxy','جالاكسي','جالكسي','غالاكسي'],['xiaomi','شاومي'],['redmi','ريدمي'],['oppo','اوبو','أوبو'],['realme','ريلمي'],['honor','هونر','اونر'],['huawei','هواوي'],['infinix','انفينكس'],['tecno','تكنو'],['vivo','فيفو'],['nokia','نوكيا'],['lenovo','لينوفو'],['hp','اتش بي'],['dell','ديل'],['asus','اسوس','أسوس'],['acer','ايسر'],['sony','سوني'],['lg','ال جي'],['laptop','لابتوب'],['tablet','تابلت'],['airpods','ايربودز'],['watch','ساعة'],['tv','شاشة','تلفزيون'],['charger','شاحن'],['cable','كابل'],['case','جراب'],['headphones','سماعة'],['playstation','بلايستيشن'],['ps5','بلايستيشن 5'],['mobile','موبايل'],['phone','موبايل','هاتف']];
    const alts=w=>{const l=w.toLowerCase();const g=SYN.find(s=>s.includes(l));return g?g:[w]};
    const cond=w=>{const v=alts(w);return v.length===1?'title.ilike.*'+encodeURIComponent(v[0])+'*':'or('+v.map(x=>'title.ilike.*'+encodeURIComponent(x)+'*').join(',')+')'};
    q+='&and=('+words.map(cond).join(',')+')';
    if(st.store)q+='&store=eq.'+st.store;else if(st.stores&&st.stores.length)q+='&store=in.('+st.stores.join(',')+')';
    if(st.cat)q+='&category=eq.'+st.cat;
    if(st.type==='drop')q+='&drop_pct=gt.0';else if(st.type==='disc')q+='&discount_pct=gt.0';
    if(st.pct)q+='&discount_pct=gte.'+st.pct;
    const so={cheap:'price.asc',exp:'price.desc',new:'last_change.desc',drop:'drop_pct.desc.nullslast'}[st.sort]||'discount_pct.desc.nullslast,last_change.desc';
    return q+'&order='+so+'&limit='+PAGE+'&offset='+off;
  }
  if(st.all&&st.store){ // كل منتجات المتجر (مش العروض بس)
    let q='products?select=id,store,title,image,price,list_price,prev_price,discount_pct,drop_pct,low_price,score,fake_discount,last_change&store=eq.'+st.store+'&hidden=is.false&in_stock=is.true';
    if(st.cat)q+='&category=eq.'+st.cat;
    if(st.q)q+='&title=ilike.*'+encodeURIComponent(st.q.replace(/[*,()]/g,' '))+'*';
    const ao={cheap:'price.asc',exp:'price.desc',pct:'discount_pct.desc.nullslast,last_change.desc'}[st.sort]||'last_change.desc';
    return q+'&order='+ao+'&limit='+PAGE+'&offset='+off;
  }
  let p='deals_feed?select=id,store,title,image,price,list_price,prev_price,discount_pct,drop_pct,low_price,score,fake_discount,last_change';
  if(st.store)p+='&store=eq.'+st.store;
  else if(st.stores&&st.stores.length)p+='&store=in.('+st.stores.join(',')+')';
  const minD=SITE.min_discount!=null&&SITE.min_discount!==''?+SITE.min_discount:10;
  if(st.type==='drop')p+='&drop_pct=gt.0';
  else if(st.type==='disc')p+='&discount_pct=gt.0';
  else if(st.type==='lowest')p+='&drop_pct=gt.0&low_at=not.is.null';
  else if(!st.q&&minD>0&&!st.pct)p+=`&or=(discount_pct.gte.${minD},drop_pct.gt.0)`;
  if(st.since)p+='&last_change=gte.'+new Date(Math.floor((Date.now()-st.since*3600e3)/60000)*60000).toISOString();
  if(st.cat)p+='&category=eq.'+st.cat;
  if(st.pct)p+='&discount_pct=gte.'+st.pct;
  if(st.q)p+='&title=ilike.*'+encodeURIComponent(st.q.replace(/[*,()]/g,' '))+'*';
  const o={new:'last_change.desc',score:'score.desc.nullslast,last_change.desc',pct:'discount_pct.desc.nullslast',low:'low_at.desc.nullslast',cheap:'price.asc',exp:'price.desc',drop:'drop_pct.desc.nullslast,last_change.desc'}[st.sort]||'last_change.desc';
  if((st.sort==='drop'||st.sort==='low')&&!st.type)p+='&drop_pct=gt.0';
  return p+'&order='+o+'&limit='+PAGE+'&offset='+off;
}
let timer,feedCtl,io;
async function loadPage(reset){
  const g=$('grid');if(!g)return;
  if(reset){st.offset=0;st.done=false;st.shown=new Set();g.innerHTML=skel(12);}
  if(st.done)return;
  if(feedCtl&&reset)feedCtl.abort();const ctl=feedCtl=new AbortController();
  const off=st.offset;st.loading=true;$('sent').textContent='بنحمّل…';
  try{const rows=await cdn(buildQuery(off),ctl.signal);if(ctl!==feedCtl&&reset)return;
    if(off===0)g.innerHTML='';
    const vis=pageSort(cheapTop(rows,okFeed(),st.shown));
    g.insertAdjacentHTML('beforeend',vis.map(p=>card(p,1)).join(''));
    st.offset=off+rows.length;st.done=rows.length<PAGE;st.first=false;
    if(off===0&&rows.length<6&&st.store&&!st.all&&!st.q&&!st.type){st.all=true;st.autoAll=true;st.done=false;feedCtl=null;return loadPage(true);}
    if(off===0&&st.autoAll&&rows.length)g.insertAdjacentHTML('afterbegin','<div class="notice" style="grid-column:1/-1">المتجر ده مفيهوش عروض كتير دلوقتي، فبنعرضلك كل منتجاته بأسعارها الحالية 👇</div>');
    if(off===0&&!rows.length)g.innerHTML='<div class="empty">'+(st.q?'مفيش منتج بالاسم دا — جرّب كلمة أقصر':'مفيش عروض بالفلتر دا دلوقتي')+' 🤷‍♂️<br><br><button class="chip" onclick="location.hash=\'#/deals\'">امسح الفلاتر</button></div>';
    $('sent').textContent=st.done?(st.offset?'✅ ده كل اللي موجود':''):'';
  }catch(e){if(e.name!=='AbortError')$('sent').textContent='حصلت مشكلة — اسحب لتحت تاني'}
  finally{st.loading=false}
  // الصفحة كلها كانت مكررة (الأرخص معروض فوق) → بنكمّل على اللي بعدها
  const s=$('sent');if(!st.done&&st.offset>off&&s&&s.getBoundingClientRect().top<innerHeight+900)return loadPage(false);
}
async function liveTop(){ // refresh first page silently, prepend new items
  if(document.hidden||!$('grid')||st.loading)return;
  try{const rows=await cdn(buildQuery(0));const g=$('grid');
    const fresh=cheapTop(rows,okFeed()).filter(p=>!st.seen.has(p.id+p.price));if(!fresh.length||st.sort!=='new')return;
    fresh.forEach(p=>{st.shown&&st.shown.add(p.id);const old=g.querySelector(`a[href="#/p/${CSS.escape(encodeURIComponent(p.id))}"]`);if(old)old.remove()});
    g.insertAdjacentHTML('afterbegin',fresh.map(p=>card(p,1)).join(''));st.offset+=fresh.length;
  }catch(e){}
}
function tileView(){document.querySelectorAll('.tgrid').forEach(g=>{const t=g.querySelector('.tile.on');if(t)g.scrollLeft+=t.getBoundingClientRect().right-g.getBoundingClientRect().right+(g.clientWidth-t.offsetWidth)/2*(t===g.firstElementChild?0:1)})}
function activeFilters(){return (st.cat?1:0)+(st.pct?1:0)+(st.since?1:0)+((st.stores||[]).length?1:0)}
function feed(){setNav(st.type==='drop'?'drop':'deals');document.body.classList.remove('pp-open');clearInterval(timer);
  const app=$('app');const sn=st.store?storeName(st.store):'';const cn=st.cat?(CATS.find(c=>c[0]===st.cat)||[])[2]:'';
  const title=st.q?`نتايج «<span>${esc(st.q)}</span>»`:st.type==='fresh'?'🆕 <span>وصل حالاً</span> — أحدث المنتجات':st.type==='drop'?'📉 <span>نزل سعره</span> دلوقتي':sn?`عروض <span>${esc(sn)}</span>`:cn?`عروض <span>${esc(cn)}</span>`:'أحدث <span>العروض</span>';
  const cnt=st.store&&HOME&&HOME.counts?HOME.counts[st.store]:HOME&&HOME.total;const cntAll=st.store&&HOME&&HOME.all_counts?HOME.all_counts[st.store]:HOME&&HOME.all_total;
  app.innerHTML=`<div class="fhead"><h1>${title}</h1><p>${cntAll?fmt(cntAll)+' منتج بنتابعه · ':''}${cnt?fmt(cnt)+' منهم عليه عرض · ':''}بيتحدث لحظياً ⚡</p></div>
  <div class="bar"><div class="chips" id="typeChips"></div>
  <div class="row2"><label class="sortl"><span>ترتيب حسب</span><select id="sortSel">${SORTS.map(([v,t])=>`<option value="${v}" ${st.sort===v?'selected':''}>${t}</option>`).join('')}</select></label>
  <button class="chip flt" id="fltBtn">⚙️ فلترة${activeFilters()?`<b>${activeFilters()}</b>`:''}</button></div>
  <div class="ftl">المتجر</div><div class="tgrid" id="stTiles"><button class="tile ${st.store?'':'on'}" data-v=""><i class="all">🛒</i><b>كل المتاجر</b></button>${visibleStores().filter(x=>x[3]).map(([k,n,dom])=>`<button class="tile ${st.store===k?'on':''}" data-v="${k}"><img src="${storeLogo(k,dom,64)}" alt="" width="34" height="34" loading="lazy"><b>${esc(n)}</b></button>`).join('')}</div>
  <div class="ftl">القسم</div><div class="tgrid cats ${st.cat||st.catsOpen?'open':''}" id="ctTiles">${visibleCats().map(([v,i,t])=>`<button class="tile ${st.cat===v?'on':''}" data-v="${v}"><i>${i}</i><b>${v?t:'كل الأقسام'}</b></button>`).join('')}</div><button class="more" id="ctMore">${st.cat||st.catsOpen?'أقل ▴':'كل الأقسام ▾'}</button></div>
  ${st.store&&stale(st.store)?`<div class="notice">⏸ أسعار ${esc(sn)} متحدثة آخر مرة ${ago(stale(st.store))} — بنحدّثها على فترات، فاتأكد من السعر في المتجر قبل ما تشتري.</div>`:''}<section class="grid" id="grid"></section><div class="sentinel" id="sent"></div>`;
  $('typeChips').innerHTML=TYPES.map(([v,t])=>`<button class="chip ${st.type===v?'on':''}" data-v="${v}">${t}</button>`).join('');
  $('typeChips').onclick=e=>{const b=e.target.closest('.chip');if(!b)return;st.type=b.dataset.v;rerender()};
  $('sortSel').onchange=e=>{st.sort=e.target.value;syncUrl();loadPage(true)};
  $('fltBtn').onclick=openSheet;
  $('stTiles').onclick=e=>{const b=e.target.closest('.tile');if(!b)return;st.store=b.dataset.v;st.stores=[];rerender()};
  $('ctTiles').onclick=e=>{const b=e.target.closest('.tile');if(!b)return;st.cat=b.dataset.v;rerender()};
  $('ctMore').onclick=()=>{st.catsOpen=!$('ctTiles').classList.contains('open');$('ctTiles').classList.toggle('open',st.catsOpen);$('ctMore').textContent=st.catsOpen?'أقل ▴':'كل الأقسام ▾'};
  tileView();syncUrl();st.first=true;st.seen.clear();loadPage(true);
  if(io)io.disconnect();io=new IntersectionObserver(es=>{if(es[0].isIntersecting&&!st.loading&&!st.done&&st.offset)loadPage(false)},{rootMargin:'900px'});io.observe($('sent'));
  timer=setInterval(liveTop,15000);
}
/* نكتب الفلتر والترتيب في اللينك عشان لما ترجع من صفحة منتج يفضلوا زي ما هما */
function syncUrl(){if(!location.hash.startsWith('#/deals'))return;const p=new URLSearchParams();for(const k of ['q','store','cat','type','sort','pct','since'])if(st[k])p.set(k,st[k]);if((st.stores||[]).length)p.set('stores',st.stores.join(','));const h='#/deals'+(p.toString()?'?'+p:'');if(location.hash!==h)history.replaceState(null,'',h)}
function rerender(){st.all=false;st.autoAll=false;const y=scrollY;feed();scrollTo(0,Math.min(y,140))}
function openSheet(){
  let bg=$('sheetBg');if(!bg){document.body.insertAdjacentHTML('beforeend','<div class="sheet-bg" id="sheetBg"></div><div class="sheet" id="sheet"></div>');bg=$('sheetBg')}
  const sh=$('sheet');const tmp={cat:st.cat,pct:st.pct,since:st.since,stores:[...(st.stores||[])]};
  const draw=()=>{sh.innerHTML=`${st.store?'':`<h3>المتاجر <small class="mute">(اختار متجر أو أكتر — من غير اختيار = كل المتاجر)</small></h3><div class="chips" data-k="stores">${visibleStores().filter(x=>x[3]).map(([k,n])=>`<button class="chip ${tmp.stores.includes(k)?'on':''}" data-v="${k}">${esc(n)}</button>`).join('')}</div>`}<h3>القسم</h3><div class="chips" data-k="cat">${visibleCats().map(([v,i,t])=>`<button class="chip ${tmp.cat===v?'on':''}" data-v="${v}">${i} ${t}</button>`).join('')}</div>
  <h3>نسبة الخصم</h3><div class="chips" data-k="pct">${PCTS.map(([v,t])=>`<button class="chip ${tmp.pct==v?'on':''}" data-v="${v}">${t}</button>`).join('')}</div>
  <h3>اتحدث في</h3><div class="chips" data-k="since">${SINCE.map(([v,t])=>`<button class="chip ${tmp.since==v?'on':''}" data-v="${v}">${t}</button>`).join('')}</div>
  <button class="go" id="goF">عرض النتايج</button>`};
  draw();sh.onclick=e=>{const b=e.target.closest('.chip');if(b){const k=b.parentElement.dataset.k;if(k==='stores'){const v=b.dataset.v;tmp.stores=tmp.stores.includes(v)?tmp.stores.filter(x=>x!==v):[...tmp.stores,v]}else tmp[k]=k==='cat'?b.dataset.v:+b.dataset.v;draw()}if(e.target.id==='goF'){Object.assign(st,tmp);close();rerender()}};
  const close=()=>{bg.classList.remove('on');sh.classList.remove('on')};bg.onclick=close;
  requestAnimationFrame(()=>{bg.classList.add('on');sh.classList.add('on')});
}

/* ---------- product ---------- */
function verdict(p){
  const pr=+p.price,low=+p.low_price,hi=+p.high_price;
  if(p.fake_discount)return['v-bad','⚠️ الخصم دا مشكوك فيه — السعر كان أقل من كدا قبل كدا.'];
  if(low&&pr<=low&&hi>pr)return['v-good','✅ دا أقل سعر سجلناه للمنتج — لقطة حقيقية.'];
  if(low&&pr<=low*1.05)return['v-good','✅ السعر قريب جداً من أقل سعر سجلناه.'];
  return['v-ok','ℹ️ سعر عادي — ممكن يستاهل تستنى نزول.'];
}
function chart(cv,pts){
  const dpr=devicePixelRatio||1,w=cv.clientWidth,h=cv.clientHeight;cv.width=w*dpr;cv.height=h*dpr;const c=cv.getContext('2d');c.scale(dpr,dpr);
  if(pts.length<2){c.fillStyle='#6b7280';c.font='600 13px Cairo';c.textAlign='center';c.fillText('لسه بنجمع تاريخ السعر للمنتج دا',w/2,h/2+4);return}
  const xs=pts.map(p=>+new Date(p.at)),ys=pts.map(p=>+p.price);const x0=Math.min(...xs),x1=Math.max(...xs,Date.now()),y0=Math.min(...ys)*.97,y1=Math.max(...ys)*1.03;
  const X=t=>16+(w-32)*(t-x0)/((x1-x0)||1),Y=v=>h-24-(h-44)*(v-y0)/((y1-y0)||1);
  const path=()=>{c.beginPath();pts.forEach((p,i)=>{const x=X(+new Date(p.at)),y=Y(+p.price);if(i){c.lineTo(x,Y(+pts[i-1].price));c.lineTo(x,y)}else c.moveTo(x,y)});c.lineTo(w-16,Y(ys[ys.length-1]))};
  path();c.lineTo(w-16,h-20);c.lineTo(X(xs[0]),h-20);c.closePath();const g=c.createLinearGradient(0,0,0,h);g.addColorStop(0,'#ff5a1f33');g.addColorStop(1,'#ff5a1f00');c.fillStyle=g;c.fill();
  path();c.strokeStyle='#ff5a1f';c.lineWidth=2.5;c.stroke();
  c.fillStyle='#6b7280';c.font='600 11px Cairo';c.textAlign='left';c.fillText(fmt(Math.max(...ys))+' ج',8,14);c.fillText(fmt(Math.min(...ys))+' ج',8,h-6);
}
function ppHTML(p,full){
  const lp=+p.list_price,pr=+p.price;const [cls,txt]=full?(full.hist<2&&!p.fake_discount?['v-ok','🆕 لسه بادئين نتابع سعر المنتج دا — هنقولك أول ما يتغير.']:verdict(p)):['v-ok','… بنحلل السعر'];
  return `<a class="back" href="javascript:history.length>1?history.back():location.hash='#/deals'">→ رجوع</a><div class="pp"><div class="pimg"><img src="${esc(big(p.image))}" alt="">${p.discount_pct>0?`<span class="off">-${p.discount_pct}%</span>`:''}</div><div>
  ${storeTag(p.store)}<h1>${esc(p.title)}</h1>
  <div class="price"><b>${fmt(pr)} <small>ج.م</small></b>${lp>pr?`<s>${fmt(lp)}</s> <span class="save">وفّر ${fmt(lp-pr)} ج</span>`:''}</div>
  <div class="verdict ${cls}">${txt}</div>${stale(p.store)?`<div class="notice">⏸ السعر ده من آخر تحديث لينا ${ago(stale(p.store))} — اتأكد منه في ${esc(storeName(p.store))}.</div>`:''}
  <div class="kv"><div><small>أقل سعر</small><b>${fmt(p.low_price)||'—'}</b></div><div><small>أعلى سعر</small><b>${fmt(p.high_price)||'—'}</b></div><div><small>قوة اللقطة</small><b>${p.score||0}</b></div></div>
  <h3 class="hist-h">📈 تاريخ السعر</h3><canvas id="cv"></canvas>
  ${/^amazon/.test(p.store)?`<a class="btn trackbtn" href="${BOT_URL}?start=t_${esc(p.pid||String(p.id).split(':')[1])}" target="_blank" rel="noopener">🔔 تابع سعر المنتج ده على البوت — ونبهك أول ما ينزل</a>`:''}
  ${full?`<p class="since">آخر تغيير في السعر ${ago(p.last_change)} · بنتابعه ${ago(p.first_seen)}</p>`:''}
  <div class="buybar"><a class="btn buy" id="buyBtn" href="${p.url?esc(affLink(p.url)):'#'}" data-ready="${p.url?1:0}" target="_blank" rel="noopener sponsored">🛒 اشتري من ${esc(storeName(p.store))} <small>${fmt(pr)} ج</small></a><button class="btn share" id="share">🔗 مشاركة</button></div></div></div>
  <section class="sec" id="simSec" hidden><div class="sec-h"><h2>عروض شبهه</h2></div><div class="rail" id="simRail"></div></section>`;
}
async function product(id){
  setNav('');clearInterval(timer);document.body.classList.add('pp-open');const app=$('app');scrollTo(0,0);
  const pre=SEEN.get(id);app.innerHTML=pre?ppHTML(pre,null):'<div class="sk" style="height:520px;margin-top:20px"></div>';
  if(pre)chart($('cv'),[]);
  let p,hist=[];
  const src=id.startsWith('amazon:')?cdn:q; // أمازون الأساسي متخزن في قاعدة تانية، فبيتقرا من خلال الموقع
  try{[[p],hist]=await Promise.all([src('products?id=eq.'+encodeURIComponent(id)+'&select=*'),src('price_history?product_id=eq.'+encodeURIComponent(id)+'&select=price,at&order=at.asc&limit=500')])}catch(e){}
  if(!location.hash.includes(encodeURIComponent(id))&&!location.hash.includes(id))return;
  if(!p){app.innerHTML='<div class="empty">المنتج مش موجود أو اتشال 🤷‍♂️<br><br><a class="chip" href="#/deals">شوف العروض</a></div>';return}
  app.innerHTML=ppHTML(p,{hist:hist.length});$('cv').classList.toggle('small',hist.length<2);chart($('cv'),hist);
  document.title=p.title+' — عروض متتفوتش';
  {const row=SEEN.get(id)||{id:p.id,store:p.store,title:p.title,image:p.image,price:p.price,list_price:p.list_price,discount_pct:p.discount_pct,drop_pct:p.drop_pct,score:p.score,last_change:p.last_change};const rv=(ls.get('rv')||[]).filter(x=>x.id!==id);rv.unshift(row);ls.set('rv',rv.slice(0,15))}
  const bb=$('buyBtn');if(bb)bb.onclick=e=>{e.preventDefault();if(bb.dataset.ready!=='1')return;const w=window.open(bb.href,'_blank');if(w){try{w.opener=null}catch(_){}}else location.href=bb.href};
  if(p.store==='breadfast')liveCheck(p);
  if(CMPON)cmpBox(p);
  $('share').onclick=()=>{const u=location.href;navigator.share?navigator.share({title:p.title,url:u}).catch(()=>{}):navigator.clipboard.writeText(u).then(()=>toast('اتنسخ اللينك ✅'))};
  if(p.category)cdn(`deals_feed?select=id,store,title,image,price,list_price,prev_price,discount_pct,drop_pct,low_price,score,fake_discount,last_change&category=eq.${p.category}&discount_pct=gte.15&order=score.desc.nullslast&limit=12`).then(r=>{r=cheapTop(r,okDisc).filter(x=>x.id!==p.id);if(r.length&&$('simRail')){$('simSec').hidden=false;$('simRail').innerHTML=r.map(x=>card(x)).join('')}}).catch(()=>{});
}

/* ---------- مقارنة الأسعار في صفحة المنتج ---------- */
async function cmpBox(p){let g=[];try{g=await (await fetch('/api/cmp?id='+encodeURIComponent(p.id))).json()}catch(e){}
  const pe=document.querySelector('.pp .price');if(!pe||!Array.isArray(g))return;
  g=g.filter(x=>+x.price>0);if(g.length<2||!g.some(x=>x.store!==p.store))return;
  // متوفر = متاح في المتجر واتشاف في آخر ٦ أيام؛ غير كده بيظهر «غير متوفر» جنب المتجر
  const av=x=>x.in_stock&&Date.now()-new Date(x.last_seen)<6*864e5;
  g.sort((a,b)=>(av(b)-av(a))||(a.price-b.price));const A=g.filter(av),mn=A.length?+A[0].price:0;
  const d=document.createElement('div');d.className='cmpbox';
  d.innerHTML=`<div class="cmph">نفس المنتج في ${g.length==2?'متجرين':g.length+' متاجر'}</div>`+g.map(x=>`<a class="cmpr${x.id===p.id?' me':''}${av(x)?'':' na'}" href="#/p/${encodeURIComponent(x.id)}">${storeTag(x.store)}${av(x)?`<b>${fmt(+x.price)} <small>ج</small></b>${A.length>1&&+x.price<=mn+0.009?'<span class="cmpbest">الأرخص</span>':(A.length>1?`<span class="cmpdiff">+${fmt(x.price-mn)} ج</span>`:'')}`:'<b class="cmpna">غير متوفر</b>'}<em>${x.id===p.id?'إنت هنا':'اتحدّث '+ago(CHECKED[x.store]&&new Date(CHECKED[x.store])>new Date(x.last_seen)?CHECKED[x.store]:x.last_seen)}</em></a>`).join('')+
    (g.some(x=>x.store==='talabat')?'<div class="cmpn">أسعار طلبات ممكن تختلف شوية حسب منطقتك</div>':'');
  pe.after(d);
  // لو صورة المنتج في متجره ضعيفة (صغيرة/مش واضحة)، بنعرض صورة نفس المنتج من متجر تاني صورته أوضح
  const im=document.querySelector('.pp .pimg img'),alt=g.filter(x=>x.id!==p.id&&x.image).sort((a,b)=>['hyperone','talabat','spinneys','carrefour','breadfast'].indexOf(a.store)-['hyperone','talabat','spinneys','carrefour','breadfast'].indexOf(b.store));
  // صور هايبر وان صور منتج نضيفة (خلفية بيضا والمنتج كامل) — بنفضّلها لو متاحة
  const ho=p.store!=='hyperone'&&alt.find(x=>x.store==='hyperone');
  const fix=()=>{if(!im||!alt.length)return;if(ho||(im.naturalWidth&&im.naturalWidth<360)){const t=new Image();t.onload=()=>{if(ho||t.naturalWidth>im.naturalWidth)im.src=t.src};t.src=(ho||alt[0]).image}};
  if(im){if(im.complete)fix();else im.addEventListener('load',fix,{once:true})}}

/* ---------- misc ---------- */
// التأكد من السعر لحظة فتح المنتج (بريد فاست): لو اتغير بنوريك السعر الجديد على طول
async function liveCheck(p){const pe=document.querySelector('.pp .price');if(!pe)return;
  const n=document.createElement('div');n.className='livechk';n.textContent='⏳ بنتأكد من السعر دلوقتي على '+storeName(p.store)+'…';pe.after(n);
  let r;try{r=await (await fetch('/api/live?id='+encodeURIComponent(p.id))).json()}catch(e){}
  if(!document.body.contains(n))return;
  if(!r||!r.ok){if(CHECKED[p.store]){n.className='livechk ok';n.textContent='✅ السعر متأكد منه على '+storeName(p.store)+' '+ago(CHECKED[p.store])}else n.remove();return}
  if(!r.found||!r.in_stock){n.className='livechk bad';n.textContent='⚠️ المنتج ده مش متوفر دلوقتي على '+storeName(p.store);return}
  if(Math.abs(r.price-(+p.price))<0.01&&!!r.list===(+p.list_price>+p.price)){n.className='livechk ok';n.textContent='✅ اتأكدنا من السعر دلوقتي على '+storeName(p.store);return}
  pe.innerHTML=`<b>${fmt(r.price)} <small>ج.م</small></b>${r.list?`<s>${fmt(r.list)}</s> <span class="save">وفّر ${fmt(r.list-r.price)} ج</span>`:''}`;
  const sm=document.querySelector('#buyBtn small');if(sm)sm.textContent=fmt(r.price)+' ج';
  n.className='livechk bad';n.textContent=`⚠️ السعر اتغير على ${storeName(p.store)}: بقى ${fmt(r.price)} ج`+(r.list?'':' (العرض خلص)');}
function toast(t){document.querySelectorAll('.toast').forEach(x=>x.remove());const d=document.createElement('div');d.className='toast';d.textContent=t;document.body.append(d);setTimeout(()=>d.remove(),2500)}
const AFF_TAG='3rodmattfwt4-21';
function affLink(u){try{const x=new URL(u);if(/(^|\.)amazon\.eg$/.test(x.hostname)){x.searchParams.set('tag',SITE.aff_tag||AFF_TAG);return x.toString()}}catch(e){}return u}
function applySite(){
  const s=SITE;if(s.bot_url)BOT_URL=s.bot_url;
  document.querySelectorAll('.botLink,#botTop').forEach(a=>a.href=BOT_URL);
  if(s.channel_url)document.querySelectorAll('[data-chan]').forEach(a=>a.href=s.channel_url);
  const an=$('annc');const A=s.announcement;
  if(A&&A.on&&A.text){an.hidden=false;an.innerHTML=A.link?`<a href="${esc(affLink(A.link))}" target="_blank" rel="noopener">${esc(A.text)}</a>`:esc(A.text);if(A.color)an.style.background=A.color}else an.hidden=true;
  if(s.colors){const r=document.documentElement.style;if(s.colors.brand)r.setProperty('--brand',s.colors.brand);if(s.colors.brand2)r.setProperty('--brand2',s.colors.brand2)}
}
function setNav(r){document.body.classList.toggle('is-home',r==='home');document.querySelectorAll('#bnav a').forEach(a=>a.classList.toggle('on',a.dataset.r===r))}
$('topSearch').onsubmit=e=>{e.preventDefault();const v=$('topQ').value.trim();$('topQ').blur();go({q:v,store:'',cat:'',type:''})};
document.addEventListener('click',e=>{if(e.target.closest('#searchBtn')){e.preventDefault();scrollTo({top:0,behavior:'smooth'});setTimeout(()=>$('topQ').focus(),250)}});
function go(o){const p=new URLSearchParams();for(const k of ['q','store','cat','type','sort'])if(o[k])p.set(k,o[k]);const h='#/deals'+(p.toString()?'?'+p:'');if(location.hash===h)route();else location.hash=h}
const COLS=[['top100','🏆 أفضل 100 عرض','أقوى العروض دلوقتي حسب قوة اللقطة'],['save','💰 أكبر توفير بالجنيه','الفرق الأكبر بين السعر قبل وبعد'],['pct','٪ أعلى نسبة خصم','خصومات 30% وأكتر على منتجات حقيقية'],['bundles','🎁 اشتري واحصل / باكدجات','عروض الهدية والقطعتين والباكدجات'],['lowest','⭐ أقل سعر في تاريخه','السعر دلوقتي هو الأقل من ساعة ما بدأنا نتابعه'],['drops','📉 نزل سعره فعلاً','سعره نزل عن آخر سعر سجلناه في آخر أسبوع'],['stockup','📦 يستاهل التخزين','منظفات وبقالة وحفاضات ومناديل بخصم 15% وأكتر'],['inflated','⚠️ خصم مشكوك فيه','السعر كان أقل قبل كده — الخصم متضخم، خلي بالك']];
let COLD=null;
async function collections(){setNav('cols');clearInterval(timer);document.body.classList.remove('pp-open');const app=$('app');
  const cur=(location.hash.split('?k=')[1])||'top100';const meta=COLS.find(c=>c[0]===cur)||COLS[0];
  app.innerHTML=`<div class="fhead"><h1>🔥 <span>عروض نوفمبر</span></h1><p>مجموعات بتتحدث تلقائياً كل نص ساعة من كل المتاجر</p></div><div class="bar"><div class="chips">${COLS.map(([k,t])=>`<a class="chip ${k===meta[0]?'on':''}" href="#/collections?k=${k}">${t}</a>`).join('')}</div></div><p class="sub">${meta[2]}</p><section class="grid" id="grid">${skel(12)}</section>`;
  try{if(!COLD){const r=await fetch('/api/collections');COLD=await r.json()}}catch(e){}
  const rows=(COLD&&COLD[meta[0]])||[];$('grid').innerHTML=rows.length?rows.map(p=>card(p)).join(''):'<div class="empty">مفيش عروض في المجموعة دي دلوقتي</div>';
  document.title=meta[1]+' — عروض متتفوتش';scrollTo(0,0)}
function catsPage(){setNav('cats');clearInterval(timer);document.body.classList.remove('pp-open');
  $('app').innerHTML=`<div class="fhead"><h1>🗂 <span>الأقسام</span></h1><p>اختار القسم اللي يهمك</p></div><div class="catgrid">${visibleCats().slice(1).map(([k,i,n])=>`<a href="#/deals?cat=${k}"><i>${i}</i><b>${n}</b></a>`).join('')}</div>`;
  document.title='الأقسام — عروض متتفوتش';scrollTo(0,0)}
let SUPER=null,SUPER_ST='',SUPER_SORT='pct';
const SUPER_SORTS=SORTS;   // نفس ترتيب كل صفحات الموقع
function superTiles(rows,id){const ks=[...new Set(rows.map(p=>p.store))];const o=visibleStores().filter(x=>ks.includes(x[0]));
  return `<div class="tgrid" id="${id}"><button class="tile ${SUPER_ST?'':'on'}" data-v=""><i class="all">🛒</i><b>كل المتاجر</b></button>${o.map(([k,n,dom])=>`<button class="tile ${SUPER_ST===k?'on':''}" data-v="${k}"><img src="${storeLogo(k,dom,64)}" alt="" width="34" height="34" loading="lazy"><b>${esc(n)}</b></button>`).join('')}</div>`}
function superChips(rows,id){const ks=[...new Set(rows.map(p=>p.store))];const o=visibleStores().filter(x=>ks.includes(x[0]));
  return `<div class="chips" id="${id}"><button class="chip ${SUPER_ST?'':'on'}" data-v="">الكل</button>${o.map(([k,n])=>`<button class="chip ${SUPER_ST===k?'on':''}" data-v="${k}">${esc(n)}</button>`).join('')}</div>`}
const superFilt=r=>{r=SUPER_ST?r.filter(p=>p.store===SUPER_ST):cheapTop(r);const sv=p=>(+p.list_price||0)-(+p.price||0);
  const T=x=>new Date(x.last_change||0).getTime(),atLow=x=>x.low_price&&+x.price<=+x.low_price?1:0;
  const by={new:(a,b)=>T(b)-T(a),score:(a,b)=>(b.score||0)-(a.score||0),drop:(a,b)=>(b.drop_pct||0)-(a.drop_pct||0),
    low:(a,b)=>atLow(b)-atLow(a)||(b.discount_pct||0)-(a.discount_pct||0),cheap:(a,b)=>a.price-b.price,exp:(a,b)=>b.price-a.price,save:(a,b)=>sv(b)-sv(a)};
  return r.sort(by[SUPER_SORT]||((a,b)=>(b.discount_pct||0)-(a.discount_pct||0)))};
async function superRows(){const r=await fetch('/api/super');const j=await r.json();SUPER=((j&&j[0]&&j[0].v)||[]);return SUPER}
async function superPage(){setNav('deals');clearInterval(timer);document.title='عروض سوبر ماركت متتفوتش';
  const app=$('app');app.innerHTML=`<div class="fhead"><h1>🛒 <span>عروض سوبر ماركت متتفوتش</span></h1><p>الألبان والجبن والبيض، الزيوت والسمن، الرز، السكر، الملح، الدقيق، الشاي، المكرونة، جهينة، المراعي، مكرونة الملكة، مولفيكس — من كل المتاجر</p></div><div class="bar"><div class="row2"><label class="sortl"><span>ترتيب حسب</span><select id="spSort">${SUPER_SORTS.map(([v,t])=>`<option value="${v}" ${SUPER_SORT===v?'selected':''}>${t}</option>`).join('')}</select></label></div><div class="ftl">المتجر</div><div id="spChips"></div></div><section class="grid" id="grid">${skel(12)}</section>`;scrollTo(0,0);
  const paint=r=>{const g=$('grid');if(!g||!location.hash.startsWith('#/super'))return;const c=$('spChips');if(c){c.outerHTML=superTiles(r,'spChips');$('spChips').onclick=ev=>{const b=ev.target.closest('.tile');if(b){SUPER_ST=b.dataset.v;paint(SUPER||[])}}}
    const f=superFilt(r);g.innerHTML=f.length?f.map(p=>card(p)).join(''):'<div class="empty">مفيش عروض دلوقتي في المتجر ده</div>'};
  const draw=()=>superRows().then(paint).catch(()=>{});
  $('spSort').onchange=e=>{SUPER_SORT=e.target.value;paint(SUPER||[])};timer=setInterval(()=>{if(!document.hidden)draw()},30000);
  try{paint(SUPER||await superRows())}catch(e){$('grid').innerHTML='<div class="empty">حصلت مشكلة، جرب تاني</div>'}}
function route(){const hsh=location.hash;
  if(SITE.maintenance&&SITE.maintenance.on){$('app').innerHTML=`<div class="empty" style="padding:80px 16px;font-size:18px">🛠 ${esc(SITE.maintenance.text||'الموقع تحت الصيانة — راجعين قريب جداً')}</div>`;return}
  if(hsh.startsWith('#/coupons')){location.hash='#/';return}
  if(hsh.startsWith('#/cats'))return catsPage();
  if(hsh.startsWith('#/super'))return superPage();
  if(hsh.startsWith('#/collections'))return collections();
  const m=hsh.match(/^#\/p\/(.+)/);if(m)return product(decodeURIComponent(m[1]));
  if(hsh==='#stores'){if(!$('storeGrid'))home();setNav('stores');setTimeout(()=>$('stores').scrollIntoView({behavior:'smooth',block:'start'}),30);return}
  if(hsh.startsWith('#/deals')){const p=new URLSearchParams(hsh.split('?')[1]||'');
    Object.assign(st,{stores:(p.get('stores')||'').split(',').filter(Boolean),store:p.get('store')||'',type:p.get('type')||'',cat:p.get('cat')||'',q:p.get('q')||'',pct:+p.get('pct')||0,since:+p.get('since')||0,all:false,autoAll:false,sort:p.get('sort')||SITE.default_sort||'new'});
    $('topQ').value=st.q;feed();document.title=(st.q||'العروض')+' — عروض متتفوتش';scrollTo(0,0);return}
  home()}
addEventListener('hashchange',route);
function clock(){const d=new Date();let h=d.getHours();const ap=h<12?'ص':'م';h=h%12||12;const p=n=>String(n).padStart(2,'0');$('liveText').textContent='مباشر · '+h+':'+p(d.getMinutes())+':'+p(d.getSeconds())+' '+ap}
clock();setInterval(clock,1000);
/* boot: paint instantly from cache, then refresh */
(async()=>{const c=ls.get('home_v2');if(c&&c.config){Object.assign(SITE,c.config);HOME=c}
  applySite();
  if(!c){try{await Promise.race([getHome(),new Promise((_,rj)=>setTimeout(rj,3000))])}catch(e){}}
  applySite();route();loadCmp();
  if(c)getHome().then(()=>applySite()).catch(()=>{});
})();

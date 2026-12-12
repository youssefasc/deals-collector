// بيسحب منتجات أمازون من الصندوق المؤقت في Supabase ويحطها في Turso (كل دقيقة، Supabase بينادي اللينك ده).
// مفيهوش أي سر: أي حد ينادي اللينك كل اللي بيحصل إن الصندوق بيتفضّى بدري.
import { SB, KEY } from './_sb.js';
import { tursoReady, ensure, run, write, one } from './_turso.js';
export const config = { runtime: 'edge' };

const J = (o, s = 200) => new Response(JSON.stringify(o), { status: s, headers: { 'content-type': 'application/json', 'cache-control': 'no-store' } });
async function rpc(fn, body) {
  const r = await fetch(SB + 'rpc/' + fn, { method: 'POST', body: JSON.stringify(body),
    headers: { apikey: KEY, Authorization: 'Bearer ' + KEY, 'Content-Type': 'application/json' } });
  if (!r.ok) throw new Error(fn + ' ' + r.status + ' ' + (await r.text()).slice(0, 150));
  return r.json();
}

// الكتب ممنوعة نهائياً (نفس قاعدة Supabase)
const BOOK = /\bpaperback\b|\bhardcover\b|kindle edition|\bisbn\b|student.?s? book|\bworkbook\b|activity book|graphic novel|\bnovel\b|^\s*كتاب\s|^\s*رواية|^\s*الرواية|رواية|للنشر|ترجمات|سلسلة روايات|من ديوان|مجموعة قصصية|قصص الأطفال|قصص اطفال/i;
const NOT_BOOK = /^\s*(لعبة|فونوغراف|سماع|ساعة)/;
let blocked = { at: 0, words: [] };
async function blockedWords() {
  if (Date.now() - blocked.at < 600e3) return blocked.words;
  try {
    const r = await fetch(SB + 'site_config?key=eq.blocked_words&select=value', { headers: { apikey: KEY, Authorization: 'Bearer ' + KEY } });
    const [row] = await r.json();
    blocked = { at: Date.now(), words: Array.isArray(row && row.value) ? row.value.filter(x => typeof x === 'string' && x.length > 1).map(x => x.toLowerCase()) : [] };
  } catch (e) { blocked.at = Date.now(); }
  return blocked.words;
}

const DAY = 864e5;
const TOUCH = 3 * 3600e3;       // المنتج اللي سعره ما اتغيرش بنكتب إنه لسه موجود مرة كل ٣ ساعات بس (عشان نفضل بعيد عن حد الكتابة المجاني في Turso)
const EXPIRE_H = 7;             // عرض ما ظهرش ٧ ساعات (أكتر من مرتين فترة التأكيد) = العرض خلص → بيختفي من الموقع (من غير مسح)
async function ingest(items, fts) {
  const now = new Date().toISOString();
  const words = await blockedWords();
  const byId = new Map();
  for (const it of items) {
    const price = Number(it.price);
    if (!it.pid || !(price > 0)) continue;
    const t = String(it.title || '');
    if (/^[0-9]{9}[0-9X]$/.test(it.pid) || (!NOT_BOOK.test(t) && BOOK.test(t))) continue;
    const tl = t.toLowerCase();
    if (words.some(w => tl.includes(w))) continue;
    byId.set('amazon:' + it.pid, { ...it, price });
  }
  const ids = [...byId.keys()];
  const old = new Map();
  for (let i = 0; i < ids.length; i += 400) {
    const part = ids.slice(i, i + 400);
    const rows = await one(`SELECT id,price,list_price,low_price,high_price,in_stock,discount_pct,title,image,last_seen,hidden
      FROM products WHERE id IN (${part.map(() => '?').join(',')})`, part);
    for (const r of rows) old.set(r.id, r);
  }
  const st = []; let ins = 0, chg = 0, touch = 0;
  for (const [id, it] of byId) {
    const p = it.price;
    const lp = Number(it.list_price) > p ? Number(it.list_price) : null;
    const disc = Number.isFinite(Number(it.discount_pct)) && it.discount_pct !== null ? Math.round(Number(it.discount_pct)) : null;
    const inStock = it.in_stock === false ? 0 : 1;
    const o = old.get(id);
    if (!o) {
      if (!((disc || 0) > 0 && lp)) continue;   // أمازون: بنضيف منتجات العروض بس
      const sc = Math.min(100, disc || 0);
      const deal = (disc || 0) > 0 && inStock ? 1 : 0;
      st.push([`INSERT OR IGNORE INTO products (id,store,pid,title,image,url,category,src_category,price,list_price,discount_pct,drop_pct,
        low_price,low_at,high_price,in_stock,hidden,score,fake_discount,deal,first_seen,last_seen,last_change)
        VALUES (?,'amazon',?,?,?,?,?,?,?,?,?,0,?,?,?,?,0,?,0,?,?,?,?)`,
        [id, it.pid, it.title, it.image, it.url, it.category || 'other', it.src_category, p, lp, disc, p, now, p, inStock, sc, deal, now, now, now]]);
      st.push([`INSERT INTO price_history (product_id,price,at) VALUES (?,?,?)`, [id, p, now]]);
      if (fts && it.title) st.push([`INSERT INTO ptitle (rowid,title) SELECT rowid, ? FROM products WHERE id = ?`, [it.title, id]]);
      ins++;
    } else if (o.price !== p) {
      const drop = o.price > 0 && p < o.price ? Math.round((1 - p / o.price) * 100) : 0;
      const low = Math.min(o.low_price ?? p, p);
      const sc = Math.min(100, Math.max(disc || 0, drop) + (p <= (o.low_price ?? p) ? 25 : 0) + (drop >= 20 ? 10 : 0));
      const fake = (disc || 0) >= 15 && p > low * 1.05 ? 1 : 0;
      const deal = ((disc || 0) > 0 || drop > 0) && inStock && !o.hidden ? 1 : 0;
      st.push([`UPDATE products SET title=coalesce(?,title), image=coalesce(?,image), url=coalesce(?,url), category=coalesce(?,category),
        prev_price=price, price=?, list_price=coalesce(?,list_price), discount_pct=?, drop_pct=?,
        low_at=CASE WHEN ? < coalesce(low_price, ?+1) THEN ? ELSE low_at END, low_price=?, high_price=max(coalesce(high_price,?),?),
        in_stock=?, score=?, fake_discount=?, deal=?, last_seen=?, last_change=? WHERE id=?`,
        [it.title, it.image, it.url, it.category, p, lp, disc, drop, p, p, now, low, p, p, inStock, sc, fake, deal, now, now, id]]);
      st.push([`INSERT INTO price_history (product_id,price,at) VALUES (?,?,?)`, [id, p, now]]);
      chg++;
    } else if (Date.now() - Date.parse(o.last_seen || 0) > TOUCH || o.in_stock !== inStock
               || (disc !== null && o.discount_pct !== disc) || (lp !== null && o.list_price !== lp)
               || (it.image && o.image !== it.image) || (it.title && o.title !== it.title)) {
      // بنكتب بس لو حاجة اتغيرت (أو مرة كل يوم) عشان نفضل جوه الحد المجاني
      st.push([`UPDATE products SET last_seen=?, image=coalesce(?,image), title=coalesce(?,title), url=coalesce(?,url),
        discount_pct=coalesce(?,discount_pct), list_price=coalesce(?,list_price), in_stock=?,
        deal=CASE WHEN (coalesce(coalesce(?,discount_pct),0) > 0 OR coalesce(drop_pct,0) > 0) AND ? = 1 AND hidden = 0 THEN 1 ELSE 0 END
        WHERE id=?`, [now, it.image, it.title, it.url, disc, lp, inStock, disc, inStock, id]]);
      touch++;
    }
  }
  if (st.length) await write(st);
  return { items: byId.size, inserted: ins, changed: chg, touched: touch };
}

const COLS = 'id,store,title,image,price,list_price,prev_price,discount_pct,drop_pct,low_price,score,fake_discount,last_change';
const RAIL_MIN = { laptops: 6000, mobiles: 2500, tvs: 3000, appliances: 1500, gaming: 300 };
const RAILS = ['mobiles', 'laptops', 'tvs', 'appliances', 'audio', 'grocery', 'beauty', 'home', 'fashion', 'gaming'];
async function meta(k) { const [r] = await one(`SELECT v FROM meta WHERE k=?`, [k]); return r ? JSON.parse(r.v) : null; }

// ملخص أمازون للصفحة الرئيسية (كل ١٠ دقايق) — الصفحة بتقراه في صف واحد بدل استعلامات كتير
async function snapshot(force) {
  const prev = await meta('home');
  if (!force && prev && Date.now() - Date.parse(prev.at) < 10 * 60e3) return false;
  const ago = h => new Date(Date.now() - h * 3600e3).toISOString();
  const qs = [
    [`SELECT ${COLS} FROM products WHERE deal=1 AND last_change > ? AND fake_discount=0 AND price >= 250 AND discount_pct >= 25 ORDER BY score DESC, discount_pct DESC LIMIT 24`, [ago(24)]],
    [`SELECT ${COLS} FROM products WHERE deal=1 AND drop_pct >= 5 AND prev_price IS NOT NULL ORDER BY last_change DESC LIMIT 16`, []],
    [`SELECT ${COLS},first_seen FROM products WHERE deal=1 AND hidden=0 AND in_stock=1 AND image IS NOT NULL ORDER BY first_seen DESC LIMIT 20`, []],
    ...RAILS.map(c => [`SELECT ${COLS} FROM products WHERE deal=1 AND category=? AND discount_pct >= 15 AND price >= ? AND fake_discount=0 AND last_change > ? ORDER BY score DESC, last_change DESC LIMIT 14`, [c, RAIL_MIN[c] || 100, ago(72)]]),
  ];
  const res = (await run(qs)).map(rows => rows.map(r => ({ ...r, fake_discount: !!r.fake_discount })));
  const [hot, drops, fresh, ...rails] = res;
  // الأعداد تقيلة على الحد المجاني، فبنحسبها كل ٣ ساعات بس
  let counts = prev && prev.counts_at && prev.counts && prev.counts.all > 0 && Date.now() - Date.parse(prev.counts_at) < 3 * 3600e3 ? prev.counts : null, counts_at = prev && prev.counts_at;
  if (!counts) {
    const [[a], [b], [c], [d]] = await run([
      `SELECT count(*) n FROM products WHERE deal=1`, `SELECT count(*) n FROM products WHERE deal=1`,
      [`SELECT count(*) n FROM products WHERE deal=1 AND drop_pct > 0 AND last_change > ?`, [ago(24)]],
      [`SELECT max(discount_pct) m FROM products WHERE deal=1 AND discount_pct <= 95 AND last_change > ?`, [ago(168)]]]);
    counts = { deals: a.n, all: b.n, drops_24h: c.n, maxdisc: d.m }; counts_at = new Date().toISOString();
  }
  const v = { at: new Date().toISOString(), hot, drops, fresh, rails: Object.fromEntries(RAILS.map((c, i) => [c, rails[i]])), counts, counts_at };
  await run([[`INSERT INTO meta(k,v) VALUES('home',?) ON CONFLICT(k) DO UPDATE SET v=excluded.v`, [JSON.stringify(v)]]]);
  return true;
}

export default async function (req) {
  if (!tursoReady()) return J({ ok: false, reason: 'turso_not_connected' }, 503);
  const t0 = Date.now();
  try {
    const { fts } = await ensure();
    let total = { batches: 0, items: 0, inserted: 0, changed: 0, touched: 0 };
    while (Date.now() - t0 < 15000) {
      const rows = await rpc('amazon_inbox_take', { p_max: 10 });
      if (!rows.length) break;
      const r = await ingest(rows.flatMap(x => x.items || []), fts);
      await rpc('amazon_inbox_done', { p_ids: rows.map(x => x.id) });
      total.batches += rows.length; for (const k of ['items', 'inserted', 'changed', 'touched']) total[k] += r[k];
    }
    // العروض اللي اختفت من صفحات العروض (العرض خلص) بتتشال من الموقع — بنسيبها في القاعدة من غير مسح
    const cut = new Date(Date.now() - EXPIRE_H * 3600e3).toISOString();
    const [ex] = await run([[`UPDATE products SET deal=0 WHERE deal=1 AND last_seen < ? RETURNING 1 AS x`, [cut]]]);
    const snap = await snapshot(false);
    return J({ ok: true, fts, ...total, expired: ex.length, snapshot: snap, ms: Date.now() - t0 });
  } catch (e) {
    return J({ ok: false, error: String(e).slice(0, 300), ms: Date.now() - t0 }, 500);
  }
}

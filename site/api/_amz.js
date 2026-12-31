// بيترجم طلبات الموقع (صيغة Supabase) لاستعلام على منتجات أمازون في Turso.
import { run, ensure, ftsTerm } from './_turso.js';

const FIELDS = new Set(['id', 'product_id', 'store', 'category', 'discount_pct', 'drop_pct', 'low_at', 'last_change', 'hidden',
  'in_stock', 'image', 'title', 'price', 'featured', 'first_seen', 'score', 'prev_price', 'fake_discount']);
const BOOL = new Set(['hidden', 'in_stock', 'featured', 'fake_discount']);
const LIST = 'id,store,title,image,price,list_price,prev_price,discount_pct,drop_pct,low_price,score,fake_discount,last_change';
const dec = s => { try { return decodeURIComponent(s); } catch (e) { return s; } };

export function parse(p) {
  const [table, qs = ''] = p.split('?');
  const out = { table, conds: [], order: [], limit: 30, offset: 0, select: '' };
  for (const part of qs.split('&')) {
    if (!part) continue;
    const i = part.indexOf('='); if (i < 0) continue;
    const k = part.slice(0, i), v = part.slice(i + 1);
    if (k === 'select') out.select = dec(v);
    else if (k === 'limit') out.limit = Math.min(500, Math.max(1, parseInt(v) || 30));
    else if (k === 'offset') out.offset = Math.min(5000, Math.max(0, parseInt(v) || 0));
    else if (k === 'order') out.order = dec(v).split(',').map(o => { const [f, d, n] = o.split('.'); return { f, desc: d === 'desc', nullslast: n === 'nullslast' || (n !== 'nullsfirst' && d !== 'desc') }; });
    else if (k === 'or' || k === 'and') out.conds.push({ g: k, items: group(dec(v)) });
    else out.conds.push(leaf(k, dec(v)));
  }
  return out;
}
// "(a.op.v,b.op.v,or(c.op.v,d.op.v))" → شجرة
function group(s) {
  s = s.trim(); if (s.startsWith('(')) s = s.slice(1, -1);
  const parts = []; let depth = 0, cur = '';
  for (const ch of s) {
    if (ch === '(') depth++; if (ch === ')') depth--;
    if (ch === ',' && depth === 0) { parts.push(cur); cur = ''; } else cur += ch;
  }
  if (cur) parts.push(cur);
  return parts.map(x => {
    const m = x.match(/^(and|or)\((.*)\)$/);
    if (m) return { g: m[1], items: group(m[2]) };
    const j = x.indexOf('.'); return leaf(x.slice(0, j), x.slice(j + 1));
  });
}
function leaf(f, opv) {
  const j = opv.indexOf('.');
  let op = opv.slice(0, j), v = opv.slice(j + 1);
  if (op === 'not') { const k = v.indexOf('.'); op = 'not.' + v.slice(0, k); v = v.slice(k + 1); }
  return { f, op, v: dec(v) };
}

// شرط → SQL. البحث في الاسم بيتجمع لوحده (لبحث النصوص)
function sql(node, ctx) {
  if (node.g) {
    const parts = node.items.map(n => sql(n, ctx)).filter(x => x !== null);
    if (!parts.length) return null;
    return '(' + parts.join(node.g === 'or' ? ' OR ' : ' AND ') + ')';
  }
  const { f, op, v } = node;
  if (!FIELDS.has(f)) throw new Error('field ' + f);
  if (f === 'store') {
    const has = op === 'eq' ? v === 'amazon' : op === 'in' ? v.replace(/[()]/g, '').split(',').includes('amazon') : false;
    return has ? '1' : '0';
  }
  const col = f === 'product_id' ? 'product_id' : f;
  if (op === 'is' || op === 'not.is') {
    const x = v === 'null' ? 'NULL' : v === 'true' ? '1' : v === 'false' ? '0' : null;
    if (x === null) throw new Error('is ' + v);
    if (x === 'NULL') return `${col} IS ${op === 'not.is' ? 'NOT ' : ''}NULL`;
    return `coalesce(${col},0) ${op === 'not.is' ? '<>' : '='} ${x}`;
  }
  if (op === 'ilike') {
    const term = v.replace(/^\*|\*$/g, '').replace(/\*/g, ' ').trim();
    if (f !== 'title' || !term) throw new Error('ilike');
    if (ctx.fts) { ctx.terms.push(term); return `__T${ctx.terms.length - 1}__`; }
    ctx.args.push('%' + term + '%'); return `title LIKE ?`;
  }
  const ops = { eq: '=', gte: '>=', gt: '>', lte: '<=', lt: '<', neq: '<>' };
  if (op === 'in') { const xs = v.replace(/[()]/g, '').split(','); xs.forEach(x => ctx.args.push(x)); return `${col} IN (${xs.map(() => '?').join(',')})`; }
  if (!ops[op]) throw new Error('op ' + op);
  let val = v;
  if (BOOL.has(f)) val = v === 'true' ? 1 : 0;
  else if (['discount_pct', 'drop_pct', 'price', 'score', 'prev_price'].includes(f)) val = Number(v);
  else if (['last_change', 'low_at', 'first_seen'].includes(f)) val = new Date(v).toISOString();
  ctx.args.push(val);
  return `${ctx.byCat && f !== 'category' ? '+' : ''}${col} ${ops[op]} ?`;
}

// تحويل شجرة البحث لصيغة بحث النصوص: كل كلمة (أو بدايلها) لازم تكون موجودة
function ftsExpr(whereSql, terms) {
  return whereSql.replace(/__T(\d+)__/g, (_, i) => ftsTerm(terms[+i])).replace(/\(\s*/g, '(').replace(/ AND /g, ' AND ').replace(/ OR /g, ' OR ');
}

const fix = r => { for (const k of BOOL) if (k in r) r[k] = !!r[k]; delete r.deal; return r; };

export async function query(p, { limit, offset } = {}) {
  const q = parse(p);
  const { fts } = await ensure();
  const ctx = { args: [], terms: [], fts };
  if (q.table === 'price_history') {
    const c = q.conds.find(c => c.f === 'product_id' && c.op === 'eq');
    if (!c) throw new Error('product_id');
    const [rows] = await run([[`SELECT price, at FROM price_history WHERE product_id = ? ORDER BY at ASC LIMIT ?`, [c.v, q.limit]]]);
    return rows;
  }
  if (q.table !== 'products' && q.table !== 'deals_feed') throw new Error('table');
  // الشروط اللي فيها بحث في الاسم بتتفصل عن الباقي
  const textNodes = [], other = [];
  const hasText = n => n.g ? n.items.some(hasText) : n.op === 'ilike';
  for (const c of q.conds) (hasText(c) ? textNodes : other).push(c);
  ctx.byCat = other.some(c => c.f === 'category' && (c.op === 'eq' || c.op === 'in'));   // لو في قسم: نقرا القسم بس من فهرسه، مش كل العروض (حد القراية المجاني)
  const where = other.map(c => sql(c, ctx)).filter(Boolean);
  // أمازون على الموقع = منتجات العروض بس (إلا لو حد فاتح صفحة منتج معين)
  if (q.table === 'deals_feed' || !q.conds.some(c => c.f === 'id')) { where.push('deal = 1', (ctx.byCat ? '+' : '') + 'last_seen > ?'); ctx.args.push(new Date(Date.now() - 864e5).toISOString()); }   // سعر ما اتأكدش ٢٤ ساعة ميظهرش
  let ftsMatch = null;
  if (textNodes.length) {
    if (fts) {
      const sub = { args: [], terms: [], fts: true };
      const expr = textNodes.map(c => sql(c, sub)).join(' AND ');
      ftsMatch = ftsExpr(expr, sub.terms);
      where.push(`rowid IN (SELECT rowid FROM ptitle WHERE ptitle MATCH ?)`); ctx.args.push(ftsMatch);
    } else where.push(...textNodes.map(c => sql(c, ctx)));
  }
  const ord = q.order.filter(o => FIELDS.has(o.f) || o.f === 'low_at').map(o => `${o.f} ${o.desc ? 'DESC' : 'ASC'} NULLS ${o.nullslast ? 'LAST' : 'FIRST'}`);
  const cols = q.select === '*' ? '*' : (q.select ? q.select.split(',').filter(c => /^[a-z_]+$/.test(c) && c !== 'deal').join(',') : LIST) || LIST;
  const lim = limit ?? q.limit, off = offset ?? q.offset;
  const s = `SELECT ${cols} FROM products${where.length ? ' WHERE ' + where.join(' AND ') : ''}${ord.length ? ' ORDER BY ' + ord.join(', ') : ''} LIMIT ? OFFSET ?`;
  const [rows] = await run([[s, [...ctx.args, lim, off]]]);
  return rows.map(fix);
}

// هل الطلب ده محتاج أمازون؟ 'only' | 'mix' | 'none'
export function wants(p) {
  if (/^price_history\?.*product_id=eq\.amazon(%3A|:)/.test(p) || /^products\?id=eq\.amazon(%3A|:)/.test(p)) return 'only';
  if (!/^(products|deals_feed)\?/.test(p) || /[?&]id=eq\./.test(p)) return 'none';
  if (/[?&]store=not\.in\.\([^)]*amazon[,)]/.test(p)) return 'none';
  const eq = p.match(/[?&]store=eq\.([a-z_0-9]+)/);
  if (eq) return eq[1] === 'amazon' ? 'only' : 'none';
  const inn = p.match(/[?&]store=in\.\(([^)]*)\)/);
  if (inn) return inn[1].split(',').includes('amazon') ? 'mix' : 'none';
  return 'mix';
}

// ترتيب صفين من مصدرين بنفس ترتيب الطلب
export function comparator(order) {
  return (a, b) => {
    for (const o of order) {
      let x = a[o.f], y = b[o.f];
      if (x == null && y == null) continue;
      if (x == null) return o.nullslast ? 1 : -1;
      if (y == null) return o.nullslast ? -1 : 1;
      if (/_at$|last_change|first_seen/.test(o.f)) { x = Date.parse(x); y = Date.parse(y); }
      if (x < y) return o.desc ? 1 : -1;
      if (x > y) return o.desc ? -1 : 1;
    }
    return 0;
  };
}

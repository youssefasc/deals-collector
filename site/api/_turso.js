// قاعدة Turso (أمازون الأساسي). الرابط والمفتاح بيتحطوا لوحدهم من ربط Turso بـ Vercel.
const U = (process.env.TURSO_DATABASE_URL || '').replace(/^libsql:\/\//, 'https://').replace(/\/$/, '');
const T = process.env.TURSO_AUTH_TOKEN || '';
export const tursoReady = () => !!(U && T);
export const used = { w: 0, r: 0 };   // عدّاد الكتابة والقراية الفعلي زي ما Turso نفسها بترجعه مع كل أمر

const arg = v => v === null || v === undefined ? { type: 'null' }
  : typeof v === 'boolean' ? { type: 'integer', value: v ? '1' : '0' }
  : typeof v === 'number' ? (Number.isInteger(v) ? { type: 'integer', value: String(v) } : { type: 'float', value: v })
  : { type: 'text', value: String(v) };
const val = v => v.type === 'null' ? null : v.type === 'integer' ? Number(v.value) : v.type === 'float' ? Number(v.value) : v.type === 'text' ? v.value : null;

// بيشغّل أوامر كتير في طلب واحد. كل أمر: نص أو [نص, قيم]. بيرجع صفوف كل أمر.
export async function run(stmts, { allowErrors = false } = {}) {
  const requests = stmts.map(s => {
    const [sql, args] = typeof s === 'string' ? [s, []] : s;
    return { type: 'execute', stmt: { sql, args: (args || []).map(arg) } };
  });
  requests.push({ type: 'close' });
  const r = await fetch(U + '/v2/pipeline', {
    method: 'POST', body: JSON.stringify({ requests }),
    headers: { Authorization: 'Bearer ' + T, 'Content-Type': 'application/json' },
  });
  if (!r.ok) throw new Error('turso ' + r.status + ' ' + (await r.text()).slice(0, 200));
  const j = await r.json();
  return j.results.slice(0, stmts.length).map(x => {
    if (x.type !== 'ok') { if (allowErrors) return { error: (x.error && x.error.message) || 'error' }; throw new Error('turso: ' + ((x.error && x.error.message) || 'error')); }
    const res = x.response.result; used.w += Number(res.rows_written) || 0; used.r += Number(res.rows_read) || 0;
    const cols = res.cols.map(c => c.name);
    return res.rows.map(row => Object.fromEntries(row.map((v, i) => [cols[i], val(v)])));
  });
}
export const one = async (sql, args) => (await run([[sql, args || []]]))[0];

// أوامر بالكوم جوه معاملة واحدة، على دفعات
export async function write(stmts, chunk = 250) {
  for (let i = 0; i < stmts.length; i += chunk) await run(['BEGIN', ...stmts.slice(i, i + chunk), 'COMMIT']);
}

export const SCHEMA = [
  `CREATE TABLE IF NOT EXISTS products (id TEXT PRIMARY KEY, store TEXT NOT NULL DEFAULT 'amazon', pid TEXT, title TEXT, image TEXT, url TEXT,
    category TEXT, src_category TEXT, price REAL, list_price REAL, prev_price REAL, discount_pct INTEGER, drop_pct INTEGER,
    low_price REAL, low_at TEXT, high_price REAL, in_stock INTEGER DEFAULT 1, hidden INTEGER DEFAULT 0, score INTEGER,
    fake_discount INTEGER DEFAULT 0, featured INTEGER DEFAULT 0, deal INTEGER DEFAULT 0,
    first_seen TEXT, last_seen TEXT, last_change TEXT)`,
  `CREATE TABLE IF NOT EXISTS price_history (product_id TEXT NOT NULL, price REAL NOT NULL, at TEXT NOT NULL)`,
  `CREATE INDEX IF NOT EXISTS ph_pid ON price_history(product_id, at)`,
  `CREATE INDEX IF NOT EXISTS p_deal_change ON products(deal, last_change)`,
  `CREATE INDEX IF NOT EXISTS p_deal_score ON products(deal, score)`,
  `CREATE INDEX IF NOT EXISTS p_deal_disc ON products(deal, discount_pct)`,
  `CREATE INDEX IF NOT EXISTS p_deal_drop ON products(deal, drop_pct)`,
  `CREATE INDEX IF NOT EXISTS p_deal_low ON products(deal, low_at)`,
  `CREATE INDEX IF NOT EXISTS p_deal_price ON products(deal, price)`,
  `CREATE INDEX IF NOT EXISTS p_deal_cat ON products(deal, category, score)`,
  `CREATE INDEX IF NOT EXISTS p_cat_change ON products(category, last_change)`,
  `CREATE INDEX IF NOT EXISTS p_first ON products(first_seen)`,
  `CREATE INDEX IF NOT EXISTS p_change ON products(last_change)`,
  `CREATE TABLE IF NOT EXISTS meta (k TEXT PRIMARY KEY, v TEXT)`,
  `CREATE INDEX IF NOT EXISTS p_deal_seen ON products(deal, last_seen)`,
];
const FTS = `CREATE VIRTUAL TABLE IF NOT EXISTS ptitle USING fts5(title, content='', tokenize='unicode61 remove_diacritics 2')`;

let ready = null;   // { fts: bool }
export async function ensure() {
  if (ready) return ready;
  const m = await one(`SELECT name FROM sqlite_master WHERE name IN ('meta','ptitle')`).catch(() => []);
  const names = new Set(m.map(x => x.name));
  if (!names.has('meta')) await run(SCHEMA);
  else await run([SCHEMA[SCHEMA.length - 1]], { allowErrors: true });   // فهارس اتضافت بعد أول تشغيل
  let fts = names.has('ptitle');
  if (!fts) { const [r] = await run([FTS], { allowErrors: true }); fts = !(r && r.error); }
  ready = { fts };
  return ready;
}

// كلمة بحث → صيغة بحث النصوص (بادئة الكلمة)
export const ftsTerm = w => '"' + String(w).replace(/"/g, '""') + '"*';

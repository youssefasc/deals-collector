/**
 * Live canary: asks every directly-read shop for a broad query and records
 * whether it answered with listings.
 *
 *   npx tsx scripts/canary.ts            run and write canary/ (status.json, history.csv, badge.json)
 *   npx tsx scripts/canary.ts --dry-run  run and print only
 *
 * A shop counts as working when it returned listings for one of the queries
 * that fit its categories. Pricena-only shops aren't probed (they have no
 * reader of their own). Where it runs matters: from a cloud runner, shops
 * behind Cloudflare usually come back `blocked`; that's the datacenter column
 * in the README, not a broken parser.
 */
import { mkdirSync, readFileSync, writeFileSync, existsSync } from 'node:fs'
import { SHOPS } from '../src/shops/index.js'
import { searchShop } from '../src/search.js'
import { BlockedError } from '../src/net.js'
import type { ShopCategory, SourceStatus } from '../src/types.js'

const DRY = process.argv.includes('--dry-run')
const OUT = new URL('../canary/', import.meta.url)

/** Broad queries per category, tried in order until one finds something. */
const QUERIES: Record<ShopCategory, string[]> = {
  electronics: ['mouse', 'headphones'],
  laptops: ['lenovo laptop', 'laptop'],
  phones: ['samsung galaxy', 'iphone'],
  appliances: ['kettle', 'blender'],
  furniture: ['chair', 'table'],
}

interface Row { shop: string; name: string; status: SourceStatus; query: string; count: number; error?: string }

async function probe(shop: (typeof SHOPS)[number]): Promise<Row> {
  const queries = [...new Set(shop.categories.flatMap(c => QUERIES[c]))]
  let last: Row = { shop: shop.id, name: shop.name, status: 'none', query: queries[0], count: 0 }
  for (const query of queries) {
    try {
      const listings = await searchShop(shop.id, query, { timeoutMs: 30_000 })
      if (listings.length) return { shop: shop.id, name: shop.name, status: 'found', query, count: listings.length }
      last = { shop: shop.id, name: shop.name, status: 'none', query, count: 0 }
    } catch (e) {
      const status: SourceStatus = e instanceof BlockedError ? 'blocked' : 'failed'
      last = { shop: shop.id, name: shop.name, status, query, count: 0, error: String((e as Error)?.message ?? e).slice(0, 160) }
      if (status === 'blocked') return last // asking again from the same IP won't help
    }
  }
  return last
}

const shops = SHOPS.filter(s => s.search)
const rows: Row[] = []
for (const s of shops) rows.push(await probe(s)) // one shop at a time: gentle, and failures stay attributable

const working = rows.filter(r => r.status === 'found').length
const pct = Math.round((working / rows.length) * 100)
const date = new Date().toISOString().slice(0, 10)
const tally = (st: SourceStatus) => rows.filter(r => r.status === st).length

for (const r of rows) console.log(`${r.status.padEnd(8)} ${r.name.padEnd(22)} ${r.count ? `${r.count} for "${r.query}"` : r.error ?? `nothing for "${r.query}"`}`)
console.log(`\n${working}/${rows.length} shops working (${pct}%) — found ${tally('found')}, none ${tally('none')}, failed ${tally('failed')}, blocked ${tally('blocked')}`)

if (!DRY) {
  mkdirSync(OUT, { recursive: true })
  writeFileSync(new URL('status.json', OUT), JSON.stringify({ date, runner: process.env.CANARY_RUNNER ?? 'local', working, total: rows.length, pct, shops: rows }, null, 2) + '\n')
  const history = new URL('history.csv', OUT)
  const header = 'date,runner,working,total,pct,found,none,failed,blocked\n'
  const prev = existsSync(history) ? readFileSync(history, 'utf8') : header
  writeFileSync(history, prev + [date, process.env.CANARY_RUNNER ?? 'local', working, rows.length, pct, tally('found'), tally('none'), tally('failed'), tally('blocked')].join(',') + '\n')
  // shields.io endpoint badge: https://shields.io/badges/endpoint-badge
  const color = pct >= 80 ? 'brightgreen' : pct >= 60 ? 'yellow' : 'red'
  writeFileSync(new URL('badge.json', OUT), JSON.stringify({ schemaVersion: 1, label: process.env.CANARY_RUNNER === 'github-actions' ? 'shops working (cloud IP)' : 'shops working', message: `${working}/${rows.length} (${pct}%)`, color }) + '\n')
}

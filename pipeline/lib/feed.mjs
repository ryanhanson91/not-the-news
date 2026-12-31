// The feed is the app's whole picture of the day: one JSON file read by the iPhone app and the web reader.
// Nothing is ever deleted. Items leave the live feed only by moving into the archive files beside it.
import { readFile, writeFile, mkdir } from 'node:fs/promises';
import { dirname } from 'node:path';
import { daysBetween } from './util.mjs';

export const TOP_KEYS = ['tags', 'items', 'debt', 'last30', 'hist', 'int', 'states', 'presets', 'home', 'stats', 'asof', 'members', 'gov', 'profiles', 'upcoming', 'now', 'pipe', 'debunk', 'xray', 'meet', 'viral'];
export const LEVELS = ['fed', 'world', 'state', 'county', 'city'];
export const KINDS = ['c', 'e', 'l', 'f', 'n', 'p'];
export const MAX_LIVE_ITEMS = 190;

export async function readJSON(path, fallback) {
  try { return JSON.parse(await readFile(path, 'utf8')); } catch (e) { if (fallback !== undefined) return fallback; throw e; }
}
export async function writeJSON(path, value, pretty = false) {
  await mkdir(dirname(path), { recursive: true });
  await writeFile(path, JSON.stringify(value, null, pretty ? 1 : 0) + '\n');
}

/**
 * Put fresh items into the feed. An item already in the feed (same id, or same `key` such as a
 * Federal Register document number) keeps every hand-written field (headline, summary, tags,
 * impact, origin) and only takes the fields the source owns, listed in `own`.
 */
export function upsert(items, fresh, { keyOf = it => it.id, own = ['v', 'd'] } = {}) {
  const byKey = new Map();
  items.forEach((it, i) => { const k = keyOf(it); if (k) byKey.set(k, i); });
  const ids = new Set(items.map(x => x.id));
  let added = 0, updated = 0;
  for (const f of fresh) {
    const k = keyOf(f);
    const i = k != null ? byKey.get(k) : undefined;
    if (i !== undefined) {
      const it = items[i];
      let ch = false;
      for (const field of own) if (f[field] !== undefined && JSON.stringify(it[field]) !== JSON.stringify(f[field])) { it[field] = f[field]; ch = true; }
      if (ch) updated++;
    } else if (!ids.has(f.id)) {
      items.push(f); ids.add(f.id); if (k) byKey.set(k, items.length - 1); added++;
    }
  }
  return { added, updated };
}

/** How long an item stays live after its date, by kind. */
const KEEP = { c: 2, e: 14, n: 7, p: 60, f: 30, l: 90 };

/** Split items into still-live and retired, by age and by the live cap (lowest impact, oldest first). */
export function retire(items, today) {
  const live = [], gone = [];
  for (const it of items) {
    const age = daysBetween(it.d, today); // days since the item's date
    if (age > (KEEP[it.k] ?? 60) && !it.pin) gone.push({ ...it, retired: today, why: 'aged out' });
    else live.push(it);
  }
  if (live.length > MAX_LIVE_ITEMS) {
    const order = live.map((it, i) => [it, i]).sort((a, b) => (a[0].i - b[0].i) || (a[0].d < b[0].d ? -1 : 1));
    const drop = new Set(order.slice(0, live.length - MAX_LIVE_ITEMS).filter(([it]) => !it.pin).map(([, i]) => i));
    return { live: live.filter((_, i) => !drop.has(i)), gone: [...gone, ...live.filter((_, i) => drop.has(i)).map(it => ({ ...it, retired: today, why: 'live cap' }))] };
  }
  return { live, gone };
}

/** Keep the newest `n` of a dated list live; return the rest to archive. */
export function keepNewest(list, n, today, maxAge = 45) {
  const s = [...list].sort((a, b) => (a.d < b.d ? 1 : -1));
  const live = s.filter((x, i) => i < n && daysBetween(x.d, today) <= maxAge);
  const ids = new Set(live.map(x => x.id));
  return { live, gone: s.filter(x => !ids.has(x.id)).map(x => ({ ...x, retired: today })) };
}

/** Append retired records to an archive file, once each, newest first. Never removes anything. */
export async function archiveAppend(path, records) {
  if (!records.length) return 0;
  const cur = await readJSON(path, []);
  const have = new Set(cur.map(x => x.id));
  const add = records.filter(r => !have.has(r.id));
  if (!add.length) return 0;
  await writeJSON(path, [...add, ...cur]);
  return add.length;
}

const https = u => typeof u === 'string' && /^https:\/\//.test(u);
const isoDay = d => typeof d === 'string' && /^\d{4}-\d\d-\d\d$/.test(d);

/** Everything the apps rely on. Returns a list of problems; an empty list means safe to publish. */
export function validate(feed) {
  const p = [];
  for (const k of TOP_KEYS) if (!(k in feed)) p.push(`missing top-level key ${k}`);
  if (!Array.isArray(feed.items)) return [...p, 'items is not an array'];
  const ids = new Set();
  feed.items.forEach((it, n) => {
    const at = `items[${n}] ${it?.id}`;
    if (!it || typeof it !== 'object') { p.push(`${at}: not an object`); return; }
    for (const f of ['id', 'lvl', 'k', 'h', 't', 'a', 'd', 'u']) if (it[f] == null || it[f] === '') p.push(`${at}: missing ${f}`);
    if (ids.has(it.id)) p.push(`${at}: duplicate id`); ids.add(it.id);
    if (!LEVELS.includes(it.lvl)) p.push(`${at}: bad lvl ${it.lvl}`);
    if (!KINDS.includes(it.k)) p.push(`${at}: bad k ${it.k}`);
    if (!isoDay(it.d)) p.push(`${at}: bad date ${it.d}`);
    if (!Number.isInteger(it.i) || it.i < 1 || it.i > 5) p.push(`${at}: impact must be 1-5`);
    if (!Array.isArray(it.g)) p.push(`${at}: g must be an array`);
    else for (const g of it.g) if (!(g in (feed.tags || {}))) p.push(`${at}: unknown tag ${g}`);
    if (!https(it.u)) p.push(`${at}: url must be https`);
  });
  if (feed.items.length < 20) p.push(`only ${feed.items.length} items: refusing to publish a near-empty feed`);
  if (!feed.debt || !(feed.debt.tot > 1e12)) p.push('debt figure missing');
  if (!Array.isArray(feed.last30) || feed.last30.length < 5) p.push('last30 too short');
  (feed.viral || []).forEach(v => { if (!v.id || !v.h || !isoDay(v.d)) p.push(`viral ${v.id}: missing id, h or d`); (v.src || []).forEach(s => { if (!https(s.u)) p.push(`viral ${v.id}: source url not https`); }); });
  (feed.debunk || []).forEach(v => { if (!v.id || !v.claim || !https(v.u)) p.push(`debunk ${v.id}: missing id, claim or https url`); });
  (feed.now || []).forEach(n => { if (!ids.has(n.ref)) p.push(`now: ${n.ref} is not a live item`); });
  if (typeof feed.asof !== 'string' || isNaN(Date.parse(feed.asof))) p.push('asof is not a date');
  return p;
}

/** A small daily record of what was live, so any past day can be reconstructed from the archive. */
export function snapshot(feed, day) {
  const by = {};
  for (const it of feed.items) (by[it.lvl] ||= []).push(it.id);
  return { date: day, asof: feed.asof, items: by, viral: (feed.viral || []).map(v => v.id), debunk: (feed.debunk || []).map(v => v.id), debt: feed.debt?.tot ?? null };
}

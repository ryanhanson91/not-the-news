#!/usr/bin/env node
// One refresh of Not The News. Reads the live feed, asks each source for fresh data, merges it in,
// archives whatever leaves the live feed (nothing is ever deleted), validates, and writes the files
// the iPhone app and the web reader load. A source that fails keeps its previous data.
//
//   node run.mjs                 normal run (sources gated by Central-time hour, see SCHEDULE)
//   node run.mjs --all           every source now
//   node run.mjs --only=fr,debt  just these sources
//   node run.mjs --dry           do everything but write files
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';
import { readJSON, writeJSON, upsert, retire, keepNewest, archiveAppend, validate, snapshot } from './lib/feed.mjs';
import { centralDate, centralHour } from './lib/util.mjs';
import * as FR from './sources/federalRegister.mjs';
import * as CG from './sources/congress.mjs';
import * as TR from './sources/treasury.mjs';
import * as VV from './sources/voteview.mjs';
import * as FC from './sources/factcheck.mjs';
import * as VI from './sources/viral.mjs';
import * as LO from './sources/local.mjs';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..');
const API = process.env.NTN_API_DIR || join(ROOT, 'web', 'api');
const FEED = join(API, 'feed.json');
const args = process.argv.slice(2);
const dry = args.includes('--dry');
const only = (args.find(a => a.startsWith('--only=')) || '').slice(7).split(',').filter(Boolean);

/** Which sources run at which Central-time hours. Fast, free sources run every time. */
export const SCHEDULE = {
  fr: () => true, congress: () => true, debt: () => true, factcheck: () => true, viral: () => true,
  // Two-hour windows, because the job runs every two hours and Central time shifts by an hour for daylight saving.
  interest: h => at(h, 4), states: h => at(h, 4), voteview: h => at(h, 4) || at(h, 16), local: h => at(h, 4) || at(h, 10) || at(h, 16),
};
function at(h, start) { return h === start || h === start + 1; }

async function main() {
  const now = new Date(), today = centralDate(now), hour = centralHour(now);
  const want = k => only.length ? only.includes(k) : (args.includes('--all') || SCHEDULE[k](hour));
  const feed = await readJSON(FEED);
  const status = await readJSON(join(API, 'status.json'), {});
  const places = await readJSON(join(ROOT, 'pipeline', 'config', 'places.json'));
  const outlets = (await readJSON(join(ROOT, 'pipeline', 'config', 'outlets.json'))).outlets;
  const note = (k, ok, n, err) => { status[k] = { ...(status[k] || {}), ok, at: now.toISOString(), ...(ok ? { n, lastOk: now.toISOString() } : { err: String(err).slice(0, 300) }) }; console.log(ok ? `✓ ${k}: ${n}` : `✗ ${k}: ${err}`); };
  const step = async (k, fn) => { if (!want(k)) return; try { note(k, true, await fn()); } catch (e) { note(k, false, 0, e.message || e); } };

  await step('fr', async () => {
    const got = await FR.run({ today });
    const existing = new Set(feed.items.map(it => it.k + FR.docNumber(it)));
    const fresh = got.filter(x => x.add || existing.has(x.it.k + x.it.id.slice(3))).map(x => x.it);
    const r = upsert(feed.items, fresh, { keyOf: it => (it.lvl === 'fed' && (it.k === 'c' || it.k === 'e')) ? it.k + (FR.docNumber(it) || it.id) : null, own: ['v', 'd'] });
    return `${got.length} seen, ${r.added} new, ${r.updated} updated`;
  });

  await step('congress', async () => {
    const { laws, floor } = await CG.run({ today });
    const a = upsert(feed.items, laws, { keyOf: CG.lawKey, own: [] });
    const b = upsert(feed.items, floor.slice(0, 12), { own: [] });
    return `${a.added} new laws, ${b.added} floor moves`;
  });

  await step('debt', async () => {
    const { debt, last30 } = await TR.debt();
    feed.debt = debt; feed.last30 = last30; feed.hist = TR.updateHist(feed.hist, debt);
    return `${debt.date} ${Math.round(debt.tot / 1e9)}B`;
  });
  await step('interest', async () => { feed.int = await TR.interest({ today }); return `FY${feed.int.fy}`; });
  await step('states', async () => { feed.states = await TR.states(); return feed.states.length; });

  await step('voteview', async () => {
    const v = await VV.run({ today });
    feed.members = { ...feed.members, ...v.members };
    feed.gov = { ...feed.gov, H: v.gov.H, S: v.gov.S, pres: v.gov.pres || feed.gov?.pres, asof: v.gov.asof };
    return `${v.members.h.length} House, ${v.members.s.length} Senate`;
  });

  await step('factcheck', async () => {
    const got = await FC.run();
    if (got == null) return 'skipped (no GOOGLE_FACTCHECK_KEY)';
    const have = new Set((feed.debunk || []).map(x => x.id));
    const add = got.filter(x => !have.has(x.id));
    feed.debunk = [...add, ...(feed.debunk || [])];
    return `${add.length} new`;
  });

  await step('viral', async () => {
    const { cards, candidates } = await VI.run({ outlets, today, existing: feed.viral || [] });
    feed.viral = [...cards, ...(feed.viral || [])];
    return `${candidates} viral stories found, ${cards.length} cards written${process.env.ANTHROPIC_API_KEY ? '' : ' (no ANTHROPIC_API_KEY: cards skipped)'}`;
  });

  await step('local', async () => {
    const { items, meetings, errors } = await LO.run({ places, today });
    const r = upsert(feed.items, items, { own: [] });
    feed.meet = LO.updateMeet(feed.meet, places, meetings, today);
    if (errors.length) console.warn('local:', errors.join('; '));
    return `${r.added} new local items${errors.length ? `, ${errors.length} source errors` : ''}`;
  });

  // Retire what aged out, into the archive. Never delete.
  const { live, gone } = retire(feed.items, today);
  feed.items = live;
  const v = keepNewest(feed.viral || [], 10, today, 30), d = keepNewest(feed.debunk || [], 30, today, 45);
  feed.viral = v.live; feed.debunk = d.live;
  const liveIds = new Set(feed.items.map(x => x.id));
  feed.now = (feed.now || []).filter(n => liveIds.has(n.ref));
  if (feed.now.length < 4) {
    const pick = feed.items.filter(it => !feed.now.some(n => n.ref === it.id) && ['l', 'f', 'p', 'e'].includes(it.k)).sort((a, b) => (b.d > a.d) - (b.d < a.d) || b.i - a.i).slice(0, 6 - feed.now.length);
    feed.now.push(...pick.map(it => ({ ref: it.id })));
  }
  feed.asof = now.toISOString();
  feed.status = status;

  const problems = validate(feed);
  if (problems.length) {
    console.error('Not publishing. Problems:\n- ' + problems.slice(0, 40).join('\n- '));
    process.exitCode = 1;
    return;
  }
  if (dry) { console.log(`dry run ok: ${feed.items.length} live items, ${gone.length} would be archived`); return; }

  const archived = {
    items: await archiveAppend(join(API, 'archive', 'items.json'), gone),
    viral: await archiveAppend(join(API, 'archive', 'viral.json'), v.gone),
    debunk: await archiveAppend(join(API, 'archive', 'debunk.json'), d.gone),
  };
  await writeJSON(FEED, feed);
  await writeJSON(join(API, 'status.json'), status, true);
  await writeJSON(join(API, 'archive', 'days', `${today}.json`), snapshot(feed, today));
  console.log(`published: ${feed.items.length} live items; archived ${archived.items} items, ${archived.viral} viral, ${archived.debunk} debunks`);
}

main().catch(e => { console.error(e); process.exitCode = 1; });

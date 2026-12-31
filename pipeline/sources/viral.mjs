// Viral check: the stories every side is covering this week. Plain code finds them (headline
// clustering across a fixed outlet list with leans you maintain in config/outlets.json). Only a story
// covered across leans gets one AI call to write its card, and every reader sees that same card.
import { fetchText, parseFeed, sha, cap } from '../lib/util.mjs';
import { askJSON, aiOn } from '../lib/ai.mjs';

const STOP = new Set('a an and are as at be by for from has have he her his in into is it its of on or that the their this to was were will with after over says say said new news live updates what why how who about amid than more under could would should not just been being they them you your our out up down off first last year years day week trump biden'.split(' '));

export function tokens(title) {
  return [...new Set(String(title).toLowerCase().replace(/[’']s\b/g, '').replace(/[^a-z0-9\s-]/g, ' ').split(/\s+/).filter(w => w.length >= 4 && !STOP.has(w)).map(w => w.slice(0, 5)))];
}
const overlap = (a, b) => { const s = new Set(a); return b.filter(x => s.has(x)).length; };

/** Group headlines that share enough key words. Each cluster lists its outlets and leans. */
export function cluster(heads, { minShared = 3 } = {}) {
  const cs = [];
  for (const h of heads) {
    const tk = tokens(h.title);
    if (tk.length < 3) continue;
    let best = null, bestN = 0;
    for (const c of cs) { const n = overlap(c.core, tk); if (n > bestN) { best = c; bestN = n; } }
    if (best && bestN >= minShared) { best.heads.push(h); best.core = best.core.filter(w => tk.includes(w)).length >= 3 ? best.core.filter(w => tk.includes(w)) : best.core; }
    else cs.push({ core: tk, heads: [h] });
  }
  return cs.map(c => {
    const outlets = [...new Map(c.heads.map(h => [h.outlet, h])).values()];
    return { core: c.core, heads: c.heads, outlets, leans: new Set(outlets.map(h => h.lean).filter(l => 'LCR'.includes(l))) };
  });
}

/** A story is viral when at least 4 outlets cover it, from at least 2 of Left, Center and Right. */
export const isViral = c => c.outlets.length >= 4 && c.leans.size >= 2;

export async function run({ outlets, today, existing = [], get = fetchText, max = 3 }) {
  const since = Date.now() - 48 * 3600e3;
  const heads = [];
  for (const o of outlets) {
    try {
      for (const e of parseFeed(await get(o.rss, { timeout: 20000, retries: 1 })).slice(0, 40)) {
        if (e.date && Date.parse(e.date) < since) continue;
        heads.push({ ...e, outlet: o.n, lean: o.lean });
      }
    } catch (e) { console.warn('viral feed', o.n, e.message); }
  }
  const stories = cluster(heads).filter(isViral).sort((a, b) => b.outlets.length - a.outlets.length);
  const known = existing.map(v => tokens(v.h));
  const fresh = stories.filter(s => !known.some(k => overlap(k, s.core) >= 3)).slice(0, max);
  if (!aiOn()) return { cards: [], candidates: fresh.length };
  const cards = [];
  for (const s of fresh) {
    const material = s.outlets.map(h => `- [${h.lean}] ${h.outlet}: ${h.title}\n  ${h.summary || ''}\n  ${h.link}`).join('\n');
    const j = await askJSON(`These headlines from outlets across the spectrum are about one story. Write its Viral check card with keys:
h (neutral headline under 90 characters), truth ("real" | "mixed" | "unsupported" | "false": does the core claim hold up across these reports),
deserve ("yes" | "partly" | "no": does it deserve the attention it is getting, judged by how many people it actually affects),
why (one sentence: why it spread), known (2-3 sentences: what the reports agree is confirmed), open (one sentence: what is not known yet),
spin (one sentence: framing to watch for, without naming any side as wrong; empty string if none).`, material);
    if (!j || !j.h || !['real', 'mixed', 'unsupported', 'false'].includes(j.truth) || !['yes', 'partly', 'no'].includes(j.deserve)) continue;
    cards.push({
      id: 'v-' + sha(s.core.join(' ') + today).slice(0, 10), d: today, h: cap(j.h, 100),
      truth: j.truth, deserve: j.deserve, why: j.why || '', known: j.known || '', open: j.open || '', ...(j.spin ? { spin: j.spin } : {}),
      src: s.outlets.slice(0, 12).map(h => ({ n: h.outlet, u: h.link, lean: h.lean })).filter(x => /^https:\/\//.test(x.u)),
      ai: 1,
    });
  }
  return { cards, candidates: fresh.length };
}

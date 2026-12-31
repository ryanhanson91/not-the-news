// Congress.gov: new public laws and the floor moves that rarely make the news.
// Free key from https://api.data.gov/signup (env CONGRESS_API_KEY). DEMO_KEY works but is rate limited.
import { fetchJSON, congressFor, addDays, cap, condense, clean, autoTags, guessImpact } from '../lib/util.mjs';

const API = 'https://api.congress.gov/v3';
const PATH = { HR: 'house-bill', S: 'senate-bill', HJRES: 'house-joint-resolution', SJRES: 'senate-joint-resolution', HRES: 'house-resolution', SRES: 'senate-resolution', HCONRES: 'house-concurrent-resolution', SCONRES: 'senate-concurrent-resolution' };
const LABEL = { HR: 'H.R.', S: 'S.', HJRES: 'H.J.Res.', SJRES: 'S.J.Res.', HRES: 'H.Res.', SRES: 'S.Res.', HCONRES: 'H.Con.Res.', SCONRES: 'S.Con.Res.' };

const ord = n => n + (['th', 'st', 'nd', 'rd'][(n % 100 - 20) % 10] || ['th', 'st', 'nd', 'rd'][n % 100] || 'th');
export const billUrl = (congress, type, number) => `https://www.congress.gov/bill/${ord(congress)}-congress/${PATH[type] || 'bill'}/${number}`;
export const billLabel = (type, number) => `${LABEL[type] || type} ${number}`;

/** Floor actions worth a card: the procedural and quiet moves. Commemorative resolutions are skipped. */
const FLOOR = [
  [/failed of passage|failed by the yeas and nays|rule .* failed|failed passage/i, 'Failed on the floor'],
  [/by voice vote/i, 'Passed by voice vote, no names recorded'],
  [/by unanimous consent/i, 'Passed by unanimous consent, no vote taken'],
  [/closed to amendments|closed rule/i, 'Closed rule: no amendments allowed'],
  [/passed\/agreed to in (house|senate)|passed (house|senate)/i, 'Passed one chamber'],
  [/presented to president/i, 'Sent to the President'],
  [/vetoed/i, 'Vetoed'],
];
const CEREMONIAL = /\b(designating|recognizing|commemorat|honoring|congratulat|expressing (the )?(sense|support|condolences)|national .{0,30} (week|month|day)|authoriz(e|ing) the use of (the )?(capitol|emancipation hall))/i;

export function floorItem(b, congress) {
  const text = b.latestAction?.text || '';
  const hit = FLOOR.find(([re]) => re.test(text));
  if (!hit || CEREMONIAL.test(b.title || '')) return null;
  if (/became public law/i.test(text)) return null;
  const label = billLabel(b.type, b.number);
  const t = clean(b.title);
  return {
    id: `fl-${b.type.toLowerCase()}${b.number}-${b.latestAction.actionDate}`,
    lvl: 'fed', k: 'f',
    h: cap(`${hit[1]}: ${t}`, 90),
    t, a: label,
    d: b.latestAction.actionDate,
    i: guessImpact(t, 2), g: autoTags(t),
    s: condense(text, 2, 300),
    u: billUrl(congress, b.type, b.number),
    auto: 1,
  };
}

export function lawItem(b, congress) {
  const law = (b.laws || [])[0];
  if (!law) return null;
  const t = clean(b.title);
  return {
    id: `law-${law.number}`,
    lvl: 'fed', k: 'l',
    h: cap(t, 90),
    t: `${t} (P.L. ${law.number})`,
    a: billLabel(b.type, b.number),
    d: b.latestAction?.actionDate,
    i: guessImpact(t, 2), g: autoTags(t),
    u: billUrl(congress, b.type, b.number),
    auto: 1,
  };
}

/** Matches an existing hand-written law card by its public-law number or its bill page. */
export const lawKey = it => it.k === 'l' ? ((String(it.t).match(/P\.L\. (\d+-\d+)/) || [])[1] || it.u) : null;

export async function run({ today, key = process.env.CONGRESS_API_KEY || 'DEMO_KEY', get = fetchJSON }) {
  const congress = congressFor(today);
  const k = `api_key=${encodeURIComponent(key)}&format=json`;
  const laws = [], floor = [];
  for (const c of [congress, congress - 1]) {
    const j = await get(`${API}/law/${c}?${k}&limit=40&sort=updateDate+desc`).catch(() => ({ bills: [] }));
    for (const b of j.bills || []) { const it = lawItem(b, c); if (it && it.d >= addDays(today, -90)) laws.push(it); }
  }
  const from = addDays(today, -4) + 'T00:00:00Z';
  const j = await get(`${API}/bill/${congress}?${k}&limit=250&sort=updateDate+desc&fromDateTime=${from}`);
  for (const b of j.bills || []) { const it = floorItem(b, congress); if (it && it.d >= addDays(today, -7)) floor.push(it); }
  return { laws, floor };
}

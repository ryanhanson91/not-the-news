// Local and state coverage, one small connector per publishing platform, configured per place in
// config/places.json. Adding a town that uses a supported platform is a config change, not new code.
import { fetchJSON, fetchText, parseFeed, condense, cap, clean, autoTags, guessImpact, sha, addDays } from '../lib/util.mjs';

/** WordPress sites (many city websites): the newest posts as "recently decided" or "coming up" cards. */
export async function wordpress(place, { get = fetchJSON, today }) {
  const j = await get(`${place.url.replace(/\/$/, '')}/wp-json/wp/v2/posts?per_page=12&_fields=id,date,link,title,excerpt`);
  return (Array.isArray(j) ? j : []).map(p => {
    const h = clean(p.title?.rendered), s = condense(p.excerpt?.rendered, 2, 300), d = String(p.date).slice(0, 10);
    const text = `${h} ${s}`;
    const ahead = /\b(will (vote|consider|hold)|public hearing|seeks?|applications?|deadline|upcoming|to consider)\b/i.test(text);
    return { id: `${place.prefix}-wp${p.id}`, lvl: place.lvl, k: ahead ? 'n' : 'p', h: cap(h, 90), t: h, a: place.body, d, i: guessImpact(text, 3), g: autoTags(text), s, u: p.link, auto: 1 };
  }).filter(x => /^https:\/\//.test(x.u) && /^\d{4}-\d\d-\d\d$/.test(x.d) && x.d >= addDays(today, -60));
}

/** Plain RSS news feeds (CivicPlus sites, county news pages). */
export async function rss(place, { get = fetchText, today }) {
  return parseFeed(await get(place.url)).slice(0, 15).map(e => {
    const d = (e.date || '').slice(0, 10), text = `${e.title} ${e.summary}`;
    return { id: `${place.prefix}-${sha(e.link).slice(0, 10)}`, lvl: place.lvl, k: 'p', h: cap(e.title, 90), t: e.title, a: place.body, d, i: guessImpact(text, 3), g: autoTags(text), s: condense(e.summary, 2, 300) || undefined, u: e.link, auto: 1 };
  }).filter(x => /^https:\/\//.test(x.u) && /^\d{4}-\d\d-\d\d$/.test(x.d) && x.d >= addDays(today, -60));
}

/** CivicClerk portals (Freeborn County and many others): the next meetings and their posted files. */
export async function civicclerk(place, { get = fetchJSON, today }) {
  const from = `${today}T00:00:00Z`;
  const j = await get(`${place.api.replace(/\/$/, '')}/v1/Events?$filter=startDateTime+ge+${encodeURIComponent(from)}&$orderby=startDateTime&$top=10`);
  const ev = (j.value || j || []).filter(e => e && e.startDateTime);
  return ev.map(e => ({
    date: String(e.startDateTime).slice(0, 10),
    name: clean(e.eventName || e.name || place.body),
    files: (e.publishedFiles || []).map(f => ({ h: clean(f.name || f.type || 'Agenda'), u: f.url || `${place.portal.replace(/\/$/, '')}/event/${e.id}/files` })).filter(f => /^https:\/\//.test(f.u)),
    u: `${place.portal.replace(/\/$/, '')}/event/${e.id}/overview`,
  }));
}

/** The next date that falls on one of the nth weekdays of a month (e.g. 2nd and 4th Mondays). */
export function nextNth(today, weekday, nths) {
  const [y, m] = today.split('-').map(Number);
  for (let k = 0; k < 3; k++) {
    const first = new Date(Date.UTC(y, m - 1 + k, 1));
    const yy = first.getUTCFullYear(), mm = first.getUTCMonth();
    const days = [];
    for (let d = 1; d <= 31; d++) { const t = new Date(Date.UTC(yy, mm, d)); if (t.getUTCMonth() !== mm) break; if (t.getUTCDay() === weekday) days.push(t.toISOString().slice(0, 10)); }
    for (const n of nths) if (days[n - 1] && days[n - 1] >= today) return days[n - 1];
  }
  return null;
}

/** Open States (free key, env OPENSTATES_API_KEY): bills in the home state that passed, were signed or vetoed. */
export async function openstates(state, { get = fetchJSON, key = process.env.OPENSTATES_API_KEY, today }) {
  if (!key) return null;
  const j = await get(`https://v3.openstates.org/bills?jurisdiction=${encodeURIComponent(state.jurisdiction)}&sort=latest_action_desc&per_page=20&include=sponsorships&apikey=${encodeURIComponent(key)}`);
  return (j.results || []).filter(b => /pass|adopt|signed|veto|chaptered|enacted/i.test(b.latest_action_description || '') && (b.latest_action_date || '') >= addDays(today, -30)).map(b => {
    const t = clean(b.title), d = String(b.latest_action_date).slice(0, 10);
    return { id: `os-${state.st.toLowerCase()}-${sha(b.id).slice(0, 10)}`, lvl: 'state', st: state.st, k: 'p', h: cap(`${b.identifier}: ${t}`, 90), t, a: `${state.name} Legislature`, d, i: guessImpact(t, 3), g: autoTags(t), s: condense(`Latest action: ${b.latest_action_description}.`, 1, 200), u: b.openstates_url || `https://leg.state.${state.st.toLowerCase()}.us`, auto: 1 };
  }).filter(x => /^https:\/\//.test(x.u));
}

export async function run({ places, today, getJSON = fetchJSON, getText = fetchText }) {
  const items = [], meetings = {}, errors = [];
  for (const p of places.local || []) {
    try {
      if (p.type === 'wordpress') items.push(...await wordpress(p, { get: getJSON, today }));
      else if (p.type === 'rss') items.push(...await rss(p, { get: getText, today }));
      else if (p.type === 'civicclerk') meetings[p.meet] = await civicclerk(p, { get: getJSON, today });
    } catch (e) { errors.push(`${p.body}: ${e.message}`); }
  }
  for (const s of places.states || []) {
    try { const xs = await openstates(s, { get: getJSON, today }); if (xs) items.push(...xs); } catch (e) { errors.push(`${s.name}: ${e.message}`); }
  }
  return { items, meetings, errors };
}

/** Update the "Before the meeting" cards: next date from the schedule rule, plus any posted agenda files. */
export function updateMeet(meet, places, found, today) {
  return (meet || []).map(m => {
    const rule = (places.schedules || []).find(s => s.b === m.b);
    const ev = found[m.b];
    const out = { ...m };
    if (ev && ev.length) {
      out.next = ev[0].date;
      if (ev[0].files.length) out.files = ev[0].files.slice(0, 6);
      out.eu = ev[0].u;
    } else if (rule) {
      const n = nextNth(today, rule.weekday, rule.nth);
      if (n) out.next = n;
    }
    if (out.next && out.next < today) out.next = null;
    return out;
  });
}

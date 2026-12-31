// Small helpers shared by every source. No dependencies: Node 22's fetch, crypto and test runner only.
import { createHash } from 'node:crypto';

export const UA = 'NotTheNewsBot/1.0 (+https://notthenews.minimalstylepublishing.com/about)';

/** Fetch with a timeout and a couple of retries. Throws on a non-2xx status. */
export async function fetchText(url, { timeout = 30000, retries = 2, headers = {}, method = 'GET', body } = {}) {
  let last;
  for (let a = 0; a <= retries; a++) {
    const ctl = new AbortController();
    const t = setTimeout(() => ctl.abort(), timeout);
    try {
      const r = await fetch(url, { method, body, headers: { 'user-agent': UA, accept: '*/*', ...headers }, signal: ctl.signal, redirect: 'follow' });
      if (!r.ok) {
        const e = new Error(`HTTP ${r.status} for ${redact(url)}`);
        e.status = r.status;
        // 4xx other than 429 will not get better on retry
        if (r.status >= 400 && r.status < 500 && r.status !== 429) throw e;
        last = e;
      } else {
        return await r.text();
      }
    } catch (e) {
      last = e;
      if (e.status && e.status >= 400 && e.status < 500 && e.status !== 429) throw e;
    } finally {
      clearTimeout(t);
    }
    await sleep(1500 * (a + 1));
  }
  throw last;
}
export async function fetchJSON(url, opts) { return JSON.parse(await fetchText(url, { ...opts, headers: { accept: 'application/json', ...(opts?.headers || {}) } })); }
export const sleep = ms => new Promise(r => setTimeout(r, ms));
/** Hide API keys in logs. */
export const redact = u => String(u).replace(/(api_key|apikey|key)=[^&]+/gi, '$1=***');

export const sha = s => createHash('sha256').update(String(s)).digest('hex');

/** Today's calendar date in Central time (the app's home time zone), as YYYY-MM-DD. */
export function centralDate(d = new Date()) {
  return new Intl.DateTimeFormat('en-CA', { timeZone: 'America/Chicago', year: 'numeric', month: '2-digit', day: '2-digit' }).format(d);
}
export function centralHour(d = new Date()) {
  return Number(new Intl.DateTimeFormat('en-US', { timeZone: 'America/Chicago', hour: 'numeric', hourCycle: 'h23' }).format(d));
}
export function addDays(iso, n) {
  const [y, m, d] = iso.split('-').map(Number);
  const t = new Date(Date.UTC(y, m - 1, d + n));
  return t.toISOString().slice(0, 10);
}
export function daysBetween(a, b) { // b - a, in whole days
  const p = s => { const [y, m, d] = s.split('-').map(Number); return Date.UTC(y, m - 1, d); };
  return Math.round((p(b) - p(a)) / 864e5);
}
/** MM/DD/YYYY, the Federal Register's date format. */
export const usDate = iso => { const [y, m, d] = iso.split('-'); return `${m}/${d}/${y}`; };
/** The Congress in session on a date (the 119th runs Jan 3, 2025 to Jan 3, 2027). */
export function congressFor(iso) {
  const [y, m, d] = iso.split('-').map(Number);
  let year = y;
  if (m === 1 && d < 3) year -= 1;
  return Math.floor((year - 1789) / 2) + 1;
}

/** Decode HTML entities and strip tags. */
export function clean(s) {
  if (s == null) return '';
  return String(s)
    .replace(/<!\[CDATA\[([\s\S]*?)\]\]>/g, '$1')
    .replace(/<\/?INF>/g, '')
    .replace(/<[^>]+>/g, ' ')
    .replace(/&#(\d+);/g, (_, n) => String.fromCodePoint(+n))
    .replace(/&#x([0-9a-f]+);/gi, (_, n) => String.fromCodePoint(parseInt(n, 16)))
    .replace(/&nbsp;/g, ' ').replace(/&amp;/g, '&').replace(/&lt;/g, '<').replace(/&gt;/g, '>')
    .replace(/&quot;/g, '"').replace(/&#39;|&apos;|&rsquo;|&lsquo;/g, '’').replace(/&ldquo;|&rdquo;/g, '"').replace(/&mdash;/g, '—').replace(/&ndash;/g, '–').replace(/&hellip;/g, '…')
    .replace(/\[(supreg|reg)\]/g, '®')
    .replace(/\s+/g, ' ').trim();
}

/** The first n sentences of a text, capped at max characters, never cut mid-word. */
export function condense(text, n = 2, max = 320) {
  const t = clean(text);
  if (!t) return '';
  const parts = t.match(/[^.!?]+[.!?]+(\s|$)/g) || [t];
  let out = parts.slice(0, n).join('').trim();
  if (out.length > max) {
    out = out.slice(0, max);
    out = out.slice(0, out.lastIndexOf(' ')).replace(/[,;:\s]+$/, '') + '…';
  }
  return out;
}
export function cap(s, max = 90) {
  s = clean(s);
  if (s.length <= max) return s;
  const c = s.slice(0, max);
  return c.slice(0, c.lastIndexOf(' ')).replace(/[,;:\s]+$/, '') + '…';
}

/** A tiny RSS/Atom reader: title, link, date and summary of each entry. */
export function parseFeed(xml) {
  const out = [];
  const blocks = xml.match(/<item\b[\s\S]*?<\/item>/gi) || xml.match(/<entry\b[\s\S]*?<\/entry>/gi) || [];
  const tag = (b, n) => { const m = b.match(new RegExp(`<${n}\\b[^>]*>([\\s\\S]*?)<\\/${n}>`, 'i')); return m ? m[1] : ''; };
  for (const b of blocks) {
    let link = clean(tag(b, 'link'));
    if (!link) { const m = b.match(/<link\b[^>]*href="([^"]+)"/i); link = m ? m[1] : ''; }
    if (!link) link = clean(tag(b, 'guid'));
    const date = clean(tag(b, 'pubDate') || tag(b, 'published') || tag(b, 'updated') || tag(b, 'dc:date'));
    const t = Date.parse(date);
    out.push({ title: clean(tag(b, 'title')), link, date: isNaN(t) ? null : new Date(t).toISOString(), summary: clean(tag(b, 'description') || tag(b, 'summary')) });
  }
  return out.filter(x => x.title && /^https?:\/\//.test(x.link));
}

/** CSV with quoted fields, into an array of objects keyed by the header row. */
export function parseCSV(text) {
  const rows = [];
  let row = [], f = '', q = false;
  for (let i = 0; i < text.length; i++) {
    const c = text[i];
    if (q) {
      if (c === '"') { if (text[i + 1] === '"') { f += '"'; i++; } else q = false; } else f += c;
    } else if (c === '"') q = true;
    else if (c === ',') { row.push(f); f = ''; }
    else if (c === '\n' || c === '\r') { if (c === '\r' && text[i + 1] === '\n') i++; row.push(f); rows.push(row); row = []; f = ''; }
    else f += c;
  }
  if (f || row.length) { row.push(f); rows.push(row); }
  const [h, ...rest] = rows.filter(r => r.length > 1 || r[0]);
  return rest.map(r => Object.fromEntries(h.map((k, i) => [k, r[i] ?? ''])));
}

export const median = a => { if (!a.length) return null; const s = [...a].sort((x, y) => x - y), m = s.length >> 1; return s.length % 2 ? s[m] : (s[m - 1] + s[m]) / 2; };
export const mean = a => a.length ? a.reduce((t, x) => t + x, 0) / a.length : null;
export const r3 = x => Math.round(x * 1000) / 1000;

/** Tags from keywords: the same 16 life areas the apps filter on. */
const TAG_WORDS = {
  parent: /\b(child|children|kids?|school|head start|infant|baby|cribs?|bassinets?|parent|youth|student)/i,
  health: /\b(health|medicare|medicaid|drug|fda|hipaa|hospital|patient|clinic|telehealth|telemedicine|disease|vaccine|pharmac)/i,
  work: /\b(worker|employ|labor|wage|overtime|apprentice|union|osha|job|workforce)/i,
  money: /\b(retire|401\(k\)|pension|invest|securities|sec\b|bank|credit|loan|tax|irs|social security|annuit)/i,
  home: /\b(home|housing|mortgage|rent|property tax|levy|appliance|utility|water bill)/i,
  food: /\b(food|nutrition|meal|grocer|dietary|snap\b|wic\b|meat|poultry|dairy|additive)/i,
  drive: /\b(vehicle|car|truck|highway|airline|aviation|rail|transit|driver|traffic|braking)/i,
  benefits: /\b(snap\b|wic\b|supplemental nutrition|benefit|medicaid|ssi\b|disability insurance)/i,
  immig: /\b(immigra|visa|uscis|asylum|citizenship|alien|border|deport)/i,
  vet: /\b(veteran|military|defense|tricare|armed forces|national guard)/i,
  biz: /\b(small business|business|employer|manufactur|postal|usps|contractor|franchise)/i,
  energy: /\b(energy|oil|gas|pipeline|emission|epa\b|air quality|water quality|climate|power plant|electric|lng\b|wetland|pollut)/i,
  fed: /\b(federal employee|civil service|opm\b|federal workforce)/i,
  disab: /\b(disabilit|accessib|ada\b|blind|deaf)/i,
  farm: /\b(farm|crop|agricultur|livestock|usda|rural|grower)/i,
  justice: /\b(court|prison|jail|criminal|police|justice|firearm|gun)/i,
};
export function autoTags(text) { return Object.entries(TAG_WORDS).filter(([, re]) => re.test(text)).map(([k]) => k).slice(0, 4); }

/** A rough 1–5 "how many people it touches" for an item nobody has scored by hand yet. */
export function guessImpact(text, base = 2) {
  let i = base;
  if (/\b(medicare|medicaid|social security|snap\b|tax|every|all americans|nationwide|minimum wage|student loan|hipaa|vehicles|school)/i.test(text)) i++;
  if (/\b(airworthiness|viticultural|safety zone|drawbridge|special local regulation|class [a-e] airspace|marine mammals|fishery)/i.test(text)) i = 1;
  return Math.max(1, Math.min(5, i));
}

/** Titles that are routine for nearly everyone; new ones of these are not added automatically. */
export const ROUTINE = /(Airworthiness Directives|Safety Zone|Special Local Regulation|Drawbridge Operation|Viticultural Area|Amendment of Class [A-E]|Establishment of Class|Television Broadcasting Services|Radio Broadcasting|Marine Mammals Incidental|Fisheries of the|Pesticide Tolerances|Tolerance Exemption|Approval of Air Quality Implementation Plans|Air Plan Approval|Anchorage Grounds|Regattas)/i;

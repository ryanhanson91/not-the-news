// Federal Register: proposed rules open for comment and significant final rules about to take effect.
// Free API, no key. https://www.federalregister.gov/developers/documentation/api/v1
import { fetchJSON, usDate, condense, cap, clean, autoTags, guessImpact, ROUTINE } from '../lib/util.mjs';

const API = 'https://www.federalregister.gov/api/v1/documents.json';
const FIELDS = ['title', 'agency_names', 'comments_close_on', 'effective_on', 'html_url', 'page_views', 'abstract', 'document_number', 'significant', 'type', 'publication_date'];

export const docNumber = it => (String(it.u || '').match(/federalregister\.gov\/documents\/\d{4}\/\d\d\/\d\d\/(\d{4}-\d{4,6})/) || [])[1] || null;

function q(params) {
  const s = new URLSearchParams();
  for (const [k, v] of Object.entries(params)) (Array.isArray(v) ? v : [v]).forEach(x => s.append(k, x));
  FIELDS.forEach(f => s.append('fields[]', f));
  return `${API}?${s}`;
}

/** Plain headline from an official title: drop procedural tails and prefixes. */
export function plainTitle(t) {
  let s = clean(t)
    .replace(/^Proposed Rule:\s*/i, '')
    .replace(/;?\s*(Extension|Reopening) of (the )?Comment Period.*$/i, '')
    .replace(/;?\s*(Correction|Delay of Effective Date|Technical Amendments?)$/i, '')
    .replace(/\s+/g, ' ').trim();
  return cap(s, 88);
}
const shortAgency = names => { const n = (names || []).filter(Boolean); return n.length > 1 ? `${n[0].replace(/ Department$/, '')}, ${n[n.length - 1]}` : (n[0] || 'Federal agency'); };

export function toItem(doc, kind) {
  const date = kind === 'c' ? doc.comments_close_on : doc.effective_on;
  if (!date) return null;
  const text = `${doc.title} ${doc.abstract || ''}`;
  const sig = doc.significant === true;
  return {
    id: 'fr-' + doc.document_number,
    lvl: 'fed', k: kind,
    h: plainTitle(doc.title),
    t: clean(doc.title),
    a: shortAgency(doc.agency_names),
    d: date,
    v: doc.page_views?.count ?? undefined,
    i: guessImpact(text, sig ? 3 : 2),
    g: autoTags(text),
    s: condense(doc.abstract, 2, 330) || undefined,
    u: doc.html_url,
    auto: 1,
  };
}

/** Is a new document worth adding? Existing items always get fresh page views and dates. */
export const worthAdding = doc => doc.significant === true || (!ROUTINE.test(doc.title || '') && (doc.page_views?.count || 0) >= 800);

export async function run({ today, get = fetchJSON }) {
  const tomorrow = usDate(today);
  const pages = [
    ['c', q({ per_page: 100, order: 'newest', 'conditions[type][]': 'PRORULE', 'conditions[comment_date][gte]': tomorrow })],
    ['c', q({ per_page: 50, order: 'newest', 'conditions[significant]': 1, 'conditions[comment_date][gte]': tomorrow })],
    ['e', q({ per_page: 50, order: 'newest', 'conditions[type][]': 'RULE', 'conditions[significant]': 1, 'conditions[effective_date][gte]': tomorrow })],
  ];
  const all = [];
  for (const [kind, url] of pages) {
    const j = await get(url);
    for (const doc of j.results || []) all.push({ doc, kind });
  }
  const seen = new Set(), items = [];
  for (const { doc, kind } of all) {
    const k = kind + doc.document_number;
    if (seen.has(k)) continue; seen.add(k);
    const it = toItem(doc, kind);
    if (it) items.push({ it, add: worthAdding(doc) });
  }
  return items;
}

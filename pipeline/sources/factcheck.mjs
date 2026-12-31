// Debunked: claims that spread but don't hold up, from fact-checkers that publish ClaimReview
// (PolitiFact, FactCheck.org, Snopes, AP, Reuters, Lead Stories and others) through Google's
// Fact Check Tools API. Free key, env GOOGLE_FACTCHECK_KEY. The app rates the claim, never the person.
import { fetchJSON, sha, cap, condense, clean } from '../lib/util.mjs';

const API = 'https://factchecktools.googleapis.com/v1alpha1/claims:search';
const QUERIES = ['Congress', 'Senate', 'House of Representatives', 'president', 'White House', 'election', 'governor', 'Supreme Court', 'tariff', 'immigration', 'Social Security', 'Medicare', 'vaccine', 'FEMA', 'IRS', 'Minnesota'];

/** Map a fact-checker's own wording onto the app's short verdicts. Only clearly negative ratings pass. */
export function verdict(text) {
  const t = String(text || '').toLowerCase();
  if (/satire|parody/.test(t)) return 'Satire';
  if (/fake|fabricat|hoax|doctored|altered/.test(t)) return 'Fake';
  if (/miscaption|out of context|missing context|wrong context/.test(t)) return 'Miscaptioned';
  if (/mostly false|largely false/.test(t)) return 'Mostly false';
  if (/no evidence|unproven|unsupported|unsubstantiated/.test(t)) return 'No evidence';
  if (/misleading|distort|exaggerat/.test(t)) return 'Misleading';
  if (/^false|pants on fire|\bfalse\b|incorrect|not true|wrong|four pinocchios/.test(t)) return 'False';
  return null;
}

export function toDebunk(claim) {
  const rv = (claim.claimReview || [])[0];
  if (!rv || !/^https:\/\//.test(rv.url || '')) return null;
  const r = verdict(rv.textualRating);
  if (!r) return null;
  const d = (rv.reviewDate || claim.claimDate || '').slice(0, 10);
  if (!/^\d{4}-\d\d-\d\d$/.test(d)) return null;
  const when = claim.claimDate ? new Date(claim.claimDate).toLocaleDateString('en-US', { month: 'short', day: 'numeric', timeZone: 'UTC' }) : '';
  return {
    id: 'db-' + sha(rv.url).slice(0, 12),
    d, r,
    claim: cap(claim.text, 240),
    who: [clean(claim.claimant) || 'Shared online', when].filter(Boolean).join(', '),
    truth: condense(rv.title || rv.textualRating, 2, 260),
    by: clean(rv.publisher?.name || rv.publisher?.site || 'Fact-checker'),
    u: rv.url,
    auto: 1,
  };
}

export async function run({ key = process.env.GOOGLE_FACTCHECK_KEY, get = fetchJSON } = {}) {
  if (!key) return null; // skipped: no key
  const out = new Map();
  for (const q of QUERIES) {
    const j = await get(`${API}?query=${encodeURIComponent(q)}&languageCode=en&maxAgeDays=10&pageSize=40&key=${encodeURIComponent(key)}`).catch(() => ({}));
    for (const c of j.claims || []) { const x = toDebunk(c); if (x && !out.has(x.id)) out.set(x.id, x); }
  }
  return [...out.values()];
}

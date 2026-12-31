// Voteview (no key): where every member sits left to right, from their actual votes (DW-NOMINATE).
// https://voteview.com/data. Members with fewer than 100 votes are left out of the averages.
import { fetchText, parseCSV, median, mean, r3, congressFor } from '../lib/util.mjs';

const URL = (ch, c) => `https://voteview.com/static/data/out/members/${ch}${c}_members.csv`;
const PARTY = c => c === '100' ? 'D' : c === '200' ? 'R' : 'I';

export function chamberRows(csv, ch) {
  const rows = parseCSV(csv).filter(r => r.bioguide_id && r.nominate_dim1 !== '');
  const members = rows.filter(r => r.chamber !== 'President').map(r => [
    r.bioguide_id, r.bioname, r.state_abbrev,
    ch === 'H' ? (r.district_code === '' ? null : +r.district_code) : null,
    PARTY(r.party_code), r3(+r.nominate_dim1), +r.nominate_number_of_votes || 0,
  ]);
  const pres = rows.find(r => r.chamber === 'President');
  return { members, pres: pres ? [pres.bioname, r3(+pres.nominate_dim1)] : null };
}

export function summary(members) {
  const m = members.filter(r => r[6] >= 100);
  const byP = p => m.filter(r => r[4] === p).map(r => r[5]);
  const pm = { D: r3(mean(byP('D')) ?? 0), R: r3(mean(byP('R')) ?? 0), I: r3(mean(byP('I')) ?? 0) };
  return { median: r3(median(m.map(r => r[5]))), pm, gap: r3(pm.R - pm.D), n: m.length };
}

export async function run({ today, get = fetchText }) {
  const c = congressFor(today);
  const out = { h: null, s: null, pres: null, congress: c };
  for (const [ch, key, min] of [['H', 'h', 300], ['S', 's', 80]]) {
    let got = null;
    // Early in a new Congress few votes exist yet, so fall back to the previous one.
    for (const cc of [c, c - 1]) {
      try {
        const r = chamberRows(await get(URL(ch, cc)), ch);
        if (r.members.filter(x => x[6] >= 100).length >= min) { got = { ...r, cc }; break; }
      } catch { /* try the previous Congress */ }
    }
    if (!got) throw new Error(`voteview: no usable ${ch} data`);
    out[key] = got;
    if (got.pres) out.pres = got.pres;
  }
  return {
    members: { h: out.h.members, s: out.s.members, src: URL('H', out.h.cc), asof: today },
    gov: { H: summary(out.h.members), S: summary(out.s.members), pres: out.pres, asof: today },
  };
}

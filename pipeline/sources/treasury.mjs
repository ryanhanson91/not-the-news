// Treasury Fiscal Data (no key): debt to the penny and interest expense.
// USAspending (no key): federal award dollars by state.
import { fetchJSON, addDays } from '../lib/util.mjs';

const FD = 'https://api.fiscaldata.treasury.gov/services/api/fiscal_service';

export async function debt({ get = fetchJSON } = {}) {
  const j = await get(`${FD}/v2/accounting/od/debt_to_penny?fields=record_date,tot_pub_debt_out_amt,debt_held_public_amt,intragov_hold_amt&sort=-record_date&page[size]=30`);
  const rows = (j.data || []).map(r => ({ d: r.record_date, tot: +r.tot_pub_debt_out_amt, pub: +r.debt_held_public_amt, intra: +r.intragov_hold_amt })).filter(r => r.tot > 1e12);
  if (rows.length < 5) throw new Error('debt: too few rows');
  const latest = rows[0];
  const back = addDays(latest.d, -365);
  const y = await get(`${FD}/v2/accounting/od/debt_to_penny?fields=record_date,tot_pub_debt_out_amt&filter=record_date:lte:${back}&sort=-record_date&page[size]=1`);
  const yrAgo = +(y.data?.[0]?.tot_pub_debt_out_amt || 0);
  if (!(yrAgo > 1e12)) throw new Error('debt: no year-ago figure');
  return {
    debt: { date: latest.d, tot: latest.tot, pub: latest.pub, intra: latest.intra, yrAgo },
    last30: rows.map(r => Math.round(r.tot)).reverse(),
  };
}

/** Mid-December figure for each year, used by the "debt by year" bars. Adds this year once it exists. */
export function updateHist(hist, debtRec) {
  const h = (hist || []).map(x => [...x]);
  const [y, m, d] = debtRec.date.split('-').map(Number);
  if (m === 12 && d >= 15 && !h.some(x => x[0] === y)) h.push([y, Math.round(debtRec.tot / 1e8) / 1e4]);
  return h;
}

/** Interest for the last complete fiscal year (Oct 1 to Sept 30). */
export async function interest({ today, get = fetchJSON }) {
  const [y, m] = today.split('-').map(Number);
  const fy = m >= 10 ? y : y - 1; // the fiscal year that ended most recently
  const j = await get(`${FD}/v2/accounting/od/interest_expense?fields=expense_catg_desc,fytd_expense_amt&filter=record_date:eq:${fy}-09-30&page[size]=100`);
  const rows = j.data || [];
  if (rows.length < 10) throw new Error('interest: no full-year rows');
  const sum = f => rows.filter(f).reduce((t, r) => t + (+r.fytd_expense_amt || 0), 0);
  const pub = sum(r => /PUBLIC ISSUES/i.test(r.expense_catg_desc));
  const all = sum(() => true);
  return { pub: Math.round(pub / 1e7) * 1e7, all: Math.round(all / 1e7) * 1e7, fy };
}

export async function states({ get = fetchJSON } = {}) {
  const j = await get('https://api.usaspending.gov/api/v2/recipient/state/');
  const rows = (Array.isArray(j) ? j : j.results || []).map(s => [s.code, s.name, Math.round(+s.amount || 0)]).filter(s => s[0] && s[1]);
  if (rows.length < 50) throw new Error('states: too few');
  return rows.sort((a, b) => b[2] - a[2]);
}
